"""Opening a book, and keeping the last one opened.

The voice sheet asks for an estimate every time a chapter is ticked; reading a
scanned PDF again each time would OCR every page again.
"""

from __future__ import annotations

import threading
from dataclasses import replace
from pathlib import Path
from typing import Callable

from .book import Book
from .epub import extract_epub
from .errors import UnsupportedFileError
from .markdown import SUFFIXES as MARKDOWN_SUFFIXES, extract_markdown
from .pdf import extract_pdf

SUPPORTED_SUFFIXES = (".epub", ".pdf", *MARKDOWN_SUFFIXES)

OcrPageFn = Callable[[int, int], None]


def parse_book(path: Path, on_ocr_page: OcrPageFn | None = None) -> Book:
    suffix = path.suffix.lower()
    if suffix not in SUPPORTED_SUFFIXES:
        raise UnsupportedFileError()
    if suffix == ".epub":
        return extract_epub(str(path))
    if suffix in MARKDOWN_SUFFIXES:
        return extract_markdown(str(path))
    return extract_pdf(str(path), on_ocr_page=on_ocr_page)


class BookCache:
    """The last book read, kept while the file on disk is unchanged."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._key: tuple[str, int] | None = None
        self._book: Book | None = None

    def parse(self, path_value: str, on_ocr_page: OcrPageFn | None = None) -> Book:
        path = Path(path_value).expanduser()
        try:
            key = (str(path.resolve()), path.stat().st_mtime_ns)
        except OSError:
            key = None
        with self._lock:
            if key is not None and key == self._key and self._book is not None:
                return _copy(self._book)
        book = parse_book(path, on_ocr_page)
        with self._lock:
            self._key, self._book = key, book
        return _copy(book)


def _copy(book: Book) -> Book:
    """Callers reassign language and chapters; the kept book must not see it."""
    return replace(book, chapters=list(book.chapters))
