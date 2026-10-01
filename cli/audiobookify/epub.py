"""EPUB reading, built on stdlib zipfile + lxml only.

Deliberately avoids `ebooklib`: it is AGPL-3.0, which would be a licensing
problem for a directly-distributed closed app. An EPUB is a zip containing an
OPF package document; reading the spine directly is a small amount of code and
keeps the dependency footprint permissive (lxml is BSD).
"""

from __future__ import annotations

import posixpath
import zipfile
import zlib

from lxml import etree, html as lxml_html

from .book import Book, Chapter, localise_titles, normalise_whitespace
from .errors import DrmProtectedError, NoTextFoundError, UnreadableFileError
from .genre import genre_from_subjects
from .htmltext import document_text
from .language import resolve_language
from .narrative import (book_matter, drop_repeated_title, is_contents_chapter,
                        strip_non_narrative)

_CONTAINER = "META-INF/container.xml"
_ENCRYPTION = "META-INF/encryption.xml"

_NS = {
    "c": "urn:oasis:names:tc:opendocument:xmlns:container",
    "opf": "http://www.idpf.org/2007/opf",
    "dc": "http://purl.org/dc/elements/1.1/",
    "ncx": "http://www.daisy.org/z3986/2005/ncx/",
    "xhtml": "http://www.w3.org/1999/xhtml",
}

#: Spine entries shorter than this are almost always front matter dividers,
#: half-title pages or blank separators rather than readable chapters.
MIN_CHAPTER_CHARACTERS = 500

def extract_epub(path: str) -> Book:
    try:
        with zipfile.ZipFile(path) as zf:
            names = set(zf.namelist())
            if _ENCRYPTION in names:
                raise DrmProtectedError()
            if _CONTAINER not in names:
                raise UnreadableFileError()
            return _read(zf)
    # A damaged entry fails its checksum (BadZipFile) or will not inflate
    # (zlib.error): the file is broken, which the reader is told plainly.
    except (zipfile.BadZipFile, zlib.error) as exc:
        raise UnreadableFileError() from exc
    except (etree.XMLSyntaxError, KeyError) as exc:
        raise UnreadableFileError() from exc


def _read(zf: zipfile.ZipFile) -> Book:
    opf_path = _opf_path(zf)
    opf = etree.fromstring(zf.read(opf_path))
    base = posixpath.dirname(opf_path)

    manifest = {
        item.get("id"): (
            _join(base, item.get("href")),
            item.get("media-type", ""),
            item.get("properties", ""),
        )
        for item in opf.iterfind(".//opf:manifest/opf:item", _NS)
        if item.get("id") and item.get("href")
    }

    titles = _nav_titles(zf, opf, manifest, base)
    chapters: list[Chapter] = []

    for idref in _spine_ids(opf):
        entry = manifest.get(idref)
        if entry is None:
            continue
        href, media_type, _ = entry
        if "html" not in media_type and not href.endswith((".xhtml", ".html", ".htm")):
            continue
        try:
            raw = zf.read(href)
        except KeyError:
            continue

        try:
            text, heading = document_text(raw)
        except etree.ParserError:
            continue  # An empty file in the spine has nothing to read.
        title = titles.get(href) or heading or f"Chapter {len(chapters) + 1}"
        if is_contents_chapter(title, text):
            continue

        # The length test runs *after* the filter, not before: a copyright page
        # is long enough to look like a chapter until its small print is gone.
        text = drop_repeated_title(title, strip_non_narrative(text))
        if len(text) < MIN_CHAPTER_CHARACTERS:
            continue
        chapters.append(Chapter(title=title, text=text))

    chapters = [chapter for chapter, matter
                in zip(chapters, book_matter([chapter.text for chapter in chapters]))
                if not matter]
    if not chapters:
        raise NoTextFoundError()

    cover, cover_mime = _cover(zf, opf, manifest)
    # Publishers get dc:language wrong often enough that the text is consulted
    # whenever the declared value is missing or is a language we cannot voice.
    sample = "\n".join(chapter.text[:2000] for chapter in chapters[:3])
    language = resolve_language(_meta(opf, "language"), sample)
    return Book(
        title=_meta(opf, "title") or "Audiobook",
        author=_meta(opf, "creator") or "Unknown",
        chapters=localise_titles(chapters, language),
        language=language,
        cover=cover,
        cover_mime=cover_mime,
        genre=genre_from_subjects([node.text or "" for node in opf.iterfind(".//dc:subject", _NS)]),
    )


