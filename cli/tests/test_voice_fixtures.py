"""The iPhone voice is checked against these. They must be what Piper says."""

import json
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2] / "fixtures" / "voice"
VOICES = Path.home() / "Library" / "Application Support" / "Audiobookify" / "voices"


def load_reference():
    return json.loads((ROOT / "reference.json").read_text(encoding="utf-8"))


def test_every_sentence_has_a_reference():
    sentences = json.loads((ROOT / "sentences.json").read_text(encoding="utf-8"))
    reference = load_reference()["voices"]
    for voice, cases in sentences.items():
        assert [c["name"] for c in reference[voice]["cases"]] == [c["name"] for c in cases]


def test_the_reference_is_what_piper_says_today():
    from piper import PiperVoice

    for voice, entry in load_reference()["voices"].items():
        piper = PiperVoice.load(str(VOICES / f"{voice}.onnx"))
        for case in entry["cases"]:
            phonemes = piper.phonemize(case["text"])
            assert phonemes == case["phonemes"], case["name"]
            assert [piper.phonemes_to_ids(p) for p in phonemes] == case["ids"], case["name"]


def test_the_long_sentence_is_phonemised_to_the_end():
    case = next(c for c in load_reference()["voices"]["sk_SK-lili-medium"]["cases"]
                if c["name"] == "long")
    assert len(case["text"]) > 800
    spoken = "".join("".join(sentence) for sentence in case["phonemes"])
    assert spoken.rstrip().endswith(".")
