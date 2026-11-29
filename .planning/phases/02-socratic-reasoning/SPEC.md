# SPEC: Phase 02 - Pedagogical & Socratic Reasoning Engine

## Goal
Implement the Jane Street Socratic methodology with chain-of-thought reasoning models (DeepSeek-R1 / QwQ / Qwen2.5) to guide students through competitive STEM questions without giving away answers.

## Requirements
1. **Jane Street Socratic Alignment**:
   - Diagnostic question loops to place baseline understanding.
   - Real-time skill map tracking from Level 0 to Level 5.
   - Single-question turn discipline (no lectures).
2. **Reasoning Model Prompting**:
   - Prompt engineering forcing internal reasoning over first principles (mechanisms, laws, formulas).
   - Strip raw reasoning tokens (`<think>...</think>`) before UI presentation.
3. **Pluggable Architecture**:
   - `ReasoningEngineProtocol` using Strategy Pattern.
   - `InternalManagedReasoningEngine` communicating with locally spawned Metal runner.
   - `MockReasoningEngine` for offline deterministic fallback.
