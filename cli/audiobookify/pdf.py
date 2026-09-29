"""PDF reading: direct text layer first, on-device OCR when the book is scanned."""

from __future__ import annotations

import unicodedata
from dataclasses import dataclass
from typing import Callable

from pypdf import PdfReader
from pypdf.errors import PdfReadError

from .book import Book, Chapter, localise_titles, normalise_whitespace
from .errors import DrmProtectedError, NoTextFoundError, UnreadableFileError
from .language import detect_language, normalise_code, resolve_language
from .narrative import book_matter, clean_chapters, drop_running_lines
from .ocr import ocr_pdf

#: A typeset page of prose carries well over a thousand characters. A scanned
#: page carries only whatever stray text the scanner software left behind --
#: usually a page number, sometimes nothing at all. 100 sits far enough above
#: the noise floor and far enough below real prose that the gap is unambiguous.
SCANNED_CHARS_PER_PAGE = 100

#: When a PDF has no bookmarks there is nothing to derive real chapters from,
#: so pages are grouped into listenable parts of roughly this length.
PAGES_PER_PART = 25

ProgressFn = Callable[[int, int], None]


@dataclass
class PageAnalysis:
    page_count: int
    total_characters: int
    is_scanned: bool

    @property
    def characters_per_page(self) -> float:
        return self.total_characters / self.page_count if self.page_count else 0.0


def analyse_pages(page_texts: list[str],
                  threshold: int = SCANNED_CHARS_PER_PAGE) -> PageAnalysis:
    """Decide whether a PDF is a scan of paper rather than a real text document.

    Pure function so the threshold behaviour is testable without a PDF.
    """
    page_count = len(page_texts)
    total = sum(len(text.strip()) for text in page_texts)
    mean = total / page_count if page_count else 0.0
    return PageAnalysis(
        page_count=page_count,
        total_characters=total,
        is_scanned=page_count > 0 and mean < threshold,
    )


def extract_pdf(path: str, on_ocr_page: ProgressFn | None = None) -> Book:
    reader = _open(path)
    page_texts = [_page_text(page) for page in reader.pages]
    analysis = analyse_pages(page_texts)

    was_scanned = analysis.is_scanned
    if was_scanned:
        # There is no text layer to read the language from, so the first pass
        # guesses from whatever stray characters exist, OCRs with that, then
        # re-checks against the recognised text.
        language = detect_language("\n".join(page_texts))
        page_texts = ocr_pdf(path, language=language, on_page=on_ocr_page)

    page_texts = [unicodedata.normalize("NFC", normalise_whitespace(text)) for text in page_texts]
    if not any(page_texts):
        raise NoTextFoundError()

    # Only a print layout repeats a line at the same edge of many pages, so
    # this has to happen while the pages are still separate things.
    page_texts = drop_running_lines(page_texts)
    # Blanked rather than removed, so bookmarks still point at the right page.
    page_texts = ["" if matter else text
                  for text, matter in zip(page_texts, book_matter(page_texts))]

    metadata = reader.metadata or {}
    sample = "\n".join(page_texts[:10])
    language = resolve_language(_pdf_language(reader), sample)
    chapters = clean_chapters(_chapters(reader, page_texts, use_outline=not was_scanned))
    book = Book(
        title=_clean(metadata.get("/Title")) or "Audiobook",
        author=_clean(metadata.get("/Author")) or "Unknown",
        chapters=localise_titles(chapters, language),
        language=language,
        was_scanned=was_scanned,
    )
    if not book.chapters:
        raise NoTextFoundError()
    return book


def _open(path: str) -> PdfReader:
    try:
        reader = PdfReader(path)
    except PdfReadError as exc:
        raise UnreadableFileError() from exc

    if reader.is_encrypted:
        # An empty owner password is the common "printing restricted" case and
        # is legitimately decryptable; anything else is real DRM.
        try:
            if not reader.decrypt(""):
                raise DrmProtectedError()
        except (NotImplementedError, PdfReadError) as exc:
            raise DrmProtectedError() from exc
    return reader


def _page_text(page) -> str:
    try:
        return page.extract_text() or ""
    except Exception:  # noqa: BLE001 - a single unreadable page must not kill the book
        return ""


def _chapters(reader: PdfReader, page_texts: list[str], use_outline: bool) -> list[Chapter]:
    starts = _outline_starts(reader) if use_outline else []
    if starts:
        return _split_at(page_texts, starts)
    return _split_into_parts(page_texts)


def _outline_starts(reader: PdfReader) -> list[tuple[int, str]]:
    """Return sorted (page index, title) pairs from the PDF's bookmarks."""
    starts: list[tuple[int, str]] = []

    def walk(items) -> None:
        for item in items:
            if isinstance(item, list):
                walk(item)
                continue
            title = normalise_whitespace(str(getattr(item, "title", "") or ""))
            if not title:
                continue
            try:
                page_index = reader.get_destination_page_number(item)
            except Exception:  # noqa: BLE001 - broken destinations are common
                continue
            starts.append((page_index, title))

    try:
        walk(reader.outline)
    except Exception:  # noqa: BLE001
        return []

    # Keep only the first bookmark landing on each page, in page order, so that
    # nested sub-headings do not shatter a chapter into fragments.
    seen: dict[int, str] = {}
    for page_index, title in sorted(starts, key=lambda s: s[0]):
        seen.setdefault(page_index, title)
    return sorted(seen.items())


def _split_at(page_texts: list[str], starts: list[tuple[int, str]]) -> list[Chapter]:
    chapters: list[Chapter] = []
    boundaries = [page for page, _title in starts] + [len(page_texts)]

    if boundaries[0] > 0:
        front = "\n\n".join(page_texts[: boundaries[0]]).strip()
        if front:
            chapters.append(Chapter(title="Beginning", text=front))

    for position, (_page, title) in enumerate(starts):
        text = "\n\n".join(page_texts[boundaries[position]: boundaries[position + 1]]).strip()
        if text:
            chapters.append(Chapter(title=title, text=text))
    return chapters


def _split_into_parts(page_texts: list[str]) -> list[Chapter]:
    chapters: list[Chapter] = []
    for start in range(0, len(page_texts), PAGES_PER_PART):
        text = "\n\n".join(page_texts[start: start + PAGES_PER_PART]).strip()
        if text:
            chapters.append(Chapter(title=f"Part {len(chapters) + 1}", text=text))
    return chapters


def _pdf_language(reader: PdfReader) -> str | None:
    """PDFs may declare /Lang in the catalog. Most do not."""
    try:
        return normalise_code(str(reader.root_object.get("/Lang", "")) or None)
    except Exception:  # noqa: BLE001 - a malformed catalog must not stop the book
        return None


def _clean(value) -> str:
    return normalise_whitespace(str(value)) if value else ""
