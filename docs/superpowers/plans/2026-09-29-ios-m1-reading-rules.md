# iOS Milestone 1: Reading rules in Swift, implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Port the converter's reading pipeline to `AudiobookifyKit`, so that for the same book the iPhone produces the same chapters, the same chunks and the same spoken text as the Mac's Python converter. The pipeline covers:

- EPUB, text-PDF and Markdown readers
- language detection
- furniture and book-matter rules
- speech fixes
- chunking

**Architecture:**
- **Python is the specification.** Each Swift file ports one Python module function for function, keeping the same names in camelCase, the same constants and the same regular expressions.
- **Parity is measured, not judged.** An exporter runs the existing Python test suite with every public reading function wrapped, and records each real call's inputs and output as JSON. Every input the Python tests already exercise then becomes a Swift parity case.
- **Whole sample books** are exported as well: chapters, chunks and spoken text. A difference is a failing test.

**Tech Stack:**
- Swift 6 toolchain (language mode 5)
- libxml2 from the SDK (`import libxml2`, the same engine as Python's `lxml`)
- ZIPFoundation 0.9.20 (MIT), for EPUB zip containers
- swift-cmark `gfm` at `swift-6.4.0-RELEASE`, for Markdown (CommonMark + tables, as markdown-it is configured)
- PDFKit
- pytest

**Spec:** `docs/superpowers/specs/2026-09-28-ios-port-design.md`, Milestone 1. Milestone 0 results: `docs/superpowers/specs/2026-09-28-ios-m0-results.md`.

## Global Constraints

- **Deployment targets:** iOS 26.0 and macOS 14.0. `swift test` runs on macOS.
- **Parity is exact** for every pure function and for whole EPUB and Markdown books. Two exceptions:
  - PDF text *extraction* (PDFKit vs pypdf) is compared by words, not by characters.
  - Everything *after* extraction runs on the page texts pypdf produced, and is exact.
- **The Python code must not change behaviour in this milestone.** If the port reveals a Python bug, record it in the ledger and fix it in its own later change, with the fixtures regenerated.
- **Dependencies:** only ZIPFoundation and swift-cmark are added. Both have permissive licences, and the project stays GPL-3.0.
- **Regex dialect:** Python `re` becomes `NSRegularExpression` (ICU). Where the two differ, the Swift side must reproduce Python's result. The parity cases decide.
- **User-facing text:** none is added here (no UI). Errors reuse the wording in `cli/audiobookify/errors.py`.
- **Commits:** on the branch `feat/ios-m1-reading-rules`, created with `--no-track` from `feat/ios-m0-voice-feasibility`. Nothing is pushed.

## Review Focus

1. **Unicode case and character classes.**
   - Python `str.lower()`/`casefold()` and `\w` against Swift and ICU on Slovak letters (`ľ ĺ ŕ ô ä`, NFD vs NFC input).
   - An NFD-encoded EPUB must give the same text as an NFC one. → Task 2 `testDecomposedTextNormalisesLikePython`.
2. **Malformed EPUB XHTML.** Unclosed tags, HTML entities such as `&nbsp;`, and a missing encoding declaration must be read as leniently as `lxml.html` reads them, not rejected. → Task 8 `testSloppyHTMLReadsAsLxmlDoes`.
3. **The PDF text layer differs from pypdf.** The words must match even if the line breaks do not, and the book rules must still find the same chapters. → Task 11 `testPDFKitFindsTheSameWordsAsPypdf`.
4. **Very long input.** A 560,000-character book must chunk in reasonable time on the phone, not quadratically. → Task 5 `testAWholeLongBookChunksQuickly`.
5. **Empty and degenerate books.** A Markdown file of only a code block, and an EPUB whose every section is furniture, must raise the same plain `NoTextFound` error as Python, not crash. → Task 12 `testABookWithNothingToReadIsAPlainError`.

## Parity harness (used by every task)

`fixtures/reading/units.json` maps a function name to a list of recorded calls:

```json
{"strip_non_narrative": [{"args": ["…"], "kwargs": {}, "out": "…"}], "…": []}
```

The test helper `Parity.cases("strip_non_narrative")` returns them. Each task's parity test loops over the cases for its functions and asserts `swift(args) == out`, printing the case index and a diff on failure.

`fixtures/reading/books/<name>.json` holds one sample book end to end:

```json
{"source": "samples/alice.epub", "title": "…", "author": "…", "language": "en",
 "chapters": [{"title": "…", "text": "…",
   "chunks": [{"text": "…", "ends_sentence": true, "ends_paragraph": false, "spoken": "…"}]}]}
```

The PDF one also carries `"pages": ["…"]`, pypdf's raw page texts.

---

### Task 1: The parity fixtures, recorded from the Python suite

**Files:**
- Create: `fixtures/reading/record.py`, a pytest plugin that wraps functions and records their calls
- Create: `fixtures/reading/export.py`, which runs the suite with the plugin and writes the whole-book fixtures
- Create (generated): `fixtures/reading/units.json`, `fixtures/reading/books/*.json`
- Create: `fixtures/reading/books/ukazka.md` (copied from `samples/sk-latest/ukazka.md`, so the Markdown sample is committed)
- Test: `cli/tests/test_reading_fixtures.py`

**Interfaces:**
- Produces: the JSON shapes above.
- Recorded functions:

| Module | Functions |
|---|---|
| `book` | `normalise_whitespace`, `localise_titles`, `select_chapters` |
| `language` | `normalise_code`, `detect_language`, `resolve_language` |
| `speech` | `speak` |
| `chunking` | `split_sentences`, `chunk_text` |
| `narrative` | `strip_non_narrative`, `drop_repeated_title`, `drop_running_lines`, `is_contents_chapter`, `is_contents_page`, `book_matter`, `clean_chapters` |
| `markdown` | `split_front_matter`, `chapter_level` (doc argument recorded as its HTML) |
| `pdf` | `analyse_pages` |

- Values are serialised through one `encode()` helper:
  - `Chapter` becomes `{"title", "text"}`.
  - `Chunk` becomes `{"text", "ends_sentence", "ends_paragraph"}`.
  - `PageAnalysis` becomes a dict.
  - An lxml element becomes its HTML string.
  - A call that raised is recorded as `{"raises": "<ExceptionName>"}`.

- [ ] **Step 1: Create the branch**

```bash
cd /Users/marcomruz/development/tts-app
git checkout -b feat/ios-m1-reading-rules --no-track
cp samples/sk-latest/ukazka.md fixtures/reading/books/ukazka.md 2>/dev/null || (mkdir -p fixtures/reading/books && cp samples/sk-latest/ukazka.md fixtures/reading/books/ukazka.md)
```

- [ ] **Step 2: Write the failing test**

`cli/tests/test_reading_fixtures.py`:

```python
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
```

Add to `cli/tests/conftest.py`, creating it if missing:

```python
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "fixtures" / "reading"))
```

- [ ] **Step 3: Run it to verify it fails**

Run: `cd cli && .venv/bin/python -m pytest tests/test_reading_fixtures.py -q`
Expected: FAIL with `FileNotFoundError: … units.json`.

- [ ] **Step 4: Write the recorder**

`fixtures/reading/record.py`, which is also importable as `fixtures_replay` through a one-line `fixtures_replay.py` that does `from record import replay`:

```python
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
```

`fixtures/reading/fixtures_replay.py`:

```python
from record import replay  # noqa: F401
```

- [ ] **Step 5: Write the exporter**

`fixtures/reading/export.py`:

```python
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
           "language": book.language, "chapters": []}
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
```

- [ ] **Step 6: Generate the fixtures and run the test**

Run:

```bash
cd cli && .venv/bin/python ../fixtures/reading/export.py && .venv/bin/python -m pytest tests/test_reading_fixtures.py -q && .venv/bin/python -m pytest tests -q
```

Expected: `3 passed`, then the whole suite green (433 + 3).

Then check the size and what was recorded:

```bash
du -h ../fixtures/reading/units.json ../fixtures/reading/books/*.json; python3 -c "import json;d=json.load(open('../fixtures/reading/units.json'));print({k:len(v) for k,v in d.items()})"
```

If `units.json` is over 5 MB, cap each function at its first 400 distinct cases in `_keep` and record the ruling.

- [ ] **Step 7: Commit**

```bash
git add fixtures/reading cli/tests/test_reading_fixtures.py cli/tests/conftest.py
git commit -m "test: record the Python reading pipeline as parity fixtures for the Swift port"
```

---

### Task 2: Book, chapters and whitespace

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Reading/Book.swift`
- Test: `kit/Tests/AudiobookifyKitTests/Parity.swift` (shared helper)
- Test: `kit/Tests/AudiobookifyKitTests/BookTests.swift`

**Interfaces:**
- Consumes: `fixtures/reading/units.json`.
- Produces:
  - `public struct Chapter: Equatable, Codable { public var title: String; public var text: String }`
  - `public struct Book: Equatable { title, author, chapters: [Chapter], language: String, cover: Data?, coverMime: String?, wasScanned: Bool; totalCharacters: Int }`
  - `public enum BookText { static func normaliseWhitespace(_: String) -> String; static func localiseTitles(_: [Chapter], language: String) -> [Chapter]; static func selectChapters(_: [Chapter], chosen: [Int]?) throws -> [Chapter] }`
  - `public enum ReadingError: Error, Equatable { case noTextFound, noChaptersChosen, unreadableFile, drmProtected }`
  - Test helper: `Parity.cases(_ name: String) -> [Parity.Case]` with `args: [JSONValue]`, `kwargs: [String: JSONValue]`, `out: JSONValue?`, `raises: String?`; plus `Parity.book(_ name: String) -> BookFixture`.

- [ ] **Step 1: Write the helper and the failing tests**

`kit/Tests/AudiobookifyKitTests/Parity.swift`:

```swift
import Foundation
import XCTest
@testable import AudiobookifyKit

/// Recorded calls to the Python reading pipeline (fixtures/reading).
enum JSONValue: Decodable, Equatable {
    case string(String), number(Double), bool(Bool), array([JSONValue]), object([String: JSONValue]), null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    var string: String? { if case .string(let s) = self { s } else { nil } }
    var bool: Bool? { if case .bool(let b) = self { b } else { nil } }
    var int: Int? { if case .number(let n) = self { Int(n) } else { nil } }
    var array: [JSONValue]? { if case .array(let a) = self { a } else { nil } }
    var object: [String: JSONValue]? { if case .object(let o) = self { o } else { nil } }
    var strings: [String]? { array?.compactMap(\.string) }
}

enum Parity {
    struct Case: Decodable {
        let args: [JSONValue]
        let kwargs: [String: JSONValue]
        let out: JSONValue?
        let raises: String?
    }

    struct BookFixture: Decodable {
        struct Chunk: Decodable { let text: String; let ends_sentence, ends_paragraph: Bool; let spoken: String }
        struct Chapter: Decodable { let title, text: String; let chunks: [Chunk] }
        let source, title, author, language: String
        let chapters: [Chapter]
        let pages: [String]?
    }

    static let root = VoiceReference.root.appendingPathComponent("fixtures/reading")
    private static let units: [String: [Case]] = {
        let data = try! Data(contentsOf: root.appendingPathComponent("units.json"))
        return try! JSONDecoder().decode([String: [Case]].self, from: data)
    }()

    static func cases(_ name: String, file: StaticString = #filePath, line: UInt = #line) -> [Case] {
        let found = units[name] ?? []
        XCTAssertFalse(found.isEmpty, "no recorded cases for \(name)", file: file, line: line)
        return found
    }

    static func book(_ name: String) -> BookFixture {
        let data = try! Data(contentsOf: root.appendingPathComponent("books/\(name).json"))
        return try! JSONDecoder().decode(BookFixture.self, from: data)
    }

    /// `Chapter` here is the kit's: the fixture's own lives inside `BookFixture`.
    static func chapters(_ value: JSONValue?) -> [Chapter] {
        (value?.array ?? []).compactMap { $0.object }.map {
            Chapter(title: $0["title"]?.string ?? "", text: $0["text"]?.string ?? "")
        }
    }
}
```

`kit/Tests/AudiobookifyKitTests/BookTests.swift`:

```swift
import XCTest
@testable import AudiobookifyKit

final class BookTests: XCTestCase {
    func testWhitespaceMatchesPython() {
        for (i, c) in Parity.cases("normalise_whitespace").enumerated() {
            XCTAssertEqual(BookText.normaliseWhitespace(c.args[0].string!), c.out?.string, "case \(i)")
        }
    }

    func testDecomposedTextNormalisesLikePython() {
        // Python leaves NFD alone; so must Swift. String equality in Swift
        // ignores normalisation, so compare the scalars.
        let nfd = "Bo\u{0302}l\u{030C} v srdci"
        XCTAssertEqual(Array(BookText.normaliseWhitespace(nfd).unicodeScalars), Array(nfd.unicodeScalars))
    }

    func testInventedTitlesMatchPython() {
        for (i, c) in Parity.cases("localise_titles").enumerated() {
            let got = BookText.localiseTitles(Parity.chapters(c.args[0]), language: c.args[1].string!)
            XCTAssertEqual(got, Parity.chapters(c.out), "case \(i)")
        }
    }

    func testChapterSelectionMatchesPython() {
        for (i, c) in Parity.cases("select_chapters").enumerated() {
            let chosen = c.args[1].array?.compactMap(\.int)
            let got = try? BookText.selectChapters(Parity.chapters(c.args[0]), chosen: chosen)
            if c.raises != nil { XCTAssertNil(got, "case \(i) should raise") }
            else { XCTAssertEqual(got, Parity.chapters(c.out), "case \(i)") }
        }
    }
}
```

- [ ] **Step 2: Run to verify it fails**

Run: `cd kit && swift build --build-tests 2>&1 | grep error: | head`
Expected: `cannot find 'BookText' in scope`.

- [ ] **Step 3: Implement**

Port `cli/audiobookify/book.py` to `Book.swift`: `Chapter`, `Book`, `select_chapters`, `normalise_whitespace`, `localise_titles`, plus `_INVENTED_TITLE` and `_INVENTED_WORDS`.

- **Regexes:** `_WS = [ \t\r\f\v]+` replaced by a single space. `_BLANKS = \n{3,}` replaced by `\n\n`.
- **Line trimming:** Python's `line.strip()` strips Unicode whitespace. Use `trimmingCharacters(in: .whitespaces)`, not `.whitespacesAndNewlines`, per line after splitting on `"\n"`. Then trim the whole string with Python's `str.strip()` semantics, which is `.whitespacesAndNewlines`.
- **Errors:** `ReadingError` goes in the same file. The Python `NoChaptersChosenError` maps to `.noChaptersChosen`.

- [ ] **Step 4: Run the tests**

Run: `cd kit && swift test --filter BookTests 2>&1 | grep -E "error: -\[|Executed" | tail -3`
Expected: all pass. A failing case prints its index. Look it up with `python3 -c "import json;print(json.load(open('fixtures/reading/units.json'))['normalise_whitespace'][N])"`.

- [ ] **Step 5: Commit**

```bash
git add kit/Sources/AudiobookifyKit/Reading/Book.swift kit/Tests/AudiobookifyKitTests/Parity.swift kit/Tests/AudiobookifyKitTests/BookTests.swift
git commit -m "feat(kit): book shape and whitespace, matching Python"
```

---

### Task 3: Language detection

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Reading/Language.swift`
- Test: `kit/Tests/AudiobookifyKitTests/LanguageTests.swift`

**Interfaces:**
- Produces: `public enum Language { static let slovak = "sk", english = "en", fallback = "en"; static func normaliseCode(_: String?) -> String?; static func detect(_ text: String) -> String; static func resolve(declared: String?, sample: String) -> String }`

- [ ] **Step 1: Write the failing test**

```swift
import XCTest
@testable import AudiobookifyKit

final class LanguageTests: XCTestCase {
    func testCodesMatchPython() {
        for (i, c) in Parity.cases("normalise_code").enumerated() {
            XCTAssertEqual(Language.normaliseCode(c.args.first?.string), c.out?.string, "case \(i)")
        }
    }

    func testDetectionMatchesPython() {
        for (i, c) in Parity.cases("detect_language").enumerated() {
            XCTAssertEqual(Language.detect(c.args[0].string!), c.out?.string, "case \(i)")
        }
    }

    func testResolutionMatchesPython() {
        for (i, c) in Parity.cases("resolve_language").enumerated() {
            let declared = c.args[0].string
            let sample = c.args.count > 1 ? c.args[1].string ?? "" : c.kwargs["sample"]?.string ?? ""
            XCTAssertEqual(Language.resolve(declared: declared, sample: sample), c.out?.string, "case \(i)")
        }
    }

    func testEveryWholeBookIsDetectedAsPythonDid() {
        for name in ["slovak-epub", "alice-epub", "slovak-notes-md", "ukazka-md", "slovak-classic-pdf"] {
            let book = Parity.book(name)
            let sample = book.chapters.prefix(3).map { String($0.text.prefix(2000)) }.joined(separator: "\n")
            XCTAssertEqual(Language.detect(sample), book.language, name)
        }
    }
}
```

- [ ] **Step 2: Run to verify it fails.** Run: `cd kit && swift build --build-tests 2>&1 | grep error: | head -3`. Expected: `cannot find 'Language' in scope`.

- [ ] **Step 3: Implement.** Port `cli/audiobookify/language.py` in full: the marker letters and word lists, the thresholds and the `Counter` logic.
  - Python's `Counter` becomes a `[String: Int]` built with `reduce(into:)`.
  - Word splitting must use the same regex as Python, via `NSRegularExpression` with the identical pattern.
  - Lowercasing: Python `.lower()` maps to Swift `lowercased()`. They agree for Slovak and English; the parity cases confirm it.

- [ ] **Step 4: Run.** `cd kit && swift test --filter LanguageTests 2>&1 | grep -E "error: -\[|Executed" | tail -3`. Expected: all pass.

- [ ] **Step 5: Commit.** `git add kit/Sources/AudiobookifyKit/Reading/Language.swift kit/Tests/AudiobookifyKitTests/LanguageTests.swift && git commit -m "feat(kit): language detection, matching Python"`

---

### Task 4: Speech fixes

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Reading/Speech.swift`
- Test: `kit/Tests/AudiobookifyKitTests/SpeechTests.swift`

**Interfaces:**
- Produces: `public enum Speech { static func speak(_ text: String, language: String = "en") -> String }`

- [ ] **Step 1: Write the failing test**

```swift
import XCTest
@testable import AudiobookifyKit

final class SpeechTests: XCTestCase {
    func testEveryRecordedTextIsSpokenAsPythonSpeaksIt() {
        for (i, c) in Parity.cases("speak").enumerated() {
            let language = c.args.count > 1 ? c.args[1].string! : c.kwargs["language"]?.string ?? "en"
            XCTAssertEqual(Speech.speak(c.args[0].string!, language: language), c.out?.string, "case \(i)")
        }
    }

    func testEveryChunkOfEveryBookIsSpokenAsPythonSpeaksIt() {
        for name in ["slovak-epub", "alice-epub", "slovak-notes-md", "ukazka-md", "slovak-classic-pdf"] {
            let book = Parity.book(name)
            for chapter in book.chapters {
                for chunk in chapter.chunks {
                    let text = chunk.text.replacingOccurrences(of: "\n", with: " ")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    XCTAssertEqual(Speech.speak(text, language: book.language), chunk.spoken, name)
                }
            }
        }
    }
}
```

- [ ] **Step 2: Run to verify it fails.** Expected: `cannot find 'Speech' in scope`.

- [ ] **Step 3: Implement.** Port `cli/audiobookify/speech.py`: roman numerals after heading words, English titles, `No.`, money, ranges, the Slovak abbreviations (longest first), the decimal comma, and dates with genitive ordinals. The order of substitutions inside `speak` is part of the behaviour, so keep it.
  - **Replacement callbacks:** `re.sub` with a function becomes a small helper `replacingMatches(of:in:with:)` that walks the matches in reverse and splices in each result.
  - **`_SENTENCE_FOLLOWS`:** it inspects the rest of the string after the match. Pass the full string and the match end to the callback.
  - **`re.IGNORECASE`** becomes `.caseInsensitive`.
  - **Escaping:** Python's `re.escape` becomes `NSRegularExpression.escapedPattern(for:)`.

- [ ] **Step 4: Run.** `cd kit && swift test --filter SpeechTests 2>&1 | grep -E "error: -\[|Executed" | tail -3`. Expected: all pass.

- [ ] **Step 5: Commit.** `git add kit/Sources/AudiobookifyKit/Reading/Speech.swift kit/Tests/AudiobookifyKitTests/SpeechTests.swift && git commit -m "feat(kit): speech fixes, matching Python"`

---

### Task 5: Chunking

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Reading/Chunking.swift`
- Test: `kit/Tests/AudiobookifyKitTests/ChunkingTests.swift`

**Interfaces:**
- Produces:
  - `public struct Chunk: Equatable { public let text: String; public let endsSentence: Bool; public let endsParagraph: Bool }`
  - `public enum Chunking { static let maxChunkCharacters = 400; static let maxSentenceCharacters = 1000; static func splitSentences(_: String, language: String = "en") -> [String]; static func chunkText(_: String, maxCharacters: Int = 400, language: String = "en", maxSentence: Int = 1000) -> [Chunk] }`

- [ ] **Step 1: Write the failing test**

```swift
import XCTest
@testable import AudiobookifyKit

final class ChunkingTests: XCTestCase {
    private func chunks(_ value: JSONValue?) -> [Chunk] {
        (value?.array ?? []).compactMap(\.object).map {
            Chunk(text: $0["text"]!.string!, endsSentence: $0["ends_sentence"]!.bool!,
                  endsParagraph: $0["ends_paragraph"]!.bool!)
        }
    }

    func testSentencesSplitAsPythonSplitsThem() {
        for (i, c) in Parity.cases("split_sentences").enumerated() {
            let language = c.args.count > 1 ? c.args[1].string! : c.kwargs["language"]?.string ?? "en"
            XCTAssertEqual(Chunking.splitSentences(c.args[0].string!, language: language), c.out?.strings, "case \(i)")
        }
    }

    func testChunksMatchPython() {
        for (i, c) in Parity.cases("chunk_text").enumerated() {
            let got = Chunking.chunkText(
                c.args[0].string!,
                maxCharacters: c.kwargs["max_characters"]?.int ?? (c.args.count > 1 ? c.args[1].int! : 400),
                language: c.kwargs["language"]?.string ?? (c.args.count > 2 ? c.args[2].string! : "en"),
                maxSentence: c.kwargs["max_sentence"]?.int ?? 1000)
            XCTAssertEqual(got, chunks(c.out), "case \(i)")
        }
    }

    func testEveryBookChunksAsPythonChunkedIt() {
        for name in ["slovak-epub", "alice-epub", "slovak-notes-md", "ukazka-md", "slovak-classic-pdf"] {
            let book = Parity.book(name)
            for chapter in book.chapters {
                let got = Chunking.chunkText(chapter.text, language: book.language)
                XCTAssertEqual(got.map(\.text), chapter.chunks.map(\.text), "\(name)/\(chapter.title)")
                XCTAssertEqual(got.map(\.endsParagraph), chapter.chunks.map(\.ends_paragraph), name)
            }
        }
    }

    func testAWholeLongBookChunksQuickly() {
        let alice = Parity.book("alice-epub").chapters.map(\.text).joined(separator: "\n\n")
        let book = String(repeating: alice + "\n\n", count: 4)   // ≈ 570 000 characters
        measure { _ = Chunking.chunkText(book, language: "en") }
        let started = Date()
        _ = Chunking.chunkText(book, language: "en")
        XCTAssertLessThan(Date().timeIntervalSince(started), 5, "chunking must not be quadratic")
    }
}
```

- [ ] **Step 2: Run to verify it fails.** Expected: `cannot find 'Chunking' in scope`.

- [ ] **Step 3: Implement.** Port `cli/audiobookify/chunking.py`: the abbreviation sets by language, `_SENTENCE_END`, the initial and abbreviation guard, `_fit` with `_CLAUSE_BREAKS`, `_paragraphs` with `_runs_on`/`_PARAGRAPH_END`, `_sentences_with_paragraphs`, and `chunk_text` with its flush rules.
  - **Lengths:** Python `len()` counts code points. Use `unicodeScalars.count` everywhere Python compares a length, not `String.count`, which counts grapheme clusters. Otherwise the 400 and 1000 limits drift on accented text.
  - **Slicing:** do string slicing on `unicodeScalars` offsets for the same reason.

- [ ] **Step 4: Run.** `cd kit && swift test --filter ChunkingTests 2>&1 | grep -E "error: -\[|Executed" | tail -3`. Expected: all pass, and the long book in under 5 s.

- [ ] **Step 5: Commit.** `git add kit/Sources/AudiobookifyKit/Reading/Chunking.swift kit/Tests/AudiobookifyKitTests/ChunkingTests.swift && git commit -m "feat(kit): sentence and paragraph chunking, matching Python"`

---

### Task 6: Narrative rules, part 1: lines, titles, running headers, contents chapters

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Reading/Narrative.swift`
- Test: `kit/Tests/AudiobookifyKitTests/NarrativeLineTests.swift`

**Interfaces:**
- Produces: `public enum Narrative { static func stripNonNarrative(_: String) -> String; static func dropRepeatedTitle(_ title: String, _ text: String) -> String; static func dropRunningLines(_ pages: [String]) -> [String]; static func isContentsChapter(title: String, text: String) -> Bool; static func cleanChapters(_: [Chapter]) -> [Chapter] }`

- [ ] **Step 1: Write the failing test**

```swift
import XCTest
@testable import AudiobookifyKit

final class NarrativeLineTests: XCTestCase {
    func testFurnitureIsStrippedAsPythonStripsIt() {
        for (i, c) in Parity.cases("strip_non_narrative").enumerated() {
            XCTAssertEqual(Narrative.stripNonNarrative(c.args[0].string!), c.out?.string, "case \(i)")
        }
    }

    func testRepeatedTitlesAreDroppedAsPythonDropsThem() {
        for (i, c) in Parity.cases("drop_repeated_title").enumerated() {
            XCTAssertEqual(Narrative.dropRepeatedTitle(c.args[0].string!, c.args[1].string!), c.out?.string, "case \(i)")
        }
    }

    func testRunningLinesAreDroppedAsPythonDropsThem() {
        for (i, c) in Parity.cases("drop_running_lines").enumerated() {
            XCTAssertEqual(Narrative.dropRunningLines(c.args[0].strings!), c.out?.strings, "case \(i)")
        }
    }

    func testContentsChaptersAreRecognisedAsPythonRecognisesThem() {
        for (i, c) in Parity.cases("is_contents_chapter").enumerated() {
            XCTAssertEqual(Narrative.isContentsChapter(title: c.args[0].string!, text: c.args[1].string!),
                           c.out?.bool, "case \(i)")
        }
    }

    func testChaptersAreCleanedAsPythonCleansThem() {
        for (i, c) in Parity.cases("clean_chapters").enumerated() {
            XCTAssertEqual(Narrative.cleanChapters(Parity.chapters(c.args[0])), Parity.chapters(c.out), "case \(i)")
        }
    }
}
```

- [ ] **Step 2: Run to verify it fails.** Expected: `cannot find 'Narrative' in scope`.

- [ ] **Step 3: Implement.** Port the first part of `cli/audiobookify/narrative.py`:
  - **Line rules:** `_PAGE_NUMBER`, `_ROMAN_PAGE`, `_LABELLED_PAGE`, `_RUNNING_HEADER` and the running-line constants.
  - **Footnotes, citations, links:** `_FOOTNOTE_*`, `_INLINE_MARKER`, `_CITATION`, `_LINK`, `_GAP_BEFORE_PUNCTUATION`, `_DOUBLE_SPACE`.
  - **Copyright and contents:** `_LEGAL_*`, `_LEGAL_PATTERN`, `_RIGHTS_RESERVED`, `_CONTENTS_TITLES`, `_DOT_LEADERS`, `_NUMBERED_ENTRY`, the contents ratios, `_TITLE_PUNCTUATION`, the Gutenberg markers, `_NUMERAL`, `_CHAPTER_NUMBER`.
  - **Functions:** `strip_non_narrative`, `_strip_gutenberg`, `drop_repeated_title`, `_comparable`, `drop_running_lines`, `is_contents_chapter`, `_clean_line`, `_is_furniture`, `_dropped_neighbour`, `_edge_lines`, `_normalised_title`, `clean_chapters`.
  - **Flags:** Python's `re.MULTILINE` becomes `.anchorsMatchLines`.
  - **`casefold()`:** Swift `lowercased()` is not identical for every character (German ß, for one). Implement `casefold` as `folding(options: [.caseInsensitive], locale: nil)` and let the parity cases decide. If a case fails on `ß` or a similar letter, record the ruling and match Python exactly with a small table.

- [ ] **Step 4: Run.** `cd kit && swift test --filter NarrativeLineTests 2>&1 | grep -E "error: -\[|Executed" | tail -3`. Expected: all pass.

- [ ] **Step 5: Commit.** `git add kit/Sources/AudiobookifyKit/Reading/Narrative.swift kit/Tests/AudiobookifyKitTests/NarrativeLineTests.swift && git commit -m "feat(kit): furniture, repeated titles and running lines, matching Python"`

---

### Task 7: Narrative rules, part 2: title pages, imprints, contents pages

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Reading/BookMatter.swift`
- Test: `kit/Tests/AudiobookifyKitTests/BookMatterTests.swift`

**Interfaces:**
- Consumes: `Narrative` helpers from Task 6 (`normalisedTitle`, `contentsTitles`), which become `internal static` there.
- Produces: `public enum BookMatter { static func isContentsPage(_ text: String, allowUnnumbered: Bool = false) -> Bool; static func matter(_ texts: [String]) -> [Bool] }`

- [ ] **Step 1: Write the failing test**

```swift
import XCTest
@testable import AudiobookifyKit

final class BookMatterTests: XCTestCase {
    func testContentsPagesAreRecognisedAsPythonRecognisesThem() {
        for (i, c) in Parity.cases("is_contents_page").enumerated() {
            let unnumbered = c.kwargs["allow_unnumbered"]?.bool ?? (c.args.count > 1 ? c.args[1].bool! : false)
            XCTAssertEqual(BookMatter.isContentsPage(c.args[0].string!, allowUnnumbered: unnumbered),
                           c.out?.bool, "case \(i)")
        }
    }

    func testBookMatterIsFoundAsPythonFindsIt() {
        for (i, c) in Parity.cases("book_matter").enumerated() {
            XCTAssertEqual(BookMatter.matter(c.args[0].strings!), c.out?.array?.compactMap(\.bool), "case \(i)")
        }
    }
}
```

- [ ] **Step 2: Run to verify it fails.** Expected: `cannot find 'BookMatter' in scope`.

- [ ] **Step 3: Implement.** Port the "title pages, imprints, contents" section of `narrative.py`:
  - **Constants:** every `_CONTENTS_*`, `_TRAILING_PAGE`, `_TRAILING_LEADER`, `_LEADER_ENTRY`, `_BARE_NUMBER`, `_NUMERAL_LINE`, `_SENTENCE_END_LINE`, `_SENTENCE_INSIDE`, `_TITLE_PAGE_*`, the matter zones, `_STORY_*`, `_PROSE_*` and `_IMPRINT_*`.
  - **Functions:** `is_contents_page`, `_page_numbers`, `_pages_ascend`, `_continues_contents`, `_is_title_page`, `_is_imprint`, `_is_story`, `_lines`, `_ends_sentence`, `_is_sentence`, `book_matter`.
  - **Inline flags:** the `(?i:…)` group in `_CHAPTER_NUMBER` is supported by ICU as written.

- [ ] **Step 4: Run.** Expected: all pass.

- [ ] **Step 5: Commit.** `git add kit/Sources/AudiobookifyKit/Reading/BookMatter.swift kit/Tests/AudiobookifyKitTests/BookMatterTests.swift kit/Sources/AudiobookifyKit/Reading/Narrative.swift && git commit -m "feat(kit): title pages, imprints and contents pages, matching Python"`

---

### Task 8: HTML to prose, with libxml2

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Reading/HTMLText.swift`
- Test: `kit/Tests/AudiobookifyKitTests/HTMLTextTests.swift`
- Modify: `fixtures/reading/export.py` (also record `htmltext.document_text` on raw documents)

**Interfaces:**
- Produces: `enum HTMLText { static func documentText(_ data: Data, stripCode: Bool = false) -> (text: String, heading: String); static func fragmentText(_ html: String, stripCode: Bool) -> HTMLDocument }`
- Also produces `HTMLDocument`, a small wrapper over the libxml2 tree. It offers the operations the readers need: `text(of:)`, `firstHeading()`, `children()` (for Markdown sections) and `elements(named:)`.

- [ ] **Step 1: Record the documents Python reads.** In `record.py`, add `"htmltext": ["document_text"]` to `RECORDED`. (`encode` already turns `bytes` into `{"base64": …}`.) Re-run `export.py`. Then run `python3 -c "import json;print(len(json.load(open('fixtures/reading/units.json'))['document_text']))"`. Expected: at least the EPUB test documents plus every spine item of `slovak.epub` and `alice.epub`.

- [ ] **Step 2: Write the failing test**

```swift
import XCTest
@testable import AudiobookifyKit

final class HTMLTextTests: XCTestCase {
    private func data(_ value: JSONValue) -> Data {
        if let s = value.string { return Data(s.utf8) }
        return Data(base64Encoded: value.object!["base64"]!.string!)!
    }

    func testEveryDocumentReadsAsLxmlReadsIt() {
        for (i, c) in Parity.cases("document_text").enumerated() {
            let strip = c.kwargs["strip_code"]?.bool ?? false
            let got = HTMLText.documentText(data(c.args[0]), stripCode: strip)
            let want = c.out!.array!
            XCTAssertEqual(got.text, want[0].string, "case \(i) text")
            XCTAssertEqual(got.heading, want[1].string, "case \(i) heading")
        }
    }

    func testSloppyHTMLReadsAsLxmlDoes() {
        let sloppy = Data("<html><body><p>Prvý odsek&nbsp;tu<p>Druhý <b>odsek</body>".utf8)
        let got = HTMLText.documentText(sloppy)
        XCTAssertEqual(got.text, "Prvý odsek\u{00A0}tu\n\nDruhý odsek")
    }
}
```

Before relying on the sloppy expectation, confirm it against lxml:

```bash
cd cli && .venv/bin/python -c "from audiobookify.htmltext import document_text; print(repr(document_text(b'<html><body><p>Prv\xc3\xbd odsek&nbsp;tu<p>Druh\xc3\xbd <b>odsek</body>')))"
```

Put the exact string lxml returns into the test.

- [ ] **Step 3: Run to verify it fails.** Expected: `cannot find 'HTMLText' in scope`.

- [ ] **Step 4: Implement** `HTMLText.swift` on libxml2. It must `import libxml2` and use its HTML parser, the same one `lxml.html` uses.
  - **Parsing:** use `htmlReadMemory(bytes, len, nil, nil, HTML_PARSE_RECOVER | HTML_PARSE_NOERROR | HTML_PARSE_NOWARNING | HTML_PARSE_NONET)`.
  - **Port of `htmltext.py`, strip and code tags:** `STRIP_TAGS` and `CODE_TAGS` nodes are removed with `xmlUnlinkNode` and `xmlFreeNode`.
  - **Port of `htmltext.py`, line breaks:**
    - Source newlines in text and tail nodes become spaces, except inside `pre`. lxml's `.tail` is the next text sibling in libxml2.
    - `PARAGRAPH_TAGS` get `"\n\n"` before and after. The "before" goes on the previous sibling's tail or on the parent's text.
    - `LINE_TAGS` get `"\n"` after.
    - Mutate the text nodes' contents with `xmlNodeSetContent`, or build the string in one walk that emits exactly what the mutated tree's `text_content()` would. The walk is simpler and must produce the same result.
  - **Port of `htmltext.py`, text and headings:** `text_of` is the node's text content through `normaliseWhitespace`. `first_heading` looks at `h1`, `h2`, `h3` in that order, with inner newlines collapsed.
  - **Memory:** free the document on exit with `defer { xmlFreeDoc(doc) }`.

- [ ] **Step 5: Run.** `cd kit && swift test --filter HTMLTextTests 2>&1 | grep -E "error: -\[|Executed" | tail -3`. Expected: all pass.
  - A failure on one document is most often a whitespace or entity difference, and the diff shows it.
  - If the SDK's libxml2 version differs from lxml's (2.14.6) in a way that changes the tree, record the ruling with the document index and handle that one construct explicitly.

- [ ] **Step 6: Commit.** `git add fixtures/reading kit/Sources/AudiobookifyKit/Reading/HTMLText.swift kit/Tests/AudiobookifyKitTests/HTMLTextTests.swift && git commit -m "feat(kit): markup to prose with libxml2, matching lxml"`

---

### Task 9: EPUB reader

**Files:**
- Modify: `kit/Package.swift` (add ZIPFoundation `exact: "0.9.20"` to the package, and its product to **both** the `AudiobookifyKit` target and the test target, which builds a DRM fixture with it)
- Create: `kit/Sources/AudiobookifyKit/Reading/EPUB.swift`
- Test: `kit/Tests/AudiobookifyKitTests/EPUBTests.swift`

**Interfaces:**
- Consumes: `HTMLText`, `Narrative`, `BookMatter`, `Language`, `BookText`.
- Produces: `public enum EPUB { static func read(_ url: URL) throws -> Book }`. It throws `ReadingError.drmProtected`, `.unreadableFile` or `.noTextFound`, as `extract_epub` does.

- [ ] **Step 1: Write the failing test**

```swift
import XCTest
@testable import AudiobookifyKit

final class EPUBTests: XCTestCase {
    private func sample(_ path: String) -> URL { VoiceReference.root.appendingPathComponent(path) }

    func testWholeBooksReadAsPythonReadsThem() throws {
        for name in ["slovak-epub", "alice-epub"] {
            let fixture = Parity.book(name)
            let book = try EPUB.read(sample(fixture.source))
            XCTAssertEqual(book.title, fixture.title, name)
            XCTAssertEqual(book.author, fixture.author, name)
            XCTAssertEqual(book.language, fixture.language, name)
            XCTAssertEqual(book.chapters.map(\.title), fixture.chapters.map(\.title), name)
            for (got, want) in zip(book.chapters, fixture.chapters) {
                XCTAssertEqual(got.text, want.text, "\(name)/\(want.title)")
            }
        }
    }

    func testAFileThatIsNotAnEPUBIsAPlainError() {
        let junk = FileManager.default.temporaryDirectory.appendingPathComponent("junk.epub")
        try? Data("not a zip".utf8).write(to: junk)
        XCTAssertThrowsError(try EPUB.read(junk)) { XCTAssertEqual($0 as? ReadingError, .unreadableFile) }
    }

    func testAnEncryptedEPUBIsAPlainError() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("drm.epub")
        try? FileManager.default.removeItem(at: url)
        let archive = try XCTUnwrap(Archive(url: url, accessMode: .create))
        for (path, body) in [("META-INF/container.xml", "<container/>"), ("META-INF/encryption.xml", "<encryption/>")] {
            let data = Data(body.utf8)
            try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(data.count)) { position, size in
                data.subdata(in: Int(position)..<Int(position) + size)
            }
        }
        XCTAssertThrowsError(try EPUB.read(url)) { XCTAssertEqual($0 as? ReadingError, .drmProtected) }
    }
}
```

At the top of the file, add `import ZIPFoundation`.

- [ ] **Step 2: Run to verify it fails.** Expected: `cannot find 'EPUB' in scope`.

- [ ] **Step 3: Implement.** Port `cli/audiobookify/epub.py`: `_read`, `_opf_path`, `_spine_ids`, `_meta`, `_nav_titles` (EPUB 3 nav, then NCX), `_cover`, `_join`, and the order of operations in the spine loop.
  - **Spine loop order:** `document_text` → title → `is_contents_chapter` → `strip_non_narrative` → `drop_repeated_title` → `MIN_CHAPTER_CHARACTERS` → `book_matter` filter → `localise_titles`.
  - **Parsing:** the OPF, container and NCX are XML, read with libxml2's `xmlReadMemory` and XPath with namespaces (`xmlXPathRegisterNs`), using the same prefixes as `_NS`. The nav document is HTML, read with `HTMLText`'s parser.
  - **Zip:** ZIPFoundation's `Archive(data:accessMode: .read)` reads entries into `Data`. Paths join with POSIX rules (`_join` normalises `..`).

- [ ] **Step 4: Run.** `cd kit && swift test --filter EPUBTests 2>&1 | grep -E "error: -\[|Executed" | tail -3`. Expected: all pass. Both sample EPUBs must exist: `samples/slovak.epub` from `samples/make_slovak_samples.py`, and `samples/alice.epub` as downloaded for the Mac tests.

- [ ] **Step 5: Commit.** `git add kit/Package.swift kit/Package.resolved kit/Sources/AudiobookifyKit/Reading/EPUB.swift kit/Tests/AudiobookifyKitTests/EPUBTests.swift && git commit -m "feat(kit): EPUB reader, matching Python book for book"`

---

### Task 10: Markdown reader

**Files:**
- Modify: `kit/Package.swift` (add `swift-cmark`, `revision: "swift-6.4.0-RELEASE"`, products `cmark-gfm` and `cmark-gfm-extensions`)
- Create: `kit/Sources/AudiobookifyKit/Reading/Markdown.swift`
- Test: `kit/Tests/AudiobookifyKitTests/MarkdownTests.swift`

**Interfaces:**
- Consumes: `HTMLText`, `Narrative`, `Language`, `BookText`.
- Produces: `public enum Markdown { static func read(_ url: URL) throws -> Book; static func splitFrontMatter(_ raw: String) -> (metadata: [String: String], body: String); static func chapterLevel(html: String) -> Int }`

- [ ] **Step 1: Write the failing test**

```swift
import XCTest
@testable import AudiobookifyKit

