"""
Fast, zero-heavy-dependency Python HTTP server for Science Bowl Learner.
Serves:
- /api/taxonomy
- /api/questions/random & /api/questions/search (SQLite corpus of 12,018 questions)
- /api/models & /api/models/select (Local GGUF, Ollama, LM Studio)
- /api/chat (LangGraph Socratic Engine + Jane Street Socratic Prompt Contract)
- /api/tts/status & /api/tts (Kokoro-82M ONNX speech synthesis)
- /audio/<hash>.wav (Audio stream)
- Static files for Web UI
"""

from __future__ import annotations
import http.server
import json
import logging
import os
import socket
import sqlite3
import urllib.parse
from pathlib import Path

from server.model_manager import LocalModelManager
from server.jane_street_graph import build_jane_street_graph
from server.tts_manager import KokoroTTSManager

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s")
logger = logging.getLogger("ScienceBowlServer")

ROOT_DIR = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT_DIR / "data"
DB_PATH = DATA_DIR / "corpus.db"
TAXONOMY_PATH = DATA_DIR / "taxonomy.json"
WEB_DIR = ROOT_DIR / "web"

model_manager = LocalModelManager()
tts_manager = KokoroTTSManager()
socratic_graph = build_jane_street_graph()
session_states: dict[str, dict] = {}


