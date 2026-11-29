# Phase 06: Modular Engines, Speech Normalization & Comprehensive Testing

## Status: Complete
**Date**: November 27, 2026

## Objective
Refactor monolithic coordinator logic into decoupled, single-responsibility engines (`QuizEngine`, `ScoreEngine`, `DrillEngine`, `SpeechEngineProtocols`), implement phonetic recognition normalization, eliminate LLM hallucination and answer leakage bugs, and add a comprehensive automated unit test suite.

## Delivered Components

### 1. Engine Extraction
- `QuizEngine.swift`:
  - Question drawing with discipline, subtopic, and tier filters.
  - Canonical multiple-choice choice parsing (e.g. `X) OPTION` -> letter + text).
  - Robust answer evaluation supporting exact letter, prefix letter + option text, full option string, and fuzzy concept matching.
  - OCR marker cleanup (strips trailing tildes `~~~~`, hyphens).
  - Alternate accepted answers extraction via `(ACCEPT: ...)` and regex-based multi-variant recognition.
  - Stripping of embedded `(Solution: ...)` tutor notes.
  - Surrender phrase detection (`"I don't know"`, `"no idea"`, `"skip"`, `"pass"`, etc.).
  - Navigation intent detection (`"next question"`, `"ok next"`, `"next please"`, `"move on"`).
- `ScoreEngine.swift`:
  - Official Science Bowl scoring rules: $+4$ points per correct toss-up.
  - Speed streak multiplier ($1.5\times$) when streak $\ge 3$.
  - Early buzz interrupt penalty ($-4$ points) on incorrect answers.
  - Session statistics reset and persistent profile score wipe via `ScoreEngine.shared.clearAllHistory()`.
- `DrillEngine.swift`:
  - Supports 4 competitive practice modes:
    - `standard`: Random draw filtered by active discipline/subtopic/tier.
    - `weakTopicDrill`: Prioritizes user's lowest accuracy topics from `StudentProfileManager`.
    - `rapidFireBuzzer`: Fast-paced toss-up drills with buzzer penalties.
    - `eliminationSim`: Simulated competition match with consecutive miss elimination.
- `SpeechEngineProtocols.swift`:
  - Defines `@MainActor public protocol STTEngineProtocol` and `@MainActor public protocol TTSEngineProtocol` for pluggable, testable speech subsystems.

### 2. Speech & Voice Enhancements
- `VoiceInputManager.swift`:
  - **Startup-Only Permission Invariant**: Proactively requests microphone and speech recognition authorizations ONCE upon initial app launch, tracked via persistent `UserDefaults`. Never prompts mid-session or at first use.
  - Pre-display phonetic normalizer (`applyPhoneticCorrection`): maps homophones like `"Z"` / `"the"`, `"X"` / `"eggs"`, `"W"` / `"double you"`, `"Y"` / `"why"`, `"Half"` / `"I have"`, and vocal navigation cues like `"next question"`.
  - Contextual string biasing: registers key vocabulary with `SFSpeechAudioBufferRecognitionRequest.contextualStrings` to prime Apple's neural acoustics for scientific terms and numerical answers.

### 3. Anti-Leakage & Non-Hallucination Protections
- `LocalLLMManager.swift`:
  - History sanitizer: strictly omits assistant messages containing canonical answers before querying the LLM. Only passes previous student attempts.
  - Thinking extraction: removes `<think>...</think>` tags and reasoning content, returning only the final answer.
  - Surrender protection: guards against the model echoing `"I don't know"` back to the student.
- `TutorViewModel.swift`:
  - Automatic advancement to the next question upon correct answer and explanation.
  - Strict verdict overrides: immediately prepends `"Correct!"` or `"Incorrect."` based on `QuizEngine` ground-truth evaluation. If the student surrendered or requested help (e.g. `"I don't know can you give me an answer"`), any verdict (`"Correct!"`, `"Incorrect."`, `"Wrong."`) is stripped and replaced with constructive Socratic guidance.
- UI Accessibility & Copyability:
  - Both question stem and tutor chat messages have `.textSelection(.enabled)` and dedicated clipboard copy buttons (`NSPasteboard`).

### 4. Comprehensive Unit Test Suite
- `Package.swift`: Added `ScienceBowlLearnerTests` target.
- `Tests/QuizEngineTests.swift`: 13 test cases covering exact letter, option prefixes, short answer, fuzzy match, surrender phrases, navigation variants, tilde cleaning, solution stripping, and `(ACCEPT: ...)` alternatives.
- `Tests/ScoreEngineTests.swift`: 6 test cases covering toss-up scoring, streak multipliers, early buzz penalties, and session reset.
- `Tests/DrillEngineTests.swift`: 4 test cases testing mode defaults, icons, weak topic fallback, and elimination simulation.
- `Tests/SpeechAndPromptTests.swift`: 6 test cases testing phonetic corrections and Socratic prompt role enforcement.
- **Verification**: 29 unit tests pass in ~1.2s.