final class MarkdownTests: XCTestCase {
    func testFrontMatterSplitsAsPythonSplitsIt() {
        for (i, c) in Parity.cases("split_front_matter").enumerated() {
            let got = Markdown.splitFrontMatter(c.args[0].string!)
            let want = c.out!.array!
            XCTAssertEqual(got.metadata, want[0].object!.mapValues { $0.string! }, "case \(i)")
            XCTAssertEqual(got.body, want[1].string, "case \(i)")
        }
    }

    func testChapterLevelMatchesPython() {
        for (i, c) in Parity.cases("chapter_level").enumerated() {
            XCTAssertEqual(Markdown.chapterLevel(html: c.args[0].object!["html"]!.string!), c.out?.int, "case \(i)")
        }
    }

    func testWholeMarkdownBooksReadAsPythonReadsThem() throws {
        for name in ["slovak-notes-md", "ukazka-md"] {
            let fixture = Parity.book(name)
            let book = try Markdown.read(VoiceReference.root.appendingPathComponent(fixture.source))
            XCTAssertEqual(book.title, fixture.title, name)
            XCTAssertEqual(book.language, fixture.language, name)
            XCTAssertEqual(book.chapters.map(\.title), fixture.chapters.map(\.title), name)
            XCTAssertEqual(book.chapters.map(\.text), fixture.chapters.map(\.text), name)
        }
    }
}
```

- [ ] **Step 2: Run to verify it fails.** Expected: `cannot find 'Markdown' in scope`.

- [ ] **Step 3: Implement.** Port `cli/audiobookify/markdown.py`: `extract_markdown`, `split_front_matter`, `_render`, `_title_from`, `chapter_level`, `_chapters` and `MIN_CHAPTER_CHARACTERS`.
  - **Rendering:** `cmark_gfm_core_extensions_ensure_registered()`, then a parser with the `table` extension attached and `CMARK_OPT_DEFAULT`. Render with `cmark_render_html`. This matches markdown-it's `commonmark` preset plus `table`.
  - **The rest** goes through `HTMLText.fragmentText(html, stripCode: true)`, with `img` stripped as Python does.
  - **Differences between renderers:** markdown-it and cmark can differ in rare HTML details, such as `\n` placement between blocks. Only the extracted text is compared. If a case differs, record the ruling and normalise the one construct.

- [ ] **Step 4: Run.** Expected: all pass.

- [ ] **Step 5: Commit.** `git add kit/Package.swift kit/Package.resolved kit/Sources/AudiobookifyKit/Reading/Markdown.swift kit/Tests/AudiobookifyKitTests/MarkdownTests.swift && git commit -m "feat(kit): Markdown reader, matching Python"`

---

### Task 11: PDF reader (text layer)

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Reading/PDF.swift`
- Test: `kit/Tests/AudiobookifyKitTests/PDFTests.swift`

