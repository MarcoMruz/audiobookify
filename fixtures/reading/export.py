"""Write the parity fixtures.

    cd cli && .venv/bin/python ../fixtures/reading/export.py
"""

import json
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
BOOKS = {
    "slovak-epub": ROOT / "samples" / "slovak.epub",
    "alice-epub": ROOT / "samples" / "alice.epub",
    "slovak-notes-md": ROOT / "samples" / "slovak-notes.md",
    "ukazka-md": HERE / "books" / "ukazka.md",
    "slovak-classic-pdf": ROOT / "samples" / "slovak_classic.pdf",
}


def record_units():
    target = HERE / "units.json"
    env_path = str(HERE)
    subprocess.run(
        [sys.executable, "-m", "pytest", "tests", "-q", "-p", "record",
         "--record-to", str(target), "-p", "no:cacheprovider",
         "--deselect", "tests/test_reading_fixtures.py"],
        cwd=ROOT / "cli", check=False,
        env={**__import__("os").environ, "PYTHONPATH": env_path})


def export_book(name, path):
    from audiobookify.chunking import chunk_text
    from audiobookify.epub import extract_epub
    from audiobookify.markdown import extract_markdown
    from audiobookify.pdf import extract_pdf, _page_text
    from audiobookify.speech import speak

    reader = {".epub": extract_epub, ".pdf": extract_pdf, ".md": extract_markdown}[path.suffix]
    book = reader(str(path))
    out = {"source": str(path.relative_to(ROOT)), "title": book.title, "author": book.author,
           "language": book.language, "genre": book.genre, "chapters": []}
    for chapter in book.chapters:
        chunks = chunk_text(chapter.text, language=book.language)
        out["chapters"].append({"title": chapter.title, "text": chapter.text, "chunks": [
            {"text": c.text, "ends_sentence": c.ends_sentence, "ends_paragraph": c.ends_paragraph,
             "spoken": speak(c.text.replace("\n", " ").strip(), book.language)}
            for c in chunks]})
    if path.suffix == ".pdf":
        from pypdf import PdfReader
        out["pages"] = [_page_text(page) for page in PdfReader(str(path)).pages]
    (HERE / "books" / f"{name}.json").write_text(
        json.dumps(out, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    sys.path.insert(0, str(ROOT / "cli"))
    record_units()
    for name, path in BOOKS.items():
        export_book(name, path)
    print("wrote", HERE / "units.json", "and", len(BOOKS), "books")
