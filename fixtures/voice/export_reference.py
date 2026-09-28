"""Write what the real Piper voice says for every fixture sentence.

    cd cli && .venv/bin/python ../fixtures/voice/export_reference.py
"""

import importlib.metadata
import json
from pathlib import Path

from piper import PiperVoice, SynthesisConfig

HERE = Path(__file__).resolve().parent
VOICES = Path.home() / "Library" / "Application Support" / "Audiobookify" / "voices"


def main() -> None:
    sentences = json.loads((HERE / "sentences.json").read_text(encoding="utf-8"))
    out = {"piper": importlib.metadata.version("piper-tts"), "voices": {}}
    config = SynthesisConfig(length_scale=1.0, normalize_audio=True)

    for voice_name, cases in sentences.items():
        voice = PiperVoice.load(str(VOICES / f"{voice_name}.onnx"))
        entry = {"espeak_voice": voice.config.espeak_voice, "cases": []}
        for case in cases:
            phonemes = voice.phonemize(case["text"])
            entry["cases"].append({
                "name": case["name"],
                "text": case["text"],
                "phonemes": phonemes,
                "ids": [voice.phonemes_to_ids(p) for p in phonemes],
                "samples": [len(chunk.audio_float_array)
                            for chunk in voice.synthesize(case["text"], syn_config=config)],
            })
        out["voices"][voice_name] = entry

    (HERE / "reference.json").write_text(
        json.dumps(out, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
