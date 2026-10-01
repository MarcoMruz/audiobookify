"""Which shelf a book goes on, from the subjects its publisher gave it."""

from __future__ import annotations

import re

# "Fiction / Fantasy / Epic" and "History -- Europe" are paths; the broad first part is the shelf.
_PATH = re.compile(r"\s*(?:/|--|;|>|›)\s*")
# BISAC ("FIC009000") and Dewey ("823.914") are for catalogues, not for her.
_CODE = re.compile(r"^(?:[A-Z]{3}\d{6}|[\d.]+)$")


def genre_from_subjects(subjects: list[str]) -> str | None:
    for subject in subjects:
        name = _PATH.split(subject.strip())[0].strip()
        if not name or _CODE.match(name):
            continue
        # Shouted words read as words; short ones may be real abbreviations.
        return name.capitalize() if name.isupper() and len(name) > 3 else name
    return None