**Interfaces:**
- Consumes: `Narrative.dropRunningLines`, `BookMatter.matter`, `Narrative.cleanChapters`, `Language`, `BookText`.
- Produces:
  - `public enum PDF { static let scannedCharsPerPage = 100; static let pagesPerPart = 25; static func read(_ url: URL) throws -> Book; static func book(fromPages: [String], outline: [(page: Int, title: String)], metadata: (title: String?, author: String?, language: String?)) throws -> Book; static func analysePages(_: [String], threshold: Int = 100) -> PageAnalysis }`
  - `public struct PageAnalysis: Equatable { pageCount, totalCharacters: Int; isScanned: Bool }`
  - `static func outline(of: PDFDocument) -> [(page: Int, title: String)]`: the first bookmark per page, in page order, as `_outline_starts` returns
  - A scanned PDF throws `ReadingError.scannedNotSupported` on the phone (the spec keeps OCR Mac-only). Add that case to `ReadingError`, with wording taken from `errors.py`'s scanned message plus "Convert it on the Mac".

- [ ] **Step 1: Write the failing test**

```swift
import PDFKit
import XCTest
@testable import AudiobookifyKit

final class PDFTests: XCTestCase {
    func testScannedDetectionMatchesPython() {
        for (i, c) in Parity.cases("analyse_pages").enumerated() {
            let got = PDF.analysePages(c.args[0].strings!, threshold: c.kwargs["threshold"]?.int ?? 100)
            let want = c.out!.object!
            XCTAssertEqual(got.isScanned, want["is_scanned"]?.bool, "case \(i)")
            XCTAssertEqual(got.totalCharacters, want["total_characters"]?.int, "case \(i)")
        }
    }

    /// Given the same page texts pypdf produced, the book rules must build
    /// exactly the chapters Python built.
    func testFromPypdfsPagesTheChaptersMatchPython() throws {
        let fixture = Parity.book("slovak-classic-pdf")
        let url = VoiceReference.root.appendingPathComponent(fixture.source)
        let outline = PDF.outline(of: try XCTUnwrap(PDFDocument(url: url)))
        let book = try PDF.book(fromPages: try XCTUnwrap(fixture.pages), outline: outline,
                                metadata: (fixture.title, fixture.author, nil))
        XCTAssertEqual(book.chapters.map(\.title), fixture.chapters.map(\.title))
        XCTAssertEqual(book.chapters.map(\.text), fixture.chapters.map(\.text))
    }

    func testPDFKitFindsTheSameWordsAsPypdf() throws {
        let fixture = Parity.book("slovak-classic-pdf")
        let document = try XCTUnwrap(PDFDocument(url: VoiceReference.root.appendingPathComponent(fixture.source)))
        for (index, pypdf) in (fixture.pages ?? []).enumerated() {
            let pdfkit = document.page(at: index)?.string ?? ""
            let words = { (s: String) in s.split(whereSeparator: \.isWhitespace).map(String.init) }
            XCTAssertEqual(words(pdfkit), words(pypdf), "page \(index + 1)")
        }
    }

    func testTheWholeClassicPDFReadsToTheSameChapters() throws {
        let fixture = Parity.book("slovak-classic-pdf")
        let book = try PDF.read(VoiceReference.root.appendingPathComponent(fixture.source))
        XCTAssertEqual(book.chapters.map(\.title), fixture.chapters.map(\.title))
        XCTAssertEqual(book.language, fixture.language)
    }
}
```

