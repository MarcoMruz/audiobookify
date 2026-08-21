"""On-device OCR via Apple's Vision framework.

Everything here runs locally through the system frameworks: no network, no
model download, no account. Pages are rasterised with Core Graphics and handed
to `VNRecognizeTextRequest` at its accurate recognition level.
"""

from __future__ import annotations

from typing import Callable

import Quartz
import Vision
from CoreFoundation import CFURLCreateWithFileSystemPath, kCFURLPOSIXPathStyle

from .errors import UnreadableFileError

#: Vision exposes no Slovak recogniser. Verified on this machine:
#: VNRecognizeTextRequest.supportedRecognitionLanguages() returns 30 languages
#: at the accurate level, and none of them is Slovak.
#:
#: Czech is the closest available relative -- the two languages share almost
#: their whole alphabet and most orthography -- so Slovak scans are recognised
#: with the Czech model plus English as a secondary. This is a real compromise,
#: not an equivalent: Slovak's ä, ľ, ĺ, ŕ and ô do not occur in Czech, and Czech
#: contributes ř, ě and ů which Slovak never uses. Measured accuracy for this
#: path is reported in the README; do not assume it matches the English path.
OCR_LANGUAGES: dict[str, tuple[str, ...]] = {
    "sk": ("cs-CZ", "en-US"),
    "en": ("en-US",),
}
DEFAULT_OCR_LANGUAGES = ("en-US",)


def ocr_languages_for(language: str) -> tuple[str, ...]:
    return OCR_LANGUAGES.get(language, DEFAULT_OCR_LANGUAGES)


#: The Czech recogniser has no ľ, ť or ď glyph, so it renders those letters the
#: way Czech typography historically did: as the bare letter followed by an
#: apostrophe. That substitution is completely regular, which makes it
#: completely reversible -- measured on the Slovak fixture, repairing it lifts
#: word accuracy from 88.3% to 94.2% and character accuracy from 83.7% to 94.8%.
#: What remains are accents Vision dropped outright (dávno -> davno) and the two
#: letters it confuses visually (ĺ and ŕ both come back as í); neither is
#: fixable by substitution and both would need a Slovak lexicon.
#:
#: Only applied to Slovak. A genuine apostrophe after l, t or d does not occur
#: in Slovak orthography, so there is nothing legitimate to damage.
_SLOVAK_CARON_REPAIRS = {
    "l'": "ľ", "L'": "Ľ",
    "t'": "ť", "T'": "Ť",
    "d'": "ď", "D'": "Ď",
}
#: Vision may emit a typographic right single quote instead of a plain one.
_APOSTROPHES = ("'", "\u2019", "\u02bc")


def repair_slovak(text: str) -> str:
    """Undo the Czech recogniser's apostrophe spelling of ľ, ť and ď."""
    for apostrophe in _APOSTROPHES:
        for pair, correct in _SLOVAK_CARON_REPAIRS.items():
            text = text.replace(pair[0] + apostrophe, correct)
    return text

#: Vision's accurate recogniser wants a reasonably large image. 200 DPI against
#: the PDF's 72 DPI user space is the usual sweet spot between accuracy and the
#: time/memory cost of rasterising a big page.
RENDER_SCALE = 200 / 72

ProgressFn = Callable[[int, int], None]


def ocr_pdf(path: str, language: str = "en",
            languages: tuple[str, ...] | None = None,
            on_page: ProgressFn | None = None) -> list[str]:
    """Return the recognised text of every page, in order.

    `language` is the book's language; `languages` overrides the Vision
    recogniser list directly and is mainly there for measurement.
    """
    languages = languages or ocr_languages_for(language)
    document = _open(path)
    page_count = Quartz.CGPDFDocumentGetNumberOfPages(document)

    repair = repair_slovak if language == "sk" else (lambda text: text)

    pages = []
    for index in range(1, page_count + 1):
        pages.append(repair(_ocr_page(document, index, languages)))
        if on_page:
            on_page(index, page_count)
    return pages


def _open(path: str):
    url = CFURLCreateWithFileSystemPath(None, path, kCFURLPOSIXPathStyle, False)
    document = Quartz.CGPDFDocumentCreateWithURL(url)
    if document is None:
        raise UnreadableFileError()
    return document


def _ocr_page(document, index: int, languages: tuple[str, ...]) -> str:
    image = _render_page(document, index)
    if image is None:
        return ""

    request = Vision.VNRecognizeTextRequest.alloc().init()
    request.setRecognitionLevel_(Vision.VNRequestTextRecognitionLevelAccurate)
    request.setUsesLanguageCorrection_(True)
    request.setRecognitionLanguages_(list(languages))

    handler = Vision.VNImageRequestHandler.alloc().initWithCGImage_options_(image, {})
    ok, _error = handler.performRequests_error_([request], None)
    if not ok:
        return ""

    return _read_in_order(request.results() or [])


def _render_page(document, index: int):
    page = Quartz.CGPDFDocumentGetPage(document, index)
    if page is None:
        return None

    box = Quartz.CGPDFPageGetBoxRect(page, Quartz.kCGPDFCropBox)
    width = int(box.size.width * RENDER_SCALE)
    height = int(box.size.height * RENDER_SCALE)
    if width <= 0 or height <= 0:
        return None

    colour_space = Quartz.CGColorSpaceCreateDeviceRGB()
    context = Quartz.CGBitmapContextCreate(
        None, width, height, 8, 0, colour_space,
        Quartz.kCGImageAlphaNoneSkipLast,
    )
    if context is None:
        return None

    # Scanned pages are often transparent outside the image; paint white first
    # so the recogniser sees dark-on-light rather than dark-on-nothing.
    Quartz.CGContextSetRGBFillColor(context, 1.0, 1.0, 1.0, 1.0)
    Quartz.CGContextFillRect(context, Quartz.CGRectMake(0, 0, width, height))
    Quartz.CGContextScaleCTM(context, RENDER_SCALE, RENDER_SCALE)
    Quartz.CGContextTranslateCTM(context, -box.origin.x, -box.origin.y)
    Quartz.CGContextDrawPDFPage(context, page)

    return Quartz.CGBitmapContextCreateImage(context)


def _read_in_order(observations) -> str:
    """Sort recognised lines top-to-bottom, then left-to-right.

    Vision's bounding boxes are normalised with the origin at the bottom-left,
    so a larger y means higher on the page. Lines within ~1.5% of each other
    vertically are treated as the same visual line.
    """
    lines = []
    for observation in observations:
        candidates = observation.topCandidates_(1)
        if not candidates:
            continue
        text = candidates[0].string()
        if not text:
            continue
        box = observation.boundingBox()
        lines.append((box.origin.y, box.origin.x, text))

    lines.sort(key=lambda line: (-round(line[0] / 0.015), line[1]))
    return "\n".join(text for _y, _x, text in lines)
