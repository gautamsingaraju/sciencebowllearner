"""
Kokoro-82M ONNX Speech Synthesis Engine.
Synthesizes speech into cached WAV files for instant low-latency playback.
"""

from __future__ import annotations
import hashlib
import logging
from pathlib import Path
from typing import Optional

logger = logging.getLogger("TTSManager")


class KokoroTTSManager:
    def __init__(self):
        self.models_dir = Path.home() / "models"
        self.model_path = self.models_dir / "kokoro-v0_19.onnx"
        self.voices_path = self.models_dir / "voices.bin"
        self.cache_dir = Path.home() / ".cache" / "sciencebowllearner" / "audio"
        self.cache_dir.mkdir(parents=True, exist_ok=True)
        self._kokoro = None

    def is_available(self) -> bool:
        return self.model_path.exists() and self.voices_path.exists()

    def _get_engine(self):
        if self._kokoro is None and self.is_available():
            try:
                from kokoro_onnx import Kokoro
                self._kokoro = Kokoro(str(self.model_path), str(self.voices_path))
                logger.info("✓ Kokoro-82M ONNX engine initialized.")
            except Exception as e:
                logger.warning(f"Failed to load Kokoro-82M ONNX: {e}")
        return self._kokoro

    def synthesize(self, text: str, voice: str = "af_sarah", speed: float = 1.0) -> Optional[Path]:
        engine = self._get_engine()
        if not engine:
            return None

        clean_text = text.replace("<think>", "").replace("</think>", "").strip()
        if not clean_text:
            return None

        text_hash = hashlib.sha256(f"{clean_text}:{voice}:{speed}".encode("utf-8")).hexdigest()
        out_wav = self.cache_dir / f"{text_hash}.wav"

        if out_wav.exists() and out_wav.stat().st_size > 1000:
            return out_wav

        try:
            import soundfile as sf
            samples, sample_rate = engine.create(clean_text, voice=voice, speed=speed)
            sf.write(str(out_wav), samples, sample_rate)
            return out_wav
        except Exception as e:
            logger.error(f"Kokoro synthesis failed: {e}")
            return None