class ScienceBowlAPIHandler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(WEB_DIR), **kwargs)

    def _send_json(self, data: dict | list, status: int = 200):
        body = json.dumps(data).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")
        self.end_headers()

    def do_GET(self):
        url = urllib.parse.urlparse(self.path)
        params = urllib.parse.parse_qs(url.query)

        if url.path == "/api/taxonomy":
            if TAXONOMY_PATH.exists():
                with open(TAXONOMY_PATH, "r", encoding="utf-8") as f:
                    self._send_json(json.load(f))
            else:
                self._send_json({"error": "Taxonomy not found"}, status=404)
            return

        elif url.path == "/api/models":
            self._send_json(model_manager.discover_models())
            return

        elif url.path == "/api/tts/status":
            self._send_json({
                "kokoro_available": tts_manager.is_available(),
                "browser_speech": True
            })
            return

        elif url.path.startswith("/audio/"):
            audio_hash = os.path.basename(url.path)
            wav_path = Path.home() / ".cache" / "sciencebowllearner" / "audio" / audio_hash
            if wav_path.exists():
                self.send_response(200)
                self.send_header("Content-Type", "audio/wav")
                self.send_header("Content-Length", str(wav_path.stat().st_size))
                self.end_headers()
                with open(wav_path, "rb") as f:
                    self.wfile.write(f.read())
            else:
                self.send_response(404)
                self.end_headers()
            return

        elif url.path == "/api/questions/random":
            discipline = params.get("discipline", [None])[0]
            subtopic = params.get("subtopic", [None])[0]
            tier = params.get("tier", [None])[0]

            conn = sqlite3.connect(DB_PATH)
            conn.row_factory = sqlite3.Row
            cur = conn.cursor()

            query = "SELECT * FROM questions WHERE 1=1"
            q_args = []
            if discipline:
                query += " AND discipline = ?"
                q_args.append(discipline)
            if subtopic:
                query += " AND subtopic = ?"
                q_args.append(subtopic)
            if tier:
                query += " AND tier = ?"
                q_args.append(tier)

            query += " ORDER BY RANDOM() LIMIT 1"
            cur.execute(query, q_args)
            row = cur.fetchone()
            conn.close()

            if row:
                res = dict(row)
                res["choices"] = json.loads(res["choices_json"]) if res.get("choices_json") else {}
                self._send_json(res)
            else:
                self._send_json({"error": "No question found"}, status=404)
            return

        elif url.path == "/api/questions/search":
            q_term = params.get("q", [""])[0]
            conn = sqlite3.connect(DB_PATH)
            conn.row_factory = sqlite3.Row
            cur = conn.cursor()
            cur.execute("SELECT id, stem, back, discipline, subtopic, tier, format FROM questions WHERE stem LIKE ? LIMIT 20", (f"%{q_term}%",))
            rows = [dict(r) for r in cur.fetchall()]
            conn.close()
            self._send_json({"results": rows})
            return

        return super().do_GET()

    def do_POST(self):
        url = urllib.parse.urlparse(self.path)
        content_len = int(self.headers.get("Content-Length", 0))
        body = self.rfile.read(content_len).decode("utf-8") if content_len > 0 else "{}"
        try:
            payload = json.loads(body)
        except json.JSONDecodeError:
            self._send_json({"error": "Invalid JSON"}, status=400)
            return

        if url.path == "/api/models/select":
            model_id = payload.get("model_id")
            disc = model_manager.discover_models()
            chosen = next((m for m in disc["available_models"] if m["id"] == model_id), None)
            if chosen:
                model_manager.active_model_id = chosen["id"]
                self._send_json({"success": True, "active_model": chosen})
            else:
                self._send_json({"error": "Model not found"}, status=404)
            return

        elif url.path == "/api/tts":
            text = payload.get("text", "")
            voice = payload.get("voice", "af_sarah")
            speed = float(payload.get("speed", 1.0))

            wav_file = tts_manager.synthesize(text, voice, speed)
            if wav_file and wav_file.exists():
                self._send_json({
                    "success": True,
                    "audio_url": f"/audio/{wav_file.name}",
                    "provider": "kokoro_local"
                })
            else:
                self._send_json({"success": False, "provider": "browser_fallback"})
            return

        elif url.path == "/api/chat":
            session_id = payload.get("session_id", "default")
            user_message = payload.get("message", "")
            discipline = payload.get("discipline", "Biology")
            subtopic = payload.get("subtopic", "General")
            canonical_answer = payload.get("canonical_answer", "")
            current_stem = payload.get("stem", "")

            # Maintain Jane Street LangGraph state
            if session_id not in session_states:
                session_states[session_id] = {
                    "session_id": session_id,
                    "topic": discipline,
                    "subskills": {
                        subtopic: {
                            "level": 0,
                            "consecutive_correct": 0,
                            "attempts": 0,
                            "last_tested_turn": 0
                        }
                    },
                    "current_focus_subskill": subtopic,
                    "phase": "teaching",
                    "diagnostic_index": 0,
                    "turn_number": 0,
                    "question_text": current_stem,
                    "canonical_answer": canonical_answer,
                    "user_input": user_message,
                    "intent": "answer",
                    "is_correct": False,
                    "is_partial": False,
                    "consecutive_failures": 0,
                    "devil_advocate_active": False,
                    "tutor_response": "",
                    "skill_map_ascii": "",
                    "history": []
                }

            state = session_states[session_id]
            state["user_input"] = user_message
            state["topic"] = discipline
            state["current_focus_subskill"] = subtopic
            if canonical_answer:
                state["canonical_answer"] = canonical_answer
            if current_stem:
                state["question_text"] = current_stem

            # Ensure subskill exists in map
            if subtopic not in state["subskills"]:
                state["subskills"][subtopic] = {
                    "level": 0,
                    "consecutive_correct": 0,
                    "attempts": 0,
                    "last_tested_turn": 0
                }

            state["turn_number"] = state.get("turn_number", 0) + 1
            state["history"].append({"role": "user", "content": user_message})

            # Run through Jane Street LangGraph Socratic cycle
            result_state = socratic_graph.invoke(state)

            disc_info = model_manager.discover_models()
            active_model = disc_info["active_model"]

            # Pure Jane Street Socratic output directly from LangGraph StateGraph
            reply = result_state.get("tutor_response", "")

            # If student answered and a local LLM is active, enhance with Jane Street mechanism clue
            if active_model.get("source") != "mock" and result_state.get("intent") == "answer" and not result_state.get("is_correct") and result_state.get("consecutive_failures", 0) <= 2:
                try:
                    system_prompt = (
                        f"You are the Jane Street Socratic Tutor for DOE National Science Bowl.\n"
                        f"MANDATORY INVARIANT: Output exactly ONE short Socratic question. Never lecture. Never explain.\n"
                        f"Question: {current_stem}\n"
                        f"Student answered: {user_message}\n"
                        f"Secret answer: {canonical_answer}\n"
                        f"Task: Ask 1 short guiding question about the scientific principle or root word (e.g. pleio-) that helps them deduce the answer."
                    )
                    prompt_msg = [{"role": "user", "content": f"I answered '{user_message}'. Give me one short guiding clue."}]
                    llm_reply = model_manager.generate_completion(active_model, system_prompt, prompt_msg)
                    if llm_reply and len(llm_reply) < 300:
                        reply = llm_reply
                except Exception as e:
                    logger.warning(f"Using LangGraph Socratic response: {e}")

            session_states[session_id] = result_state

            sub_map = {
                k: {"level": v["level"], "attempts": v["attempts"], "correct": 1 if v["level"] > 0 else 0}
                for k, v in result_state.get("subskills", {}).items()
            }

            self._send_json({
                "reply": reply,
                "skill_map": sub_map,
                "skill_map_ascii": result_state.get("skill_map_ascii", ""),
                "session_id": session_id,
                "active_model": active_model["name"]
            })
            return

        self._send_json({"error": "Endpoint not found"}, status=404)


def find_free_port(start: int = 8000) -> int:
    for port in range(start, start + 100):
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
            if s.connect_ex(('', port)) != 0:
                return port
    return start


def run_server(port: int = 8000):
    port = find_free_port(port)
    server_address = ("", port)
    httpd = http.server.HTTPServer(server_address, ScienceBowlAPIHandler)
    logger.info(f"Science Bowl Socratic Learner running at http://localhost:{port}/")
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        logger.info("Stopping server.")
        model_manager.cleanup()
        httpd.server_close()


if __name__ == "__main__":
    run_server(8000)