def _opf_path(zf: zipfile.ZipFile) -> str:
    container = etree.fromstring(zf.read(_CONTAINER))
    rootfile = container.find(".//c:rootfiles/c:rootfile", _NS)
    if rootfile is None or not rootfile.get("full-path"):
        raise UnreadableFileError()
    return rootfile.get("full-path")


def _spine_ids(opf: etree._Element) -> list[str]:
    return [
        ref.get("idref")
        for ref in opf.iterfind(".//opf:spine/opf:itemref", _NS)
        if ref.get("idref") and ref.get("linear", "yes") != "no"
    ]


def _meta(opf: etree._Element, name: str) -> str:
    node = opf.find(f".//dc:{name}", _NS)
    return normalise_whitespace(node.text) if node is not None and node.text else ""


def _nav_titles(
    zf: zipfile.ZipFile,
    opf: etree._Element,
    manifest: dict[str, tuple[str, str, str]],
    base: str,
) -> dict[str, str]:
    """Map document href -> human chapter title, from EPUB 3 nav or EPUB 2 NCX."""
    titles: dict[str, str] = {}

    for href, media_type, properties in manifest.values():
        if "nav" not in properties.split():
            continue
        try:
            nav = lxml_html.fromstring(zf.read(href))
        except (KeyError, etree.ParserError):
            continue
        nav_base = posixpath.dirname(href)
        for anchor in nav.xpath("//a[@href]"):
            target = _join(nav_base, anchor.get("href").split("#")[0])
            label = normalise_whitespace(anchor.text_content())
            if target and label:
                titles.setdefault(target, label)

    if titles:
        return titles

    ncx_id = opf.find(".//opf:spine", _NS)
    ncx_href = manifest.get(ncx_id.get("toc"))[0] if ncx_id is not None and ncx_id.get("toc") in manifest else None
    if ncx_href:
        try:
            ncx = etree.fromstring(zf.read(ncx_href))
        except (KeyError, etree.XMLSyntaxError):
            return titles
        ncx_base = posixpath.dirname(ncx_href)
        for point in ncx.iterfind(".//ncx:navPoint", _NS):
            label_node = point.find(".//ncx:navLabel/ncx:text", _NS)
            content = point.find("ncx:content", _NS)
            if label_node is None or content is None or not content.get("src"):
                continue
            target = _join(ncx_base, content.get("src").split("#")[0])
            label = normalise_whitespace(label_node.text or "")
            if label:
                titles.setdefault(target, label)

    return titles


def _cover(
    zf: zipfile.ZipFile,
    opf: etree._Element,
    manifest: dict[str, tuple[str, str, str]],
) -> tuple[bytes | None, str | None]:
    href = mime = None

    for item_href, media_type, properties in manifest.values():
        if "cover-image" in properties.split():
            href, mime = item_href, media_type
            break

    if href is None:
        meta = opf.find(".//opf:metadata/opf:meta[@name='cover']", _NS)
        if meta is not None and meta.get("content") in manifest:
            href, mime, _ = manifest[meta.get("content")]

    if href is None:
        return None, None
    try:
        return zf.read(href), mime or "image/jpeg"
    except KeyError:
        return None, None


def _join(base: str, href: str) -> str:
    return posixpath.normpath(posixpath.join(base, href)) if base else href
