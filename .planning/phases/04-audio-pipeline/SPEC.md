# SPEC: Phase 04 - Neural Audio Pipeline (Kokoro-82M & Native Fallback)

## Goal
Deliver realistic competition-style voice reading for question stems and Socratic tutor responses.

## Requirements
1. **Kokoro-82M ONNX Integration**:
   - Support for downloading and loading Kokoro-82M weights.
   - Cached audio playback from `data/audio_cache/`.
2. **macOS Native Speech Fallback (`SpeechManager`)**:
   - Integrated `AVSpeechSynthesizer` with enhanced US English voices.
   - Natural speech rate control (0.4x to 0.7x speed slider).
3. **Competition Audio Mode**:
   - One-click stem playback.
   - Auto-read toggle for seamless hands-free practice.
