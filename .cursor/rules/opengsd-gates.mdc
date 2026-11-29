---
description: Hard runtime guardrail enforcing OpenGSD gate boundaries and spec-first workflow before file mutations.
globs: *
alwaysApply: true
sarathi_version: 1.0.0
---

<!-- OPENGSD_MANAGED_RULE_START v1.0.0 -->
# OpenGSD Lifecycle & Gate Enforcement Guardrails

This project uses **OpenGSD** (`@opengsd/gsd-core`) structured lifecycle gates and spec-driven execution under `.planning/`.

## 1. No-Plan-No-Code Gate (Hard Stop)
- **Do NOT modify implementation source code** (e.g. `src/`, `app/`, `lib/`, `pkg/`, `tests/`) without an active, approved plan in `.planning/phases/`.
- Routine/minor single-file fixes must be routed through `/gsd-quick`.
- Before modifying or adding code for a phase, verify that:
  1. The phase folder exists: `.planning/phases/{N}-{name}/`
  2. The task plan is signed off: `{N}-{M}-PLAN.md` exists and is marked approved.

## 2. Context-Before-Plan Gate
- Do NOT generate or execute `{N}-{M}-PLAN.md` until ambiguous design decisions, interfaces, schemas, and failure modes are locked in `{N}-CONTEXT.md`.
- Inspect code assumptions and address gray-area decisions via `/gsd-discuss-phase {N}` before planning.

## 3. UI Design Gate (Frontend & Interfaces)
- For any phase modifying UI components, pages, or styling, `{N}-UI-SPEC.md` must be completed and audited before task plans are formulated.

## 4. TDD & Spec Verification Gate
- For domain logic, APIs, and critical components, require `--tdd` planning so each task pairs failing tests with implementation.
- Post-execution verification must run `/gsd-verify-work {N}` creating `{N}-VERIFICATION.md` before updating `STATE.md`.
- A phase cannot be marked complete merely because code files were edited; behavioral gaps must be zero.

## 5. Built-in Techniques & Specialist Reviews
- **Cross-AI Plan Review**: Run `/gsd-review --phase {N} --all` (or external CLIs) to critique `{N}-{M}-PLAN.md` before coding.
- **Nyquist Test Coverage Audit**: Run `/gsd-validate-phase {N}` to retroactively verify test-to-spec coverage without mutating implementation code.
- **Deep Code Review & Fallow Structural Analysis**: Run `/gsd-code-review {N}` or `/gsd-audit-fix` before declaring a milestone complete.
- **AI Integration & Evaluations**: For LLM features, create `AI-SPEC.md` via `/gsd-ai-integration-phase` and audit via `/gsd-eval-review {N}`.

## 6. Sarathi Build & Test Shielding Integration
- When executing tests and builds during verification or TDD loops, **NEVER run raw shell commands** (`pytest`, `npm test`, `cargo build`).
- Route all validations through Sarathi's MCP tool interface to conserve token budget and capture structured 3-line diagnostic digests.
<!-- OPENGSD_MANAGED_RULE_END -->