- [ ] **Step 2: Run to verify it fails.** Expected: `cannot find 'PDF' in scope`.

- [ ] **Step 3: Implement.** Port `cli/audiobookify/pdf.py` except OCR:
  - **Kept:** `analyse_pages`, `extract_pdf`'s order (normalise pages → `drop_running_lines` → blank `book_matter` pages → language → `clean_chapters` → `localise_titles`), `_outline_starts`, `_split_at`, `_split_into_parts`, `_pdf_language`, `_clean`.
  - **PDFKit mapping:**
    - Page text is `PDFPage.string`.
    - The outline is a walk of `PDFDocument.outlineRoot` using each item's `destination?.page` index, keeping the first title per page as Python does.
    - Metadata comes from `documentAttributes[.titleAttribute]` and `[.authorAttribute]`. The language comes from the catalog's `/Lang` through `CGPDFDocument.catalog`.
  - **Scanned files:** when `analysePages(...).isScanned`, throw `.scannedNotSupported`.

- [ ] **Step 4: Run.** Expected: all pass.
  - If `testPDFKitFindsTheSameWordsAsPypdf` fails, check first whether the difference is hyphenation or a ligature (`ﬁ`).
  - If the words differ only by such a join, normalise ligatures with NFKC on the PDFKit side, and record the ruling.
  - If the chapters still match (`testTheWholeClassicPDFReadsToTheSameChapters`), the spoken text is equal once whitespace is normalised.

