"""
Local Model Discovery and Inference Runner.
- Auto-scans ~/models/ and ~/Downloads/ for GGUF files.
- Automatically launches local llama-server with Metal/CUDA GPU acceleration on demand.
- Connects to Ollama (http://localhost:11434) and LM Studio (http://localhost:1234 or 8080).
"""

from __future__ import annotations
import glob
import json
import logging
import os
import shutil
import subprocess
import time
import urllib.request
from pathlib import Path
from typing import Any, Dict, List, Optional

logger = logging.getLogger("ModelManager")


class LocalModelManager:
    def __init__(self, managed_port: int = 8089):
        self.managed_port = managed_port
        self.managed_process: Optional[subprocess.Popen] = None
        self.current_model_path: Optional[str] = None
        self.active_model_id: str = ""

    def discover_models(self) -> Dict[str, Any]:
        models: List[Dict[str, Any]] = []

        # 1. Check Ollama
        ollama_running = False
        try:
            req = urllib.request.Request("http://localhost:11434/api/tags", method="GET")
            with urllib.request.urlopen(req, timeout=0.8) as resp:
                if resp.status == 200:
                    ollama_running = True
                    data = json.loads(resp.read().decode("utf-8"))
                    for m in data.get("models", []):
                        models.append({
                            "id": f"ollama:{m['name']}",
                            "name": f"Ollama: {m['name']}",
                            "source": "ollama",
                            "base_url": "http://localhost:11434",
                            "description": f"Running via local Ollama daemon ({m.get('details', {}).get('parameter_size', 'local')})"
                        })
        except Exception:
            pass

        # 2. Check OpenAI-compatible servers (LM Studio / llama.cpp / Jan)
        lmstudio_running = False
        for port in ["1234", "8080", "8088"]:
            try:
                req = urllib.request.Request(f"http://localhost:{port}/v1/models", method="GET")
                with urllib.request.urlopen(req, timeout=0.6) as resp:
                    if resp.status == 200:
                        lmstudio_running = True
                        data = json.loads(resp.read().decode("utf-8"))
                        for m in data.get("data", []):
                            models.append({
                                "id": f"local_api:{port}:{m['id']}",
                                "name": f"Local Server ({port}): {m['id']}",
                                "source": "lm_studio",
                                "base_url": f"http://localhost:{port}/v1",
                                "description": f"Local OpenAI-compatible server on port {port}"
                            })
                        break
            except Exception:
                pass

        # 3. Check for GGUF files in ~/models and ~/Downloads
        home = Path.home()
        dirs = [home / "models", home / "Downloads"]
        for d in dirs:
            if d.exists():
                for gguf in d.glob("*.gguf"):
                    models.append({
                        "id": f"file:{gguf.name}",
                        "name": f"Local GGUF: {gguf.name}",
                        "source": "local_gguf",
                        "path": str(gguf.resolve()),
                        "description": f"Downloaded GGUF model in {d}"
                    })

        # 4. Fallback Mock Model
        mock_model = {
            "id": "mock-socratic-offline",
            "name": "Offline Mock Tutor (Zero Models Required)",
            "source": "mock",
            "description": "Built-in deterministic pedagogical tutor for instant offline drill."
        }
        models.append(mock_model)

        active = None
        if self.active_model_id:
            active = next((m for m in models if m["id"] == self.active_model_id), None)
        if not active:
            active = models[0] if len(models) > 1 else mock_model
            self.active_model_id = active["id"]

        return {
            "available_models": models,
            "active_model": active,
            "ollama_running": ollama_running,
            "lm_studio_running": lmstudio_running,
            "local_models_path": str(home / "models")
        }

    def find_llama_server_binary(self) -> Optional[str]:
        # Check system PATH
        p = shutil.which("llama-server")
        if p:
            return p

        home = Path.home()
        candidates = [
            "/opt/homebrew/bin/llama-server",
            "/usr/local/bin/llama-server",
            str(home / ".docker" / "bin" / "inference" / "llama-server"),
            str(home / "models" / "llama-server"),
            str(home / "models" / "llama-server.exe"),
        ]
        # Search LM Studio backend directory
        backends = home / ".lmstudio" / "extensions" / "backends"
        if backends.exists():
            for backend in backends.iterdir():
                if backend.is_dir() and backend.name.startswith("llama.cpp"):
                    candidates.append(str(backend / "llama-server"))

        for c in candidates:
            if os.path.isfile(c) and os.access(c, os.X_OK):
                return c
        return None

    def ensure_llama_server(self, model_path: str):
        health_url = f"http://127.0.0.1:{self.managed_port}/health"

        # Check if already running for this exact model
        if self.managed_process and self.current_model_path == model_path:
            try:
                with urllib.request.urlopen(health_url, timeout=1.0) as resp:
                    if resp.status == 200:
                        return
            except Exception:
                pass

        # Terminate previous instance if switching
        if self.managed_process:
            self.managed_process.terminate()
            self.managed_process = None
            time.sleep(0.3)

        binary = self.find_llama_server_binary()
        if not binary:
            raise RuntimeError(f"Could not find llama-server binary to run {model_path}.")

        logger.info(f"Starting local llama-server on port {self.managed_port} for {model_path}")
        self.managed_process = subprocess.Popen(
            [
                binary,
                "--model", model_path,
                "--port", str(self.managed_port),
                "--host", "127.0.0.1",
                "--ctx-size", "4096",
                "--n-gpu-layers", "99"
            ],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL
        )
        self.current_model_path = model_path

        # Wait up to 15s for ready state
        for _ in range(30):
            time.sleep(0.5)
            try:
                with urllib.request.urlopen(health_url, timeout=1.0) as resp:
                    if resp.status == 200:
                        logger.info("✓ Local llama-server is ready!")
                        return
            except Exception:
                pass
        raise RuntimeError("llama-server failed to initialize within 15 seconds.")

    def generate_completion(self, model_info: Dict[str, Any], system_prompt: str, messages: List[Dict[str, str]]) -> str:
        src = model_info.get("source", "mock")

        if src == "local_gguf":
            model_path = model_info.get("path", "")
            self.ensure_llama_server(model_path)
            # Query the managed server
            url = f"http://127.0.0.1:{self.managed_port}/v1/chat/completions"
            payload = {
                "messages": [{"role": "system", "content": system_prompt}] + messages,
                "temperature": 0.3,
            }
            req = urllib.request.Request(url, data=json.dumps(payload).encode("utf-8"), headers={"Content-Type": "application/json"})
            with urllib.request.urlopen(req, timeout=60) as resp:
                data = json.loads(resp.read().decode("utf-8"))
                return self._clean_thinking_tags(data["choices"][0]["message"]["content"])

        elif src == "ollama":
            url = f"{model_info.get('base_url', 'http://localhost:11434')}/api/chat"
            model_name = model_info.get("id", "").replace("ollama:", "")
            payload = {
                "model": model_name,
                "messages": [{"role": "system", "content": system_prompt}] + messages,
                "stream": False,
                "options": {"temperature": 0.3}
            }
            req = urllib.request.Request(url, data=json.dumps(payload).encode("utf-8"), headers={"Content-Type": "application/json"})
            with urllib.request.urlopen(req, timeout=60) as resp:
                data = json.loads(resp.read().decode("utf-8"))
                return self._clean_thinking_tags(data.get("message", {}).get("content", ""))

        elif src == "lm_studio":
            url = f"{model_info.get('base_url')}/chat/completions"
            payload = {
                "messages": [{"role": "system", "content": system_prompt}] + messages,
                "temperature": 0.3,
            }
            req = urllib.request.Request(url, data=json.dumps(payload).encode("utf-8"), headers={"Content-Type": "application/json"})
            with urllib.request.urlopen(req, timeout=60) as resp:
                data = json.loads(resp.read().decode("utf-8"))
                return self._clean_thinking_tags(data["choices"][0]["message"]["content"])

        # Fallback Mock
        last_user = messages[-1]["content"] if messages else ""
        return (
            f"[Socratic Tutor]: Let's analyze your reasoning. You noted: '{last_user}'. "
            f"What governing law or fundamental biological/physical mechanism directly dictates this outcome?"
        )

    def _clean_thinking_tags(self, text: str) -> str:
        while "<think>" in text:
            start = text.find("<think>")
            end = text.find("</think>")
            if end == -1:
                text = text[:start]
                break
            text = text[:start] + text[end + len("</think>"):]
        return text.strip()

    def cleanup(self):
        if self.managed_process:
            self.managed_process.terminate()
            self.managed_process = None
