# Science Bowl Learner — Architecture & System Design Contract

> **MANDATORY INVARIANT FOR ALL AGENTS & DEVELOPERS**:
> Every code change, engine refactoring, domain rule modification, UI layout adjustment, or model lifecycle update **MUST** update this file (`ARCHITECTURE.md`) in the same turn. Never leave architectural shifts undocumented.

---

## 1. System Overview & Core Philosophy
Science Bowl Learner is a zero-dev-setup cross-platform local web application built with **Python 3.11+**, **LangGraph**, and the **Jane Street Socratic Pedagogy**. It coaches students on 12,018 official Department of Energy (DOE) National Science Bowl questions.

- **LangGraph StateGraph Core**: Models the multi-turn Socratic pedagogical loop using a cyclical state machine (`server/socratic_graph.py`).
- **Jane Street Pedagogical Invariants**:
  - Never reveals canonical answers or letter choices on early attempts.
  - Formulates first-principles mechanism hints (`(Hint 1/3)`, `(Hint 2/3)`).
  - Anti-leakage prompt history: assistant turns containing answers are stripped from model history.
  - Multi-level skill matrix tracking (Level 0 to 5) across topics.
- **Local On-Device Models**:
  - Automatically scans `$HOME/models` (or `%USERPROFILE%\models` on Windows) for `.gguf` files (`DeepSeek-R1-Distill-Qwen`, `Qwen 2.5`).
  - Spawns local `llama-server` in the background with Metal/CUDA GPU acceleration on port `8089`.
  - Connects to **Ollama** (`:11434`) and **LM Studio** (`:1234` or `:8080`).
- **Neural Speech & Dictation**:
  - In-process **Kokoro-82M ONNX** neural speech synthesis (`af_sarah`), producing cached WAV streams for low-latency playback.
  - Browser SpeechSynthesis fallback and Web Speech API dictation.
- **Universal Single-Click Launcher (`run.py`)**:
  - Auto-provisions and verifies the local virtual environment.
  - Launches the server and automatically opens the user's default browser at `http://localhost:8000`.

```mermaid
flowchart TD
    User([Student / Coach / Parent]) -->|run.py / Click Launcher| Launcher[Universal Launcher run.py]
    
    subgraph Python Backend & Engines
        Launcher --> AppServer[Python HTTP Server :8000]
        AppServer --> DB[(SQLite Corpus: 12,018 DOE Questions)]
        AppServer --> LG[LangGraph Socratic StateGraph]
        AppServer --> MM[Local Model Manager]
        AppServer --> TTS[Kokoro-82M ONNX TTS Manager]
    end

    subgraph LangGraph Socratic Cycle
        LG --> Classify[Node: Intent & Signal Classifier]
        Classify -->|Surrender / Hint| HintEngine[Node: Mechanism Hint Generator]
        Classify -->|Attempt| Evaluate[Node: Socratic Evaluator]
        Evaluate --> HintEngine
        HintEngine --> Normalize[Node: Plain-Text TTS Normalizer]
    end

    MM --> LocalGGUF["~/models/*.gguf (Auto-Spawns llama-server)"]
    MM --> Ollama["Local Ollama Daemon (:11434)"]
    MM --> LMStudio["LM Studio / Jan (:1234 / :8080)"]

    AppServer <-->|HTTP / JSON| WebUI[Local Web Interface]
```

---

## 2. Directory Structure

```
sciencebowllearner/
├── run.py                   # Universal zero-dev-setup cross-platform launcher
├── requirements.txt         # Python dependencies (langgraph, kokoro-onnx, soundfile)
├── server/
│   ├── app.py               # HTTP server & REST endpoints
│   ├── socratic_graph.py    # LangGraph StateGraph (Jane Street pedagogy)
│   ├── model_manager.py     # Local GGUF auto-runner & Ollama/LMStudio connector
│   └── tts_manager.py       # Kokoro-82M ONNX speech synthesis & audio caching
├── web/                     # Web frontend (HTML5, CSS3, JavaScript, KaTeX)
│   ├── index.html           # Main user interface & model selector
│   ├── app.js               # Client controller, Web Speech dictation, audio player
│   └── style.css            # Responsive dark STEM theme
└── data/
    ├── corpus.db            # 12,018 normalized DOE NSB questions
    └── taxonomy.json        # Categorization hierarchy
```

---

## 3. How to Run

```bash
python3 run.py
```
Automatically launches the server, attaches to local models in `~/models/`, and opens `http://localhost:8000` in your default browser.
