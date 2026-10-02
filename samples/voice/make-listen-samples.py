"""Write the short voice samples the Mac app plays from its Voice sheet.

Run from cli/: .venv/bin/python ../samples/voice/make-listen-samples.py
"""
import subprocess
import tempfile
from pathlib import Path

import numpy as np
import soundfile as sf

from audiobookify import synth, voicechoice
from audiobookify.omni import REFERENCE_TEXT

VOICES = Path.home() / "Library/Application Support/Audiobookify/voices"
OUT = Path(__file__).resolve().parents[2] / "app/Audiobookify/Resources/Listen"
STEPS = 16
SECOND = {
    "sk": "Na stole stojí hrnček čaju a vedľa neho leží stará kniha.",
    "en": "The old house at the end of the street was quiet and dark.",
}


def sample(language: str, choice: str) -> tuple[np.ndarray, int]:
    speaker = synth.speaker_for(language, choice, VOICES, False, STEPS)
    gap = np.zeros(int(speaker.sample_rate * synth.PAUSE_AFTER_SENTENCE), dtype=np.float32)
    texts = (REFERENCE_TEXT[language], SECOND[language])
    pieces = [np.concatenate([speaker.say_preset(text, "normal"), gap]) for text in texts]
    return np.concatenate(pieces), speaker.sample_rate


def encode(audio: np.ndarray, rate: int, target: Path) -> None:
    with tempfile.TemporaryDirectory() as tmp:
        wav = Path(tmp) / "in.wav"
        sf.write(str(wav), audio, rate)
        subprocess.run(["/opt/homebrew/bin/ffmpeg", "-y", "-loglevel", "error", "-i", str(wav),
                        "-c:a", "aac", "-b:a", "64k", str(target)], check=True)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for language in ("sk", "en"):
        for choice in voicechoice.offered(language):
            audio, rate = sample(language, choice)
            encode(audio, rate, OUT / f"{choice}-{language}.m4a")
            print(f"{choice}-{language}: {len(audio) / rate:.1f}s")


if __name__ == "__main__":
    main()
