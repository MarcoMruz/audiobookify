"""The Swift port is checked against these. They must be what Python does today."""

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "fixtures" / "reading"


def units():
    return json.loads((ROOT / "units.json").read_text(encoding="utf-8"))


def test_every_ported_function_has_recorded_cases():
    recorded = units()
    for name in ("normalise_whitespace", "detect_language", "speak", "split_sentences",
                 "chunk_text", "strip_non_narrative", "drop_repeated_title",
                 "drop_running_lines", "is_contents_page", "book_matter", "clean_chapters",
                 "split_front_matter", "localise_titles"):
        assert len(recorded.get(name, [])) >= 3, name


def test_recorded_cases_still_hold():
    from fixtures_replay import replay  # fixtures/reading/record.py, on sys.path in conftest
    failures = [f"{name}#{i}" for name, cases in units().items()
                for i, case in enumerate(cases) if not replay(name, case)]
    assert failures == []


def test_every_sample_book_is_exported():
    names = {p.stem for p in (ROOT / "books").glob("*.json")}
    assert {"slovak-epub", "alice-epub", "slovak-notes-md", "ukazka-md",
            "slovak-classic-pdf"} <= names
