#!/usr/bin/env python3
import sys
import hashlib
import os
from pathlib import Path

def main():
    if len(sys.argv) < 2:
        print("Usage: kokoro_synth.py <text> [voice] [speed]", file=sys.stderr)
        sys.exit(1)

    text = sys.argv[1].strip()
    voice = sys.argv[2] if len(sys.argv) > 2 else "af_sarah"
    speed = float(sys.argv[3]) if len(sys.argv) > 3 else 1.0

    models_dir = Path.home() / "models"
    model_path = models_dir / "kokoro-v0_19.onnx"
    voices_path = models_dir / "voices.bin"

    if not model_path.exists() or not voices_path.exists():
        print(f"Error: Kokoro weights not found at {model_path}", file=sys.stderr)
        sys.exit(2)

    cache_dir = Path.home() / ".cache" / "sciencebowllearner" / "audio"
    cache_dir.mkdir(parents=True, exist_ok=True)

    text_hash = hashlib.sha256(f"{text}:{voice}:{speed}".encode("utf-8")).hexdigest()
    out_wav = cache_dir / f"{text_hash}.wav"

    if out_wav.exists() and out_wav.stat().st_size > 1000:
        print(str(out_wav))
        sys.exit(0)

    try:
        from kokoro_onnx import Kokoro
        import soundfile as sf

        kokoro = Kokoro(str(model_path), str(voices_path))
        samples, sample_rate = kokoro.create(text, voice=voice, speed=speed)
        sf.write(str(out_wav), samples, sample_rate)
        print(str(out_wav))
    except Exception as e:
        print(f"Synthesis failed: {e}", file=sys.stderr)
        sys.exit(3)

if __name__ == "__main__":
    main()
