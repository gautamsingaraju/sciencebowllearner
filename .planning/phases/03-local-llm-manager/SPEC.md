# SPEC: Phase 03 - Local Model Runner, Downloader & VRAM Lifecycle

## Goal
Provide full local model management inside the native macOS application without external dependencies on Ollama, and without packaging heavy model binaries in git.

## Requirements
1. **No Bundled Models in Repo**:
   - Repository stays lightweight; users download models on demand.
2. **In-App Downloader (`ModelDownloadManager`)**:
   - Stream model downloads from HuggingFace / GitHub releases directly to `models/`.
   - Real-time download progress bar and speed tracking.
   - Ability to delete downloaded weights.
3. **Direct Subprocess Inference Runner (`LocalLLMManager`)**:
   - Spawn and manage `llama-server` process bound to local loopback port 8088.
   - Configure Apple Silicon Metal GPU acceleration (`-ngl 99`, continuous batching, 4k context).
4. **Explicit Load & Unload Lifecycle**:
   - Dedicated "Load into VRAM" action.
   - Dedicated "Unload Model" action to completely terminate the process and reclaim VRAM.
