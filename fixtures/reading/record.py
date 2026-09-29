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
    "markdown": ["split_front_matter", "chapter_level"],
    "pdf": ["analyse_pages"],
    "htmltext": ["document_text"],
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


def _wrap(module_name, name, function):
    def recorded(*args, **kwargs):
        try:
            out = function(*args, **kwargs)
            entry = {"args": encode(args), "kwargs": encode(kwargs), "out": encode(out)}
        except Exception as error:
            entry = {"args": encode(args), "kwargs": encode(kwargs),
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
        return encode(function(*args, **case["kwargs"])) == case.get("out")
    except Exception as error:
        return case.get("raises") == type(error).__name__


def _decode_args(name, args):
    from audiobookify.book import Chapter
    if name == "document_text":
        import base64
        first = args[0]
        return [base64.b64decode(first["base64"]) if isinstance(first, dict) else first, *args[1:]]
    if name in ("clean_chapters", "localise_titles", "select_chapters"):
        first = [Chapter(**c) for c in args[0]]
        return [first, *args[1:]]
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
