# Project Specification: Science Bowl Socratic Learner

**Project**: Science Bowl Socratic Learner  
**Platform**: macOS Native App (SwiftUI, macOS 14+)  
**Domain**: National Science Bowl (DOE NSB) Competitive STEM Learning  
**License**: PolyForm Noncommercial License 1.0.0 with Additional AI / ML Training Restrictions  
**Status**: Milestone 1 Delivered (Active)

---

## 1. Vision & Core Objectives
To build a high-performance, offline-capable native macOS learning application that turns **12,018 official National Science Bowl questions** into an interactive competition simulator. 

Instead of simple rote flashcards, the system uses the **Jane Street Socratic Tutor methodology** to diagnose student baselines, track real-time subskill mastery on a 0–5 scale, and guide users to first-principles understanding without premature answer reveals.

---

## 2. Architectural Pillars

### A. Non-Bundled Model Architecture
- **Zero Heavy Model Weights in Git**: The repository strictly distributes application source code, schemas, and question data.
- **In-App Downloader (`ModelDownloadManager`)**: Downloads vetted reasoning models (`DeepSeek-R1-Distill-Qwen-1.5B/7B`) and audio weights (`Kokoro-82M`) directly to a local `models/` directory with live progress and speed tracking.
- **Internal Inference Subprocess (`LocalLLMManager`)**: Directly spawns and controls a Metal GPU-accelerated runner (via `llama-server`).
- **Explicit VRAM Lifecycle Management**: Users can explicitly **Load into VRAM** or **Unload Model (Free VRAM)** on demand to prevent memory hogging.

### B. Pedagogical Engine (Jane Street Socratic Methodology)
- **Diagnostic Phase**: Assesses baseline knowledge across 4–10 subskills before drilling.
- **Dynamic Skill Map**: Tracks competency from Level 0 (*Unaware*) to Level 5 (*Mastery / Can Teach*).
- **Inquiry over Lecture**: Forces the student to reason through contradictions and physical laws rather than providing multiple choice answers directly.
- **Pacing**: Short, competition-oriented responses mimicking actual Science Bowl rounds.

### C. Neural Audio Engine (Kokoro-82M & Native Fallback)
- **Kokoro-82M ONNX**: Synthesizes high-fidelity voice dictation matching official DOE moderator cadence and buzzer timing.
- **Native macOS Audio Fallback**: Seamless integration with `AVSpeechSynthesizer` when local Kokoro weights are not present.

### D. Build & Token Governance (Sarathi)
- All builds, test runs, and packaging are strictly orchestrated through the **Sarathi tool runner** (`.sarathi.yaml`) to enforce clean context hygiene and token minimization.

### E. Legal & Intellectual Property Guardrails
- **AI Training Covenant**: Strict restriction explicitly forbidding third parties, crawlers, or competitors from scraping or using the code, taxonomy, or question database for training, fine-tuning, or distilling LLMs or AI systems.
