"""Record what the Mac converter does with audio-side rules, for the Swift kit.

Run from cli/:  .venv/bin/python ../fixtures/audio/export.py
"""
from __future__ import annotations

import json
import math
import re
import subprocess
import tempfile
from pathlib import Path

import numpy as np

from audiobookify.audio import write_wav
from audiobookify.chunking import Chunk
from audiobookify.estimate import Progress, humanise
from audiobookify.library import write_manifest
from audiobookify.sidecar import _slug
from audiobookify.synth import SPEED_PRESETS, Speaker, pause_after, resolve_speed

HERE = Path(__file__).resolve().parent
SIGNALS = HERE / "signals"
RATE = 22050

SLUG_CASES = [
    "Alice's Adventures in Wonderland", "Povesti: zväzok 1", "  Ľudové   rozprávky  ",
    "Chapter 1 — The Beginning!", "?!…", "", "A" * 80, "Kapitola 1/2", "e\u0301 decomposed",
    "Tab\tand\nnewline", "under_score-dash", "Čo je nové? (2. vydanie)", "日本語のタイトル",
    "ﬁrst ligature", "emoji 📚 book",
]
PAUSE_CASES = [
    (Chunk("Veta.", ends_sentence=True, ends_paragraph=False), False),
    (Chunk("Koniec odseku.", ends_sentence=True, ends_paragraph=True), False),
    (Chunk("pol vety", ends_sentence=False, ends_paragraph=False), False),
    (Chunk("pol vety", ends_sentence=False, ends_paragraph=True), False),
    (Chunk("Nadpis.", ends_sentence=True, ends_paragraph=True), True),
]
TITLES = ["Kapitola 1", "Kapitola 1.", "Kapitola 1...", "Dr.", "", "...", "Part 2. ", "Title.\n"]
PROGRESS_CASES = [(0, 100, 5.0), (10, 100, 2.0), (3, 100, 10.0), (50, 100, 1.0), (100, 100, 30.0),
                  (120, 100, 30.0), (5, 0, 3.0), (40, 100, 0.0)]
HUMANISE_CASES = [None, 0, 44.9, 45, 89, 90, 149.9, 150, 3599, 3600, 3600 + 7 * 60 + 29,
                  3600 + 8 * 60, 7200, 7200 + 30 * 60, 36000]


def ebur128(path: Path) -> tuple[float, float]:
    err = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", str(path),
                          "-af", "ebur128=peak=true", "-f", "null", "-"],
                         capture_output=True, text=True, check=True).stderr
    summary = err[err.rindex("Summary:"):]
    integrated = float(re.search(r"I:\s+(-?[\d.]+|-inf) LUFS", summary).group(1))
    peak = float(re.search(r"Peak:\s+(-?[\d.]+|-inf) dBFS", summary).group(1))
    return integrated, peak


def signals() -> dict[str, np.ndarray]:
    t = np.arange(RATE * 4) / RATE
    rng = np.random.default_rng(1770)
    tone = (0.1 * np.sin(2 * np.pi * 1000 * t)).astype(np.float32)
    gap = np.concatenate([tone[: RATE * 2], np.zeros(RATE * 3, np.float32), tone[: RATE]])
    noise = (0.05 * rng.standard_normal(RATE * 4)).astype(np.float32)
    # A sine at a quarter of the rate, phase-shifted so no sample lands on a crest:
    # the true peak sits about 3 dB above the sample peak.
    quarter = (0.5 * np.sin(2 * np.pi * (RATE / 4) * t + np.pi / 4)).astype(np.float32)
    low = (0.3 * np.sin(2 * np.pi * 60 * t)).astype(np.float32)
    quiet = (1e-5 * rng.standard_normal(RATE * 2)).astype(np.float32)
    speaker = Speaker.for_language("sk", allow_download=False)
    voice = np.concatenate([np.concatenate([speaker.say(text, SPEED_PRESETS["normal"]),
                                            np.zeros(int(RATE * 0.3), np.float32)])
                            for text in ["Dobrý deň, toto je ukážka slovenského hlasu.",
                                         "Kapitola prvá sa začína na ďalšej strane.",
                                         "Ľudia v meste hovorili o tom, čo sa stalo včera večer."]])
    return {"tone-1k": tone, "tone-gap": gap, "noise": noise, "quarter-rate": quarter,
            "low-60hz": low, "near-silence": quiet, "silence": np.zeros(RATE * 2, np.float32),
            "voice-sk": voice.astype(np.float32)}


def main() -> None:
    SIGNALS.mkdir(parents=True, exist_ok=True)
    loudness = []
    for name, samples in signals().items():
        path = SIGNALS / f"{name}.wav"
        write_wav(str(path), samples, RATE)
        integrated, peak = ebur128(path)
        loudness.append({"file": f"signals/{name}.wav", "integrated": integrated, "true_peak": peak if math.isfinite(peak) else None})

    with tempfile.TemporaryDirectory() as folder:
        manifest_path = write_manifest(Path(folder), title="Povesti", author="Pavol Dobšinský",
                                       language="sk", kind="chapters",
                                       chapters=[{"title": "Úvod", "seconds": 12.35},
                                                 {"title": "Soľ nad zlato", "seconds": 600.0}],
                                       total_seconds=612.35)
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))

    reference = {
        "speed": {name: resolve_speed(name) for name in ["slower", "normal", "faster", "unknown", " Faster "]},
        "pauses": [{"text": c.text, "ends_sentence": c.ends_sentence, "ends_paragraph": c.ends_paragraph,
                    "is_title": title, "seconds": pause_after(c, is_title=title)} for c, title in PAUSE_CASES],
        "title_chunks": [{"title": t, "text": t.rstrip(".") + "."} for t in TITLES],
        "silence_samples": {str(s): int(RATE * s) for s in [0.45, 0.55, 0.30, 0.05]},
        "slug": [{"in": s, "out": _slug(s)} for s in SLUG_CASES],
        "progress": [{"done": d, "total": n, "elapsed": e,
                      "fraction": Progress(d, n, e).fraction, "remaining": Progress(d, n, e).seconds_remaining}
                     for d, n, e in PROGRESS_CASES],
        "humanise": [{"seconds": s, "out": humanise(s)} for s in HUMANISE_CASES],
        "loudness": loudness,
        "manifest": manifest,
    }
    (HERE / "reference.json").write_text(json.dumps(reference, ensure_ascii=False, indent=2) + "\n",
                                         encoding="utf-8")


if __name__ == "__main__":
    main()
