# Science Bowl Learner Prompt Library

This directory contains the 3 core prompt templates used by the Socratic inference engine. Each file is loaded dynamically by `SocraticPromptContract.swift` at runtime and can be inspected or tuned directly.

---

### Active Prompts Inventory

1. **`socratic_tutor.txt`**
   - **Role**: Socratic Coach (Jane Street methodology).
   - **Purpose**: Delivers progressive hints across Turns 1, 2, and 3 without giving away the answer prematurely:
     - **Turn 1**: First Principles Foundation (governing laws & cellular mechanisms).
     - **Turn 2**: Comparative Distractor Elimination & Directional Clue.
     - **Turn 3**: Conceptual Synthesis & Canonical Answer Reveal.
   - **Constraints**: Plain text only (no markdown bold/italics), concise, zero pronunciation/phonetic commentary.

2. **`stt_acoustic_correction.txt`**
   - **Role**: Silent Speech-to-Text (STT) Acoustic Cleaner.
   - **Purpose**: Cleans up acoustic transcription artifacts produced by noisy microphone or speech recognition input (e.g. mapping `"a channels"` $\rightarrow$ `"W) Ion CHANNELS"` or `"new kiss"` $\rightarrow$ `"Nucleus"`).
   - **Constraints**: Strictly silent acoustic repair. Never surfaces *"phonetic error"* or critiques pronunciation. Outputs only the cleaned intended term or choice.

3. **`canonical_answer_generation.txt`**
   - **Role**: On-Demand Competition Moderator.
   - **Purpose**: Generates the authoritative competition answer key whenever a question in the corpus lacks a pre-recorded canonical answer.
   - **Constraints**: Outputs the concise canonical answer key only (zero reasoning traces, zero explanations).

---

### Parameter Placeholders Used in Templates
- `{{STEM}}`: Question stem text.
- `{{FORMAT}}`: Multiple Choice or Short Answer.
- `{{CHOICES}}`: Formatted competition choices (`W) ... X) ... Y) ... Z) ...`).
- `{{CANONICAL_ANSWER}}`: Official correct answer.
- `{{DISCIPLINE}}`: Subject discipline (e.g., Biology, Physics, Chemistry).
- `{{SUBTOPIC}}`: Topic category (e.g., Cell Molecular, Quantum Mechanics).
- `{{STUDENT_TURNS}}`: Current attempt number (1, 2, or 3).
- `{{USER_ATTEMPT}}`: Spoken or typed response from the student.
