# SPEC: Phase 05 - Native macOS Application & Sarathi Packaging

## Goal
Deliver a responsive, native macOS application with SwiftUI conforming to Sarathi execution and token minimization policies.

## Requirements
1. **macOS Native SwiftUI App (`ScienceBowlLearner.app`)**:
   - NavigationSplitView sidebar: Disciplines, Topics, Tiers, Model Controls, Audio Controls.
   - Question Pane: Stem, badges, multiple choice cards with interactive answer triggers.
   - Chat Pane: Interactive dialogue stream with auto-scroll.
   - Model Management Sheet: In-app modal for downloading and loading models.
2. **Sarathi Build Governance**:
   - Complete `.sarathi.yaml` action declarations (`ingest_corpus`, `build_macos`, `package_app`, `check_swift`).
   - Clean out-of-band build execution with zero raw terminal pollution.
3. **Legal Compliance**:
   - Strictly enforced PolyForm Noncommercial License with AI-training prohibitions.
