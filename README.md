# Science Bowl Socratic Learner

A zero-dev-setup, self-shippable coaching web application for the official Department of Energy (DOE) National Science Bowl competition, featuring **12,018 questions**, powered by **LangGraph** and the **Jane Street Socratic coaching methodology**.

---

## 🚀 Quick Start (Zero Dev Setup)

Start the app with a single command:

```bash
python3 run.py
```

The launcher will:
1. Verify the local environment and dependencies.
2. Auto-detect your downloaded local models in `~/models/` (or running Ollama / LM Studio).
3. Connect Kokoro-82M neural audio synthesis.
4. Open your default web browser to `http://localhost:8000`.

---

## 🧠 Using Downloaded Local Models

1. **Local GGUF Models**:
   - Place `.gguf` models in `~/models/` (e.g. `~/models/DeepSeek-R1-Distill-Qwen-1.5B-Q4_K_M.gguf`).
   - The app automatically discovers them and spawns `llama-server` in the background with Metal/CUDA GPU acceleration.
2. **Ollama**:
   - If Ollama is running, all your pulled models (e.g. `qwen2.5:7b`, `deepseek-r1:7b`) appear in the web model selector.
3. **LM Studio / Jan**:
   - Connects to local OpenAI-compatible servers on ports `1234`, `8080`, or `8088`.
4. **Offline Mode**:
   - Runs with a built-in deterministic pedagogical engine if no local models are installed.

---

## 🎙️ Neural Audio (Kokoro-82M)

- Neural speech synthesis reads toss-up questions and Socratic hints aloud using Kokoro-82M ONNX.
- Microphone voice dictation allows hands-free practice in the browser.

---

## 🏗️ Architecture: LangGraph Socratic Pedagogy

The tutoring dialogue is governed by a **LangGraph StateGraph** implementing the Jane Street Socratic method:
- **3-Chance Policy**: Progressive mechanism hints (`Hint 1/3`, `Hint 2/3`) without giving away answers.
- **Anti-Leakage Chat Invariant**: Canonical answers are never exposed to the model's conversation history.
- **Skill Progression**: Automatically tracks topic mastery from Level 0 (Unaware) to Level 5 (Master).
