---
description: Mandatory rules enforcing Sarathi tool calling for builds/tests, explicitly prohibiting raw terminal execution and conserving tokens.
globs: *
alwaysApply: true
sarathi_version: 1.0.0
---

<!-- SARATHI_MANAGED_RULE_START v1.0.0 -->
# Sarathi AI Safety & Token Minimization Policy

## 1. Explicit Prohibition of Direct Terminal Builds & Scripts
- **NEVER execute builds, tests, linters, or diagnostics directly in the shell/terminal** (e.g. `npm test`, `pytest`, `cargo build`, `make`, `kubectl`, `.sh` scripts).
- Direct terminal execution dumps thousands of noisy lines into the context window, causing massive token burn and running the risk of runaway or destructive processes.
- All builds, test runs, and validations MUST go through the **`sarathi` MCP tool interface** via `search_capabilities` and `get_job_status`.

## 2. Token Conservation & Clean Context Hygiene
- **Never tail or read raw build log files:** Never call `cat`, `tail`, `grep`, or file read tools on `~/.sarathi/logs/*` or project log directories.
- Sarathi runs the build out-of-band and extracts a compact **one-line failure digest** or pass summary. That digest is all the LLM needs to diagnose and fix the issue.
- **Synchronous fast returns:** Pass `wait_ms: 3000` to `search_capabilities` for quick checks so the result returns in a single turn without polling loops.
- If a job takes longer, poll `get_job_status` with the returned `job_id` only according to the backoff interval returned.

## 3. Human-in-the-Loop & Safe Action Safeguards
- Sensitive actions (`deploy`, `publish`) are protected and require explicit confirmation in the Sarathi Cockpit at `http://127.0.0.1:8765/`.
- **Git Commit**: Propose commit messages via Sarathi capability `commit` (`~/.sarathi/commit-message-<repo>.txt`). Do not run raw `git commit` directly.
- **Git Push (When User Asks)**: Never execute raw `git push` directly in the terminal. When the human user explicitly asks to push in the conversation, agents MUST call the Sarathi MCP capability `push` (`{"capability": "push", "user_confirmed": true}`). Sarathi will execute the pre-push safety audits (branch protection, clean working tree, force-push blocker) and push safely.
- Use `repo_status` via Sarathi to inspect branch state and dirty files instead of running raw `git status`.

## 4. Architecture Synchronization
- `architecture.md` documents the system architecture, boundaries, components, and data flows.
- On every commit or architectural change, `architecture.md` must be reviewed and updated to reflect any new modules, interfaces, or workflow adjustments.
<!-- SARATHI_MANAGED_RULE_END -->