- [ ] **Step 5: Commit.** `git add kit/Sources/AudiobookifyKit/Reading/PDF.swift kit/Sources/AudiobookifyKit/Reading/Book.swift kit/Tests/AudiobookifyKitTests/PDFTests.swift && git commit -m "feat(kit): PDF text reader, matching Python's chapters"`

---

### Task 12: One entry point and the whole-pipeline check

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Reading/Reader.swift`
- Test: `kit/Tests/AudiobookifyKitTests/PipelineTests.swift`
- Modify: `CLAUDE.md`: add `kit/` to the Layout and Commands sections, including `cd kit && swift test` and the fixture re-export command.

**Interfaces:**
- Produces:
  - `public enum Reader { static let suffixes: Set<String> = ["epub", "pdf", "md", "markdown"]; static func read(_ url: URL) throws -> Book }` dispatches by file extension, matching `cli.py`'s dispatch, and throws `.unreadableFile` for anything else.
  - `public enum Pipeline { static func chunks(for chapter: Chapter, language: String) -> [(chunk: Chunk, spoken: String)] }`: chunking, then `Speech.speak` on each chunk's text with newlines replaced by spaces and trimmed, exactly as `synth.py` does.

- [ ] **Step 1: Write the failing test**

```swift
import XCTest
@testable import AudiobookifyKit

