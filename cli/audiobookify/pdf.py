"""PDF reading: direct text layer first, on-device OCR when the book is scanned."""

from __future__ import annotations

import re
import unicodedata
from dataclasses import dataclass, field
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

#: Bookmarks nest sections under chapters and chapters under parts. Children
#: that start this many pages apart on average are chapters; closer ones are
#: sections of the bookmark above them.
CHAPTER_PAGES = 8

#: A bookmark this close to the top of its page (as a share of its height)
#: starts with the page: above it are only the margin and the heading.
TOP_OF_PAGE = 0.2

ProgressFn = Callable[[int, int], None]


@dataclass
class Bookmark:
    page: int
    title: str
    children: list[Bookmark] = field(default_factory=list)
    #: How far down its page it points, 0 at the top and 1 at the bottom.
    at: float = 0.0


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
    starts = chapter_starts(_bookmarks(reader), len(page_texts)) if use_outline else []
    if starts:
        return _split_at(page_texts, starts)
    return _split_into_parts(page_texts)


def _bookmarks(reader: PdfReader) -> list[Bookmark]:
    """The PDF's bookmark tree. A bookmark that cannot be read hands its
    children up to its own level."""
    def build(items) -> list[Bookmark]:
        marks: list[Bookmark] = []
        parent: Bookmark | None = None
        for item in items:
            if isinstance(item, list):
                children = build(item)
                if parent is None:
                    marks.extend(children)
                else:
                    parent.children.extend(children)
                continue
            parent = None
            title = normalise_whitespace(str(getattr(item, "title", "") or ""))
            if not title:
                continue
            try:
                page_index = reader.get_destination_page_number(item)
            except Exception:  # noqa: BLE001 - broken destinations are common
                continue
            parent = Bookmark(page=page_index, title=title, at=_how_far_down(reader, item, page_index))
            marks.append(parent)
        return marks

    try:
        return build(reader.outline)
    except Exception:  # noqa: BLE001
        return []


def _how_far_down(reader: PdfReader, item, page_index: int) -> float:
    try:
        height = float(reader.pages[page_index].mediabox.height)
        top = getattr(item, "top", None)
        return min(max(1 - float(top) / height, 0.0), 1.0) if top is not None and height > 0 else 0.0
    except Exception:  # noqa: BLE001 - a malformed destination points at the page
        return 0.0


Start = tuple[int, str, float]


def chapter_starts(bookmarks: list[Bookmark], page_count: int) -> list[Start]:
    """(page, title) of each chapter, in page order: a bookmark gives way to its
    children when they are chapters, and its own opening page (a part's title
    page) joins the first of them."""
    ordered = sorted(bookmarks, key=lambda mark: mark.page)
    ends = [mark.page for mark in ordered[1:]] + [page_count]
    starts: list[Start] = []
    for mark, end in zip(ordered, ends):
        if _holds_chapters(mark):
            inner = chapter_starts(mark.children, end)
            starts += [(mark.page, inner[0][1], mark.at)] + inner[1:]
        else:
            starts.append((mark.page, mark.title, mark.at))
    return starts


def _holds_chapters(mark: Bookmark) -> bool:
    pages = sorted(child.page for child in mark.children)
    gaps = [later - earlier for earlier, later in zip(pages, pages[1:])]
    return bool(gaps) and sum(gaps) / len(gaps) >= CHAPTER_PAGES


def _heading_at(page: str, title: str, after: int, at: float) -> int | None:
    """Where the title is printed on its page, across line breaks and case: of
    its appearances, the one nearest the bookmark's height."""
    words = title.split()
    if not words:
        return None
    pattern = re.compile(r"\s+".join(map(re.escape, words)), re.IGNORECASE)
    found = [match.start() for match in pattern.finditer(page, after)]
    return min(found, key=lambda offset: abs(offset - at * len(page))) if found else None


def _split_at(page_texts: list[str], starts: list[tuple]) -> list[Chapter]:
    """Chapters cut where each heading is printed: at the top of its page when
    the bookmark points there or the heading is not found on it."""
    cuts: list[tuple[int, int, str]] = []
    for page, title, *rest in starts:
        at = rest[0] if rest else 0.0
        same_page = bool(cuts) and cuts[-1][0] == page
        if not same_page and at <= TOP_OF_PAGE:
            cuts.append((page, 0, title))
            continue
        offset = _heading_at(page_texts[page], title, cuts[-1][1] if same_page else 0, at) \
            if page < len(page_texts) else None
        if offset is None and same_page:
            continue
        cuts.append((page, offset or 0, title))

    chapters: list[Chapter] = []
    if cuts and (cuts[0][0], cuts[0][1]) > (0, 0):
        front = _text_between(page_texts, (0, 0), cuts[0][:2])
        if front:
            chapters.append(Chapter(title="Beginning", text=front))
    ends = [cut[:2] for cut in cuts[1:]] + [(len(page_texts), 0)]
    for (page, offset, title), end in zip(cuts, ends):
        text = _text_between(page_texts, (page, offset), end)
        if text:
            chapters.append(Chapter(title=title, text=text))
    return chapters


def _text_between(page_texts: list[str], start: tuple[int, int], end: tuple[int, int]) -> str:
    (first, offset), (last, until) = start, end
    if first == last:
        return page_texts[first][offset:until].strip() if first < len(page_texts) else ""
    pieces = [page_texts[first][offset:], *page_texts[first + 1:last]]
    if last < len(page_texts):
        pieces.append(page_texts[last][:until])
    return "\n\n".join(pieces).strip()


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
