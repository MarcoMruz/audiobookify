"""Record every call the Python test suite makes to the reading functions."""

import dataclasses
import importlib
import json
from collections import defaultdict

RECORDED = {
    "book": ["normalise_whitespace", "localise_titles", "select_chapters"],
    "language": ["normalise_code", "detect_language", "resolve_language"],
    "speech": ["speak"],
    "chunking": ["split_sentences", "chunk_text"],
    "narrative": ["strip_non_narrative", "drop_repeated_title", "drop_running_lines",
                  "is_contents_chapter", "is_contents_page", "book_matter", "clean_chapters"],
    "markdown": ["split_front_matter", "chapter_level", "extract_markdown"],
    "pdf": ["analyse_pages", "chapter_starts", "_split_at"],
    "htmltext": ["document_text"],
    "genre": ["genre_from_subjects"],
}
CALLS: dict[str, list] = defaultdict(list)
_SEEN: set[str] = set()


def encode(value):
    if dataclasses.is_dataclass(value):
        return {k: encode(v) for k, v in dataclasses.asdict(value).items()}
    if isinstance(value, (list, tuple)):
        return [encode(v) for v in value]
    if isinstance(value, set):
        return sorted(encode(v) for v in value)
    if isinstance(value, dict):
        return {str(k): encode(v) for k, v in value.items()}
    if isinstance(value, (bytes, bytearray)):
        import base64
        return {"base64": base64.b64encode(bytes(value)).decode("ascii")}
    if hasattr(value, "tag") and hasattr(value, "iter"):  # an lxml element
        from lxml import html
        return {"html": html.tostring(value, encoding="unicode")}
    return value


def _file_args(name, args):
    """A reader is called with a temporary file's path; keep what was in it."""
    if name == "extract_markdown" and args:
        from pathlib import Path
        path = Path(str(args[0]))
        if path.is_file():
            import base64
            return [{"file_base64": base64.b64encode(path.read_bytes()).decode("ascii"),
                     "name": path.name}]
    return None


def _wrap(module_name, name, function):
    def recorded(*args, **kwargs):
        stored = _file_args(name, args)
        try:
            out = function(*args, **kwargs)
            entry = {"args": stored or encode(args), "kwargs": encode(kwargs), "out": encode(out)}
        except Exception as error:
            entry = {"args": stored or encode(args), "kwargs": encode(kwargs),
                     "raises": type(error).__name__}
            _keep(name, entry)
            raise
        _keep(name, entry)
        return out
    recorded.__wrapped__ = function
    return recorded


def _keep(name, entry):
    key = name + json.dumps(entry, sort_keys=True, ensure_ascii=False, default=str)
    if key not in _SEEN:
        _SEEN.add(key)
        CALLS[name].append(entry)


def install():
    """Patch before any test module imports the functions by name."""
    for module_name, names in RECORDED.items():
        module = importlib.import_module(f"audiobookify.{module_name}")
        for name in names:
            original = getattr(module, name)
            setattr(module, name, _wrap(module_name, name, original))


def replay(name, case):
    """Run one recorded call against the unwrapped function; True if it still holds."""
    module_name = next(m for m, names in RECORDED.items() if name in names)
    function = getattr(importlib.import_module(f"audiobookify.{module_name}"), name)
    function = getattr(function, "__wrapped__", function)
    args = _decode_args(name, case["args"])
    try:
        out = encode(function(*args, **case["kwargs"]))
        return out == case.get("out")
    except Exception as error:
        return case.get("raises") == type(error).__name__


def _decode_args(name, args):
    from audiobookify.book import Chapter
    if name == "extract_markdown":
        import base64
        import tempfile
        from pathlib import Path
        target = Path(tempfile.mkdtemp()) / args[0]["name"]
        target.write_bytes(base64.b64decode(args[0]["file_base64"]))
        return [str(target)]
    if name == "document_text":
        import base64
        first = args[0]
        return [base64.b64decode(first["base64"]) if isinstance(first, dict) else first, *args[1:]]
    if name in ("clean_chapters", "localise_titles", "select_chapters"):
        first = [Chapter(**c) for c in args[0]]
        return [first, *args[1:]]
    if name == "chapter_starts":
        from audiobookify.pdf import Bookmark

        def mark(entry):
            return Bookmark(**{**entry, "children": [mark(child) for child in entry["children"]]})
        return [[mark(entry) for entry in args[0]], *args[1:]]
    if name == "chapter_level":
        from audiobookify.htmltext import parse_fragment
        return [parse_fragment(args[0]["html"])]
    return args


def pytest_configure(config):  # used as a pytest plugin: -p record
    install()


def pytest_sessionfinish(session, exitstatus):
    path = session.config.getoption("--record-to", default=None)
    if path:
        with open(path, "w", encoding="utf-8") as out:
            json.dump(CALLS, out, ensure_ascii=False, indent=1, sort_keys=True)


def pytest_addoption(parser):
    parser.addoption("--record-to", default=None)