final class PipelineTests: XCTestCase {
    func testEverySampleBookIsSpokenWordForWordAsTheMacSpeaksIt() throws {
        for name in ["slovak-epub", "alice-epub", "slovak-notes-md", "ukazka-md", "slovak-classic-pdf"] {
            let fixture = Parity.book(name)
            let book = try Reader.read(VoiceReference.root.appendingPathComponent(fixture.source))
            let spoken = book.chapters.flatMap { Pipeline.chunks(for: $0, language: book.language).map(\.spoken) }
            let expected = fixture.chapters.flatMap { $0.chunks.map(\.spoken) }
            if name.hasSuffix("pdf") {
                let words = { (s: [String]) in s.joined(separator: " ").split(whereSeparator: \.isWhitespace) }
                XCTAssertEqual(words(spoken), words(expected), name)
            } else {
                XCTAssertEqual(spoken, expected, name)
            }
        }
    }

    func testABookWithNothingToReadIsAPlainError() throws {
        let md = FileManager.default.temporaryDirectory.appendingPathComponent("only-code.md")
        try "```\nprint(1)\n```\n".write(to: md, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try Reader.read(md)) { XCTAssertEqual($0 as? ReadingError, .noTextFound) }
    }

    func testAnUnsupportedFileIsAPlainError() throws {
        let txt = FileManager.default.temporaryDirectory.appendingPathComponent("notes.docx")
        try Data("x".utf8).write(to: txt)
        XCTAssertThrowsError(try Reader.read(txt)) { XCTAssertEqual($0 as? ReadingError, .unreadableFile) }
    }
}
```

- [ ] **Step 2: Run to verify it fails.** Expected: `cannot find 'Reader' in scope`.

- [ ] **Step 3: Implement** `Reader.swift` with the dispatch and `Pipeline.chunks`.

- [ ] **Step 4: Run everything.**

```bash
cd kit && swift test 2>&1 | grep -E "error: -\[|Executed .* tests" | tail -3
cd ../cli && .venv/bin/python -m pytest tests -q | tail -1
```

Expected: every kit test passes, and the Python suite is green.

- [ ] **Step 5: Update `CLAUDE.md`**
  - Under **Layout**, add:
    ```
    kit/         AudiobookifyKit: the iPhone converter in Swift (reading, voice, audio)
    fixtures/    what Python does, recorded; the Swift port must match it
    ```
  - Under **Commands**, add:
    ```bash
    # Swift kit: parity with the Python pipeline, voice
    kit/Vendor/build-espeak-ng.sh        # once, after cloning
    cd kit && swift test
    # Re-record the parity fixtures after changing Python reading code
    cd cli && .venv/bin/python ../fixtures/reading/export.py
    ```
  - Under **Facts that are easy to get wrong**, add one paragraph:
    > **The Swift reading code is a port, and Python is the reference.** Change reading behaviour in Python first, re-export the fixtures, then make the Swift parity tests pass. Never edit a fixture by hand.

- [ ] **Step 6: Commit.** `git add kit/Sources/AudiobookifyKit/Reading/Reader.swift kit/Tests/AudiobookifyKitTests/PipelineTests.swift CLAUDE.md && git commit -m "feat(kit): one reader for every format; whole books spoken as the Mac speaks them"`
