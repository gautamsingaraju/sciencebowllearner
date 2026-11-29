# Science Bowl Learner Roadmap

## Milestones

- [x] **Milestone 1: Core Engine & Native macOS MVP** (Completed)
- [ ] **Milestone 2: Competitive Tournament Mode & Spaced Review** (Upcoming)
- [ ] **Milestone 3: WebAssembly / Universal Multi-Platform Client** (Future)

---

## Phases for Milestone 1

### Phase 01: Corpus Ingestion & Taxonomy Normalization
- **Goal**: Extract 12,018 questions from Anki package into normalized JSON, SQLite, and hierarchical taxonomy.
- **Artifacts**: `scripts/ingest_corpus.py`, `data/corpus.json`, `data/taxonomy.json`, `data/corpus.db`.
- **Status**: Complete

### Phase 02: Pedagogical & Socratic Tutor Integration
- **Goal**: Ingest Jane Street Socratic Tutor skill, map 0–5 proficiency levels, and establish Socratic prompt contracts.
- **Artifacts**: `.agents/skills/socratic-tutor/SKILL.md`, `macOS/Sources/ReasoningEngine.swift`.
- **Status**: Complete

### Phase 03: Internal Model Runner & VRAM Lifecycle Management
- **Goal**: Build local LLM inference management directly inside the app with explicit load, unload, and download features.
- **Artifacts**: `macOS/Sources/LocalLLMManager.swift`, `macOS/Sources/ModelCatalog.swift`, `macOS/Sources/ModelDownloadManager.swift`, `macOS/Sources/CuratedModelRegistry.swift`.
- **Status**: Complete

### Phase 04: Neural Audio Pipeline (Kokoro-82M & Native Fallback)
- **Goal**: Deliver moderator voice reading at competition speed using Kokoro-82M weights with fallback to macOS `AVSpeechSynthesizer`.
- **Artifacts**: `macOS/Sources/SpeechManager.swift`, `server/tts_manager.py`.
- **Status**: Complete

### Phase 05: Native macOS App UI & Sarathi Build Packaging
- **Goal**: SwiftUI native application with drawer, question stem, LaTeX/choice layout, Socratic chat, model management modal, and Sarathi action configuration.
- **Artifacts**: `macOS/Sources/main.swift`, `macOS/Sources/ModelManagerSheet.swift`, `scripts/package_mac_app.sh`, `.sarathi.yaml`.
- **Status**: Complete

### Phase 06: Modular Engines, Speech Normalization & Comprehensive Testing
- **Goal**: Decompose monolithic logic into QuizEngine, ScoreEngine, DrillEngine, and SpeechEngineProtocols; implement phonetic STT normalizer, anti-leakage prompt history filtering, score clearing, and automated unit test suite.
- **Artifacts**: `macOS/Sources/QuizEngine.swift`, `macOS/Sources/ScoreEngine.swift`, `macOS/Sources/DrillEngine.swift`, `macOS/Sources/SpeechEngineProtocols.swift`, `macOS/Tests/`.
- **Status**: Complete
