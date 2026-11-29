# Architectural & Product Decisions

## ADR 01: Native macOS App vs Web App
- **Context**: The user requested a Mac native application rather than a browser/web app.
- **Decision**: Developed using Swift 6 and SwiftUI targeting macOS 14+ (`macOS/Package.swift`).
- **Rationale**: Full access to Metal GPU, native `AVFoundation` speech synthesis, zero browser latency, and desktop windowing.

## ADR 02: In-App LLM Subprocess vs Ollama Dependency
- **Context**: The user explicitly requested: *"I want you to manage the LLM, not ollama."*
- **Decision**: Implemented `LocalLLMManager` that directly spawns, health-checks, executes completions against, and terminates `llama-server`.
- **Rationale**: Eliminates external daemon dependencies, provides direct VRAM control, and prevents third-party configuration conflicts.

## ADR 03: Non-Bundled Models with In-App Downloader
- **Context**: The user specified: *"please dont package the model with the app, but allow folks to use local downloaded model."*
- **Decision**: Created `ModelDownloadManager` and `ModelCatalog` to scan local disk for `.gguf` files and stream downloads on demand from HuggingFace to `models/`.
- **Rationale**: Keeps repository and app distribution small (<15 MB without weights), while providing one-click setup for end-users.

## ADR 04: Jane Street Socratic Tutor Methodology
- **Context**: The user referenced `janestreet/agent_skills/socratic-tutor/SKILL.md`.
- **Decision**: Embedded the 0–5 skill matrix, diagnostic phase, and one-question-per-turn discipline in `ReasoningEngine.swift`.
- **Rationale**: Elevates passive flashcard memorization into active scientific deduction.

## ADR 05: Build Orchestration via Sarathi
- **Context**: User required builds to run through Sarathi.
- **Decision**: Configured `.sarathi.yaml` with workspaces and actions (`package_app`, etc.).
- **Rationale**: Complies with Sarathi token minimization rules and out-of-band build execution.

## ADR 06: Modular Domain Engines & Ground-Truth Verification
- **Context**: Monolithic state led to cross-contamination (e.g. LLM reading previous assistant answers in chat history, hallucinating "Correct!" when the student surrendered, or failing to parse OCR artifacts).
- **Decision**: Separated domain logic into pure, testable engines: `QuizEngine`, `ScoreEngine`, `DrillEngine`, and `SpeechEngineProtocols`. Filtered LLM chat history to student attempts only, stripped `<think>` reasoning tags, and grounded all correctness determinations strictly in deterministic engine code before invoking the LLM.
- **Rationale**: Guarantees zero answer leaks, prevents LLM hallucinated evaluations, enables independent testability (29 XCTests), and allows flexible drill modes and score resets.

## ADR 07: Strict Startup-Only Permission Invariant & UI Text Copyability
- **Context**: User required permissions to never be prompted mid-session or during first audio use, and required question and answer texts to be freely selectable and copyable.
- **Decision**:
  1. Enforced the **Startup-Only Permission Rule**: Microphone and Speech Recognition access requests are executed exclusively during application launch (`ScienceBowlLearnerApp.init`), guarded by persistent `UserDefaults` storage. Subsequent builds and runtime interactions must NEVER prompt the user during quizzes or voice toggling.
  2. Integrated `.textSelection(.enabled)` across question stems and chat responses, alongside explicit clipboard copy buttons (`NSPasteboard.general`).
  3. Expanded acoustic/phonetic mapping for common Science Bowl STT confusions (`"I have"` -> `"Half"`) and broadened surrender detection to prevent unwarranted `"Incorrect."` verdicts.
- **Rationale**: Provides an uninterrupted hands-free competition experience and makes study content accessible for note-taking and revision.

## ADR 08: 3-Chance Limit & Structured Surrender Progression
- **Context**: User noted: *"are you losing chat history and not recognizing that the user has given up? we should only give 3 chances to the user."*
- **Decision**:
  1. Implemented a deterministic 3-chance policy tracked via `currentQuestionAttempts` in `TutorViewModel`.
  2. On turns 1 and 2, when the student gives up or gets it wrong, the system delivers structured hints (`"(Hint 1/3)"`, `"(Hint 2/3)"`) without declaring "Incorrect" on surrender.
  3. On turn 3 (final attempt), if the student still hasn't answered correctly or surrenders again, the tutor provides the canonical answer (`"The correct answer is [Answer]. Let's try the next one!"`) and automatically advances to the next question.
- **Rationale**: Prevents infinite loops when a student is stuck, respects conversational surrender, and preserves competitive pacing.
