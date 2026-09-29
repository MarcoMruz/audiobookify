# iOS Milestone 3: the iPhone app with a local library, implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** An iPhone app she can use end to end, on the phone alone:
- first run fetches the Slovak voice;
- she picks a book from Files, confirms four choices, and it becomes an audiobook on the phone;
- she listens with a player that works from the Lock Screen and remembers where she stopped.

**Architecture:**
- **Logic in the kit, screens in the app.**
  - Everything with a rule in it goes into `AudiobookifyKit` and is tested with `swift test` on macOS: the playback queue, the library listing, the wording, the resume position, the voice download and the one-at-a-time conversion queue.
  - The iPhone app (`ios/Audiobookify`, XcodeGen) is SwiftUI views, one `@Observable` app model, and the AVFoundation player. Its logic is tested by an XCTest target on the simulator.
- **Ported, not reinvented.**
  - The Mac's `PlaybackQueue`, `LibraryFormat`, `ChapterActions` and conversion wording are ported into the kit as they are, with the Mac's own test cases.
  - `library.read_entry` / `list_library` are ported against recorded Python output.
  - The Mac app keeps its own copies until Milestone 4, which moves Listening into the kit "and used by both apps" (spec). There, the Mac switches to the kit's copies and deletes its own.
- **Local library.** Finished audiobooks go into the app's `Documents` folder, which the Files app shows as *On My iPhone › Audiobookify*. Milestone 4 replaces it with the iCloud container. Conversion works in `Application Support/Working` (same volume, invisible in Files). Imported books are copied into `Caches/Inbox`.

**Tech Stack:**
- Swift 6 toolchain (language mode 5), SwiftUI, Observation, iOS 26
- AVFoundation (`AVPlayer`, `AVAudioSession`), MediaPlayer (`MPNowPlayingInfoCenter`, `MPRemoteCommandCenter`), UniformTypeIdentifiers, URLSession
- XcodeGen (as for VoiceProbe), `xcodebuild test` on the iPhone 17e simulator
- The kit from Milestones 0–2: `Reader`, `Converter`, `Voices`, `Manifest`, `LibraryNames`, `Estimate`

**Spec:** `docs/superpowers/specs/2026-09-28-ios-port-design.md`, Milestone 3 and the sections "Conversion", "Running it" and "iPhone screens". Milestone 2 results: `docs/superpowers/specs/2026-09-29-ios-m2-results.md`.

## Global Constraints

- **Deployment target** iOS 26.0. The kit stays iOS 26.0 + macOS 14.0; nothing in `kit/Sources/AudiobookifyKit` may use a UIKit- or macOS-only API.
- **No jargon** in anything she sees. The Mac's banned list (`piper onnx kokoro mlx espeak sidecar python json stdout`) plus `m4a m4b pcm aac` must not appear in any `Wording` string. File paths, voice names and language codes never appear either.
- **Every error** is the converter's plain wording plus a next step (`PlainError`); a view never invents failure wording.
- **Four choices, no settings:** which chapters, language (detected, changeable), reading speed, and one file or many. The defaults are all chapters, the detected language, normal speed and one file per chapter, so "Make the audiobook" works untouched.
- **One conversion at a time** on the phone; the others show as "Waiting".
- **No network at conversion time.** Voices are downloaded ahead of time: Slovak on first run; English the first time an English book is made, with the same megabyte progress.
- **Wording is the Mac's, from the kit:**
  - speed "Slower / Normal / Faster";
  - "This book is in", "Reading speed", "Save as", "What to read", "Make the audiobook";
  - "One file per chapter" / "Join into one file";
  - job states "Opening the book", "Getting the voice ready", "Ready to listen to", "Stopped", "Waiting", "Next to be made", "Waiting — 2nd in line";
  - the player's "Previous chapter", "Next chapter", "Pause", "Continue", "Play from the start";
  - download detail "18 MB of 63 MB".
- **Playback rules are the Mac's:**
  - previous restarts the chapter after 3 s;
  - the chapter follows playback, with a 0.25 s start tolerance;
  - a missing chapter file is skipped;
  - the end of a joined file is the end of the book.
- **Resume position** is kept per book, keyed with the Mac's `ListeningKey` (SHA-256 of `id:<id>` or `folder:<name>`, first 16 bytes, hex, prefix `book:`), so Milestone 4 can sync it unchanged.
- **Audio session** `.playback` / `.spokenAudio`, and `UIBackgroundModes: audio`, so listening continues with the phone locked.
- **Bundle id** `com.marcomruz.audiobookify`; display name `Audiobookify`.
- **Commits** on `feat/ios-m3-iphone-app`, created with `git checkout -b feat/ios-m3-iphone-app --no-track main`. Nothing is pushed.

## Screens (Don't-Make-Me-Think gate applied)

```
Library                         Confirm                          Book
┌─────────────────────────┐    ┌─────────────────────────┐     ┌─────────────────────────┐
│ Audiobooks              │    │ Povesti                 │     │ Povesti                 │
│ ┌─────────────────────┐ │    │ Pavol Dobšinský         │     │ Pavol Dobšinský         │
│ │ + Make an audiobook │ │    │                         │     │ 12 chapters · 4 hours   │
│ └─────────────────────┘ │    │ What to read   All 12 › │     │ ┌─────────────────────┐ │
│ Making now              │    │ This book is in Slovak ›│     │ │      Continue       │ │
│  Povesti · 12 min left  │    │ Reading speed   Normal ›│     │ └─────────────────────┘ │
│ Waiting                 │    │ Save as  One file per…  │     │   Play from the start   │
│  Sherlock · Next to be… │    │                         │     │ 1 Úvod          12 min  │
│ My audiobooks           │    │ ┌─────────────────────┐ │     │ 2 Soľ nad zlato 31 min  │
│  Alica · 2 hours 30 min │    │ │  Make the audiobook │ │     │ …                       │
├─────────────────────────┤    │ └─────────────────────┘ │     ├─────────────────────────┤
│ ▶ Úvod · Povesti     ⏸  │    │ Choose a different book │     │ ▶ Úvod · Povesti     ⏸  │
└─────────────────────────┘    └─────────────────────────┘     └─────────────────────────┘
```

- **Self-evident in 3 seconds:** ✓ One prominent action per screen: "Make an audiobook", "Make the audiobook", "Continue"/"Play".
- **Works with the defaults:** ✓ Every choice arrives with a sensible default, so tapping the prominent button always works.
- **Clear labels:** ✓ Buttons say what happens. The full player shows the label under each icon ("Previous chapter").
- **Progressive disclosure:** ✓ after revision. The chapter list is one row, "What to read · All 12", opening a picker. It was a full list on the confirm screen, which failed the gate.
- **Scannable hierarchy:** ✓ Large prominent buttons, grouped rows, and a mini player pinned at the bottom.
- **Verdict: SHIP.**

## Review Focus

1. **A book opened while one is converting.** The confirm screen must not touch the running job. Her new book is added as "Next to be made", and the running one keeps its progress. → Task 8 `testASecondBookWaitsForTheFirst`.
2. **The app is locked or sent to the background mid-conversion.** In this milestone iOS suspends the conversion (background continuation is Milestone 5). The screen must not auto-lock while converting in the foreground. Returning must continue, not restart or fail. → Task 9 `testConvertingKeepsTheScreenAwake`.
3. **A saved place in a chapter that no longer exists** (the book was remade, a file deleted). "Continue" must fall back to the start of the book, not fail or play the wrong file. → Task 4 `testAPlaceInAChapterThatIsGoneStartsTheBookAgain`.
4. **A book opened from Mail or Safari (an "Open in" copy) whose name repeats or contains odd characters**, or a file the app cannot read. It must be read from a private copy and give plain errors. The inbox is cleaned when she moves on. → Task 8 `testAnUnreadableFileIsAPlainProblem` and `testTheInboxIsEmptiedAfterConverting`.
5. **Interrupted voice download** (no signal on first run, lost mid-way). It must be a plain error with "Try again". It must never leave a partial file that later counts as installed. → Task 5 `testACutDownloadLeavesNothingInstalled`.

---

### Task 1: Playback queue and phrasing in the kit (ported from the Mac)

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Playback/PlaybackQueue.swift`
- Create: `kit/Sources/AudiobookifyKit/Playback/Phrasing.swift`
- Test: `kit/Tests/AudiobookifyKitTests/PlaybackQueueTests.swift`, `kit/Tests/AudiobookifyKitTests/PhrasingTests.swift`

**Interfaces:**
- Consumes: `PlainError` (M2, `Conversion/PlainError.swift`).
- Produces:
  - `public struct PlaybackQueue: Equatable, Sendable`, with `Mark(file: URL, start: Double, title: String)`, `restartThreshold`, `startTolerance`, `marks`, `current`, `currentMark`, `next()`, `previous(elapsedInMark:)`, `mark(in:at:)`, `elapsed(inMark:at:)`, `duration(ofMark:fileDuration:)`, `time(inMark:elapsed:fileDuration:)`, `nextStartsNewFile` and `moved(to:)`. The semantics are exactly those of `app/Audiobookify/Models/PlaybackQueue.swift`.
  - `public enum PlaybackError: PlainError, Equatable { case nothingToPlay, audioFileMissing, couldNotPlay }`, with the Mac's wording.
  - `public enum Phrasing { static func duration(_:) -> String; static func chapterPlace(number:of:) -> String; static func position(elapsed:length:) -> String; static func summary(chapterCount: Int, totalSeconds: Double, isSingleFile: Bool) -> String }`

- [ ] **Step 1: Branch**

```bash
cd /Users/marcomruz/development/tts-app && git checkout -b feat/ios-m3-iphone-app --no-track main
```

- [ ] **Step 2: Write the failing tests** (the Mac's cases, from `app/Tests/main.swift:545-607` and `:519-532, :616-624`)

```swift
import XCTest
@testable import AudiobookifyKit

final class PlaybackQueueTests: XCTestCase {
    let folder = URL(fileURLWithPath: "/tmp/Audiobookify/Kniha")
    var files: [URL] { (1...3).map { folder.appendingPathComponent("0\($0).m4a") } }
    var chapters: PlaybackQueue {
        PlaybackQueue(marks: files.enumerated().map { .init(file: $0.element, start: 0, title: "Kapitola \($0.offset + 1)") },
                      current: 1)
    }
    var joined: URL { folder.appendingPathComponent("Kniha.m4b") }
    var markers: PlaybackQueue {
        PlaybackQueue(marks: [0.0, 300, 900].enumerated().map { .init(file: joined, start: $0.element, title: "Kapitola \($0.offset + 1)") },
                      current: 0)
    }

    func testNextAndPrevious() {
        XCTAssertEqual(chapters.next(), 2)
        XCTAssertNil(PlaybackQueue(marks: chapters.marks, current: 2).next())
        XCTAssertEqual(chapters.previous(elapsedInMark: PlaybackQueue.restartThreshold), 0)
        XCTAssertEqual(chapters.previous(elapsedInMark: PlaybackQueue.restartThreshold + 0.1), 1)
        XCTAssertEqual(chapters.previous(elapsedInMark: 1), 0)
        XCTAssertEqual(chapters.previous(elapsedInMark: 40), 1)
        XCTAssertEqual(PlaybackQueue(marks: chapters.marks, current: 0).previous(elapsedInMark: 1), 0)
    }

    func testChaptersAreFoundByFileAndTime() {
        XCTAssertNil(chapters.mark(in: folder.appendingPathComponent("elsewhere.m4a"), at: 5))
        XCTAssertEqual(chapters.mark(in: files[2], at: 12), 2)
        XCTAssertEqual(markers.mark(in: joined, at: 450), 1)
        XCTAssertEqual(markers.mark(in: joined, at: 299.9), 1)
        XCTAssertEqual(markers.mark(in: joined, at: 299), 0)
        XCTAssertEqual(markers.mark(in: joined, at: 5000), 2)
    }

    func testTimesInsideChapters() {
        XCTAssertEqual(markers.elapsed(inMark: 1, at: 450), 150)
        XCTAssertEqual(markers.duration(ofMark: 1, fileDuration: 1200), 600)
        XCTAssertEqual(markers.duration(ofMark: 2, fileDuration: 1200), 300)
        XCTAssertEqual(PlaybackQueue(marks: markers.marks, current: 9).current, 2)
        XCTAssertEqual(markers.time(inMark: 1, elapsed: 100, fileDuration: 1200), 400)
        XCTAssertLessThan(markers.time(inMark: 1, elapsed: 9999, fileDuration: 1200), 900)
        XCTAssertEqual(markers.mark(in: joined, at: markers.time(inMark: 1, elapsed: 600, fileDuration: 1200)), 1)
        XCTAssertEqual(markers.time(inMark: 1, elapsed: -5, fileDuration: 1200), 300)
        XCTAssertEqual(markers.time(inMark: 2, elapsed: 50, fileDuration: 0), 950)
    }

    func testTheEndOfAJoinedFileIsTheEndOfTheBook() {
        XCTAssertFalse(markers.nextStartsNewFile)
        XCTAssertTrue(chapters.nextStartsNewFile)
        XCTAssertNil(PlaybackQueue(marks: [], current: 0).next())
    }

    func testPlaybackProblemsArePlain() {
        XCTAssertEqual(PlaybackError.audioFileMissing.message, "This chapter's file is no longer there.")
        XCTAssertEqual(PlaybackError.nothingToPlay.suggestion, "Try making it again from the book.")
    }
}
```

`PhrasingTests.swift`:

```swift
import XCTest
@testable import AudiobookifyKit

final class PhrasingTests: XCTestCase {
    func testDurationsAsTheMacSaysThem() {
        XCTAssertEqual(Phrasing.duration(20), "under a minute")
        XCTAssertEqual(Phrasing.duration(60), "1 minute")
        XCTAssertEqual(Phrasing.duration(3600), "1 hour")
        XCTAssertEqual(Phrasing.duration(9000), "2 hours 30 min")
        XCTAssertFalse(Phrasing.duration(3661).contains(":"))
    }

    func testPlacesAndPositions() {
        XCTAssertEqual(Phrasing.chapterPlace(number: 2, of: 3), "Chapter 2 of 3")
        XCTAssertEqual(Phrasing.chapterPlace(number: 1, of: 1), "The whole audiobook")
        XCTAssertEqual(Phrasing.position(elapsed: 185, length: 760), "3:05 of 12:40")
        XCTAssertEqual(Phrasing.position(elapsed: 3725, length: 4000), "1:02:05 of 1:06:40")
        XCTAssertEqual(Phrasing.position(elapsed: 12, length: 0), "0:12")
        XCTAssertEqual(Phrasing.position(elapsed: .nan, length: .infinity), "0:00")
    }

    func testSummaries() {
        XCTAssertEqual(Phrasing.summary(chapterCount: 2, totalSeconds: 180, isSingleFile: false), "2 chapters · 3 minutes")
        XCTAssertEqual(Phrasing.summary(chapterCount: 1, totalSeconds: 180, isSingleFile: false), "1 chapter · 3 minutes")
        XCTAssertEqual(Phrasing.summary(chapterCount: 5, totalSeconds: 180, isSingleFile: true), "3 minutes")
    }
}
```

- [ ] **Step 3: Run them to verify they fail**

Run: `cd kit && swift test --filter 'PlaybackQueueTests|PhrasingTests' 2>&1 | grep -E "error:" | head -3`
Expected: `cannot find 'PlaybackQueue' in scope`.

- [ ] **Step 4: Implement**

- Copy `app/Audiobookify/Models/PlaybackQueue.swift` to `kit/Sources/AudiobookifyKit/Playback/PlaybackQueue.swift`.
  - Mark the struct, `Mark`, its init, both constants and every method `public`, and add `Sendable` to both types.
  - Replace the trailing `extension PlainError { static let … }` (the Mac's `PlainError` is a struct) with:

```swift
/// What can go wrong pressing play, in the Mac's words.
public enum PlaybackError: PlainError, Equatable {
    case nothingToPlay, audioFileMissing, couldNotPlay

    public var message: String {
        switch self {
        case .nothingToPlay: return "There is nothing to play in this audiobook."
        case .audioFileMissing: return "This chapter's file is no longer there."
        case .couldNotPlay: return "This chapter could not be played."
        }
    }

    public var suggestion: String {
        switch self {
        case .nothingToPlay: return "Try making it again from the book."
        case .audioFileMissing: return "It may have been moved or deleted. Make the audiobook again to get it back."
        case .couldNotPlay: return "The file may be damaged. Make the audiobook again to get a fresh copy."
        }
    }
}
```

- Copy `app/Audiobookify/Models/LibraryFormat.swift` to `kit/Sources/AudiobookifyKit/Playback/Phrasing.swift`, then:
  - rename the enum `Phrasing` and make it `public`;
  - change `summary` to take `(chapterCount:totalSeconds:isSingleFile:)`;
  - drop `withFinished`, which returns with listened-to marks in Milestone 4.

- [ ] **Step 5: Run them to verify they pass**

Run: `cd kit && swift test --filter 'PlaybackQueueTests|PhrasingTests' 2>&1 | grep -E "Executed|error:" | tail -1`
Expected: `Executed 8 tests, with 0 failures`.

- [ ] **Step 6: Commit**

```bash
git add kit/Sources/AudiobookifyKit/Playback kit/Tests/AudiobookifyKitTests/PlaybackQueueTests.swift kit/Tests/AudiobookifyKitTests/PhrasingTests.swift
git commit -m "feat(kit): the Mac's playback rules and phrasing, for the iPhone"
```

---

### Task 2: Library listing (parity with `library.read_entry` / `list_library`)

**Files:**
- Create: `fixtures/library/export.py`, `fixtures/library/cases/**`, `fixtures/library/expected.json`
- Create: `kit/Sources/AudiobookifyKit/Library/LibraryListing.swift`
- Test: `kit/Tests/AudiobookifyKitTests/LibraryListingTests.swift`

**Interfaces:**
- Consumes: `Manifest.fileName` (M2).
- Produces:
  - `public struct LibraryChapter: Equatable, Sendable { title: String; seconds: Double; file: String }`
  - `public struct LibraryBook: Identifiable, Equatable, Sendable { id: String /* stableID or "folder:"+name */; stableID: String; title; author; folder: URL; kind: String; chapterCount: Int; totalSeconds: Double; created: String; chapters: [LibraryChapter]; isSingleFile: Bool { kind == "single" }; func url(of chapter: LibraryChapter) -> URL }`
  - `public enum LibraryListing { static let audioSuffixes: Set<String> = ["mp3", "m4b", "m4a"]; static func read(_ folder: URL) -> LibraryBook?; static func list(_ directory: URL) -> [LibraryBook] }`

- [ ] **Step 1: Write the exporter**

`fixtures/library/export.py` (run from `cli/`):

```python
"""Record how the Mac lists library folders, for the Swift kit.

Run from cli/:  .venv/bin/python ../fixtures/library/export.py
"""
from __future__ import annotations

import json
import shutil
from pathlib import Path

from audiobookify.library import list_library, read_entry

HERE = Path(__file__).resolve().parent
CASES = HERE / "cases"

MANIFEST = {"version": 1, "id": "66bd1f71168c42228e69bcd83c259edc", "title": "Povesti",
            "author": "Pavol Dobšinský", "language": "sk", "kind": "chapters",
            "chapters": [{"title": "Úvod", "seconds": 12.35}, {"title": "Soľ nad zlato", "seconds": 600.0}],
            "total_seconds": 612.35, "created": "2026-09-29T07:13:10+00:00"}

LAYOUT: dict[str, dict[str, object]] = {
    "with-manifest": {"01 Úvod.m4a": b"", "02 Soľ nad zlato.m4a": b"", "audiobook.json": MANIFEST},
    "single": {"Povesti.m4b": b"", "audiobook.json": {**MANIFEST, "kind": "single", "id": "0" * 32,
                                                       "created": "2026-09-28T07:00:00+00:00",
                                                       "chapters": [{"title": "Povesti", "seconds": 612.35}]}},
    "no-manifest": {"01 Prvá.mp3": b"", "02 Druhá.mp3": b""},
    "damaged-manifest": {"01 A.m4a": b"", "audiobook.json": b"{not json"},
    "manifest-not-a-dict": {"01 A.m4a": b"", "audiobook.json": [1, 2]},
    "stale-manifest": {"01 A.m4a": b"", "02 B.m4a": b"", "03 C.m4a": b"", "audiobook.json": MANIFEST},
    "no-id": {"01 A.m4a": b"", "audiobook.json": {k: v for k, v in MANIFEST.items() if k != "id"}
              | {"chapters": [{"title": "", "seconds": 1.004}], "created": "2026-09-27T07:00:00+00:00"}},
    "upper-case-suffix": {"01 A.MP3": b"", "cover.jpg": b""},
    "sort-order": {"Ábel.m4a": b"", "B.m4a": b"", "a.m4a": b"", "Z.m4a": b""},
    "no-audio": {"cover.jpg": b"", "notes.txt": b""},
    ".Povesti-job1-working": {"01 A.m4a": b""},
}


def write_case(folder: Path, files: dict[str, object]) -> None:
    folder.mkdir(parents=True)
    for name, content in files.items():
        data = content if isinstance(content, bytes) else json.dumps(content, ensure_ascii=False).encode()
        (folder / name).write_bytes(data)


def describe(entry, files: dict[str, object]) -> dict | None:
    if entry is None:
        return None
    d = entry.as_dict()
    d["folder"] = Path(d["folder"]).name
    # Without `created` in a manifest it comes from file times, which git does not keep.
    manifest = files.get("audiobook.json")
    if not (isinstance(manifest, dict) and "created" in manifest):
        d["created"] = None
    return d


def main() -> None:
    shutil.rmtree(CASES, ignore_errors=True)
    for name, files in LAYOUT.items():
        write_case(CASES / name, files)
    expected = {
        "entries": {name: describe(read_entry(CASES / name), files) for name, files in LAYOUT.items()},
        "listed": [e.folder.name for e in list_library(CASES)
                   if describe(e, LAYOUT[e.folder.name])["created"]],
    }
    (HERE / "expected.json").write_text(json.dumps(expected, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
```

Run: `cd cli && .venv/bin/python ../fixtures/library/export.py && python3 -c "import json;e=json.load(open('../fixtures/library/expected.json'));print(e['listed']);print(e['entries']['sort-order']['audio_files'])"`
Expected:
- `listed` starts with `with-manifest` (newest `created`), and does not contain `.Povesti-job1-working`;
- `sort-order` files in code-point order: `['B.m4a', 'Z.m4a', 'a.m4a', 'Ábel.m4a']`.

Add `fixtures/library/cases/** -text` to `.gitattributes`.

- [ ] **Step 2: Write the failing test**

```swift
import XCTest
@testable import AudiobookifyKit

final class LibraryListingTests: XCTestCase {
    struct Expected: Decodable {
        struct Entry: Decodable {
            struct Chapter: Decodable { let title: String; let seconds: Double; let file: String }
            let id, title, author, folder, kind: String
            let chapterCount: Int; let totalSeconds: Double; let created: String?
            let audioFiles: [String]; let chapters: [Chapter]
            enum CodingKeys: String, CodingKey {
                case id, title, author, folder, kind, created, chapters
                case chapterCount = "chapter_count", totalSeconds = "total_seconds", audioFiles = "audio_files"
            }
        }
        let entries: [String: Entry?]
        let listed: [String]
    }
    let root = VoiceReference.root.appendingPathComponent("fixtures/library")
    var expected: Expected {
        try! JSONDecoder().decode(Expected.self, from: Data(contentsOf: root.appendingPathComponent("expected.json")))
    }

    func testEveryFolderReadsAsTheMacReadsIt() {
        for (name, entry) in expected.entries {
            let ours = LibraryListing.read(root.appendingPathComponent("cases/\(name)"))
            guard let entry else { XCTAssertNil(ours, name); continue }
            guard let ours else { XCTFail("\(name): not listed"); continue }
            XCTAssertEqual(ours.stableID, entry.id, name)
            XCTAssertEqual(ours.title, entry.title, name)
            XCTAssertEqual(ours.author, entry.author, name)
            XCTAssertEqual(ours.folder.lastPathComponent, entry.folder, name)
            XCTAssertEqual(ours.kind, entry.kind, name)
            XCTAssertEqual(ours.chapterCount, entry.chapterCount, name)
            XCTAssertEqual(ours.totalSeconds, entry.totalSeconds, accuracy: 1e-9, name)
            if let created = entry.created { XCTAssertEqual(ours.created, created, name) }
            XCTAssertEqual(ours.chapters.map(\.file), entry.audioFiles, name)
            XCTAssertEqual(ours.chapters.map(\.title), entry.chapters.map(\.title), name)
            XCTAssertEqual(ours.chapters.map(\.seconds), entry.chapters.map(\.seconds), name)
        }
    }

    func testTheLibraryIsNewestFirstAndSkipsHiddenFolders() {
        let listed = LibraryListing.list(root.appendingPathComponent("cases")).map(\.folder.lastPathComponent)
        XCTAssertEqual(listed.filter(expected.listed.contains), expected.listed)
        XCTAssertFalse(listed.contains { $0.hasPrefix(".") })
        XCTAssertFalse(listed.contains("no-audio"))
    }

    func testABookIsKnownByItsIDOrItsFolder() {
        let cases = root.appendingPathComponent("cases")
        XCTAssertEqual(LibraryListing.read(cases.appendingPathComponent("with-manifest"))?.id, "66bd1f71168c42228e69bcd83c259edc")
        XCTAssertEqual(LibraryListing.read(cases.appendingPathComponent("no-manifest"))?.id, "folder:no-manifest")
    }

    func testAMissingLibraryIsEmpty() {
        XCTAssertEqual(LibraryListing.list(URL(fileURLWithPath: "/nonexistent-\(UUID())")), [])
    }
}
```

- [ ] **Step 3: Run it to verify it fails**

Run: `cd kit && swift test --filter LibraryListingTests 2>&1 | grep -E "error:" | head -2`
Expected: `cannot find 'LibraryListing' in scope`.

- [ ] **Step 4: Implement**

`LibraryListing.swift` ports `read_entry`, `_chapters`, `_read_manifest`, `_infer_kind`, `_timestamp_of` and `list_library` line for line:

- **Audio files:** regular files whose lowercased extension is in `audioSuffixes`. They are sorted by Unicode scalar values, as Python sorts strings: `$0.unicodeScalars.lexicographicallyPrecedes($1.unicodeScalars)`, not `String <`.
- **Manifest:** `JSONSerialization` to `[String: Any]`. Anything that is not a dictionary, and any read or parse error, gives `[:]`.
- **Missing values:** Python's `manifest.get(k) or default` becomes "the value if it is a non-empty `String` (or a non-zero number for numbers), else the default".
- **`created` without a manifest value:** the newest file modification time in UTC, formatted as in `Manifest` (`yyyy-MM-dd'T'HH:mm:ssxxx`).
- **Chapters:** titles and seconds come from the manifest only when its chapter count equals the audio count. Otherwise the title is the file name without its extension and the seconds are 0. Seconds are rounded to 2 decimals.
- **`list`:** skips non-folders and names starting with `.`, then sorts by `(created, modification time)` descending.
- **`id`:** `stableID.isEmpty ? "folder:" + folder.lastPathComponent : stableID`.
- **`url(of:)`:** `folder.appendingPathComponent(chapter.file)`.

- [ ] **Step 5: Run it to verify it passes**

Run: `cd kit && swift test --filter LibraryListingTests 2>&1 | grep -E "Executed|error:" | tail -1`
Expected: `Executed 4 tests, with 0 failures`.

- [ ] **Step 6: Commit**

```bash
git add .gitattributes fixtures/library kit/Sources/AudiobookifyKit/Library/LibraryListing.swift kit/Tests/AudiobookifyKitTests/LibraryListingTests.swift
git commit -m "feat(kit): the library listed as the Mac lists it"
```

---

### Task 3: Wording (the Mac's words, from the kit)

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Wording/Wording.swift`
- Test: `kit/Tests/AudiobookifyKitTests/WordingTests.swift`

**Interfaces:**
- Consumes: `SpeedPreset` (M2), `ReadingError`, `ConversionError`, `PlaybackError` (`PlainError`).
- Produces:
  - `public enum OutputChoice: String, CaseIterable, Sendable { case separateChapters, singleFile; var label: String; var explanation: String; var isSingleFile: Bool }`
  - `public enum Wording`, holding every string below as `static let` or `static func`.

- [ ] **Step 1: Write the failing test**

```swift
import XCTest
@testable import AudiobookifyKit

final class WordingTests: XCTestCase {
    func testTheMacsWords() {
        XCTAssertEqual(SpeedPreset.allCases.map(Wording.speed), ["Slower", "Normal", "Faster"])
        XCTAssertEqual(Wording.language("sk"), "Slovak")
        XCTAssertEqual(Wording.language("en"), "English")
        XCTAssertEqual(Wording.language("de"), "English")
        XCTAssertEqual(OutputChoice.separateChapters.label, "One file per chapter")
        XCTAssertEqual(OutputChoice.singleFile.label, "Join into one file")
        XCTAssertEqual(Wording.waiting(position: 1), "Next to be made")
        XCTAssertEqual(Wording.waiting(position: 2), "Waiting — 2nd in line")
        XCTAssertEqual(Wording.waiting(position: 3), "Waiting — 3rd in line")
        XCTAssertEqual(Wording.waiting(position: 7), "Waiting — 7th in line")
        XCTAssertEqual(Wording.downloadDetail(done: 18_400_000, total: 63_201_294), "18 MB of 63 MB")
        XCTAssertEqual(Wording.downloadDetail(done: 0, total: nil), "This happens once. It can be used offline afterwards.")
        XCTAssertEqual(Wording.chaptersChosen(12, of: 12), "All 12")
        XCTAssertEqual(Wording.chaptersChosen(3, of: 12), "3 of 12")
        XCTAssertEqual(Wording.chaptersChosen(1, of: 1), "All")
    }

    func testProgressSaysWhatIsHappeningAndHowLongIsLeft() {
        XCTAssertEqual(Wording.progress(message: "Reading Úvod", secondsRemaining: nil), "Reading Úvod")
        XCTAssertEqual(Wording.progress(message: "Reading Úvod", secondsRemaining: 600), "Reading Úvod · About 10 minutes left")
    }

    func testNothingSheSeesUsesJargon() {
        let banned = ["piper", "onnx", "kokoro", "mlx", "espeak", "sidecar", "python", "json", "stdout",
                      "m4a", "m4b", "pcm", "aac", "sk_sk", "en_us"]
        let errors: [PlainError] = [ConversionError.voiceMissing, ConversionError.audioNotSaved, ConversionError.unexpected,
                                    ReadingError.drmProtected, ReadingError.unreadableFile, ReadingError.noTextFound,
                                    ReadingError.noChaptersChosen, ReadingError.scannedNotSupported,
                                    PlaybackError.nothingToPlay, PlaybackError.audioFileMissing, PlaybackError.couldNotPlay]
        let texts = Wording.all + OutputChoice.allCases.flatMap { [$0.label, $0.explanation] }
            + SpeedPreset.allCases.map(Wording.speed) + errors.flatMap { [$0.message, $0.suggestion] }
        for text in texts {
            let lower = text.lowercased()
            XCTAssertFalse(text.isEmpty)
            banned.forEach { XCTAssertFalse(lower.contains($0), "\"\(text)\" says \($0)") }
        }
    }
}
```

- [ ] **Step 2: Run it to verify it fails**

Run: `cd kit && swift test --filter WordingTests 2>&1 | grep -E "error:" | head -2`
Expected: `cannot find 'Wording' in scope`.

- [ ] **Step 3: Implement**

```swift
import Foundation

/// Everything the reader is told, in one place, in the Mac's words
/// (app/Audiobookify: ConversionModel, ConversionJob, ChapterActions, BookReadyView).
public enum OutputChoice: String, CaseIterable, Sendable {
    case separateChapters, singleFile

    public var label: String {
        switch self {
        case .separateChapters: return "One file per chapter"
        case .singleFile: return "Join into one file"
        }
    }

    public var explanation: String {
        switch self {
        case .separateChapters: return "One audio file for each chapter you chose. Works on any phone or music player."
        case .singleFile: return "Everything you chose in one file that remembers your place."
        }
    }

    public var isSingleFile: Bool { self == .singleFile }
}

public enum Wording {
    // Library
    public static let libraryTitle = "Audiobooks"
    public static let makeAnAudiobook = "Make an audiobook"
    public static let makingNow = "Making now"
    public static let waitingSection = "Waiting"
    public static let myAudiobooks = "My audiobooks"
    public static let nothingYet = "Nothing here yet."
    public static let nothingYetHint = "Tap Make an audiobook and choose a book from Files."
    public static let stop = "Stop"
    public static let clear = "Clear"
    public static let justFinished = "Just finished"

    // First run
    public static let gettingSlovakVoice = "Getting the Slovak voice ready"
    public static let gettingVoice = "Getting the voice ready"
    public static let tryAgain = "Try again"
    public static let allRight = "All right"

    // Confirm
    public static let whatToRead = "What to read"
    public static let allChapters = "All"
    public static let none = "None"
    public static let bookIsIn = "This book is in"
    public static let changeIfWrong = "Change this if it doesn't sound right."
    public static let readingSpeed = "Reading speed"
    public static let saveAs = "Save as"
    public static let makeTheAudiobook = "Make the audiobook"
    public static let chooseDifferentBook = "Choose a different book"
    public static let openingTheBook = "Opening the book"

    // Jobs
    public static let starting = "Starting"
    public static let readyToListen = "Ready to listen to"
    public static let stopped = "Stopped"

    // Player
    public static let play = "Play"
    public static let playFromStart = "Play from the start"
    public static let pause = "Pause"
    public static let resume = "Continue"
    public static let previous = "Previous chapter"
    public static let next = "Next chapter"
    public static let nowPlaying = "Now playing"
    public static let whereYouAre = "Where you are in this chapter"

    public static func speed(_ preset: SpeedPreset) -> String {
        switch preset {
        case .slower: return "Slower"
        case .normal: return "Normal"
        case .faster: return "Faster"
        }
    }

    public static func language(_ code: String) -> String { code == Language.slovak ? "Slovak" : "English" }

    /// The point is that it has not started; a position tells her how long.
    public static func waiting(position: Int) -> String {
        switch position {
        case ..<1: return "Waiting"
        case 1: return "Next to be made"
        case 2: return "Waiting — 2nd in line"
        case 3: return "Waiting — 3rd in line"
        default: return "Waiting — \(position)th in line"
        }
    }

    /// "18 MB of 63 MB": how big the job is, not just how far along.
    public static func downloadDetail(done: Int64, total: Int64?) -> String {
        guard let total, total > 0 else { return "This happens once. It can be used offline afterwards." }
        return "\(megabytes(done)) of \(megabytes(total))"
    }

    public static func chaptersChosen(_ chosen: Int, of total: Int) -> String {
        guard chosen == total else { return "\(chosen) of \(total)" }
        return total == 1 ? "All" : "All \(total)"
    }

    public static func progress(message: String, secondsRemaining: Double?) -> String {
        guard let secondsRemaining else { return message }
        return "\(message) · \(Estimate.humanise(secondsRemaining))"
    }

    private static func megabytes(_ bytes: Int64) -> String { String(format: "%.0f MB", Double(bytes) / 1_000_000) }

    /// Every fixed string, for the no-jargon test.
    public static let all = [libraryTitle, makeAnAudiobook, makingNow, waitingSection, myAudiobooks, nothingYet,
                             nothingYetHint, stop, clear, justFinished, gettingSlovakVoice, gettingVoice, tryAgain,
                             allRight, whatToRead, allChapters, none, bookIsIn, changeIfWrong, readingSpeed, saveAs,
                             makeTheAudiobook, chooseDifferentBook, openingTheBook, starting, readyToListen, stopped,
                             play, playFromStart, pause, resume, previous, next, nowPlaying, whereYouAre]
}
```

- [ ] **Step 4: Run it to verify it passes**

Run: `cd kit && swift test --filter WordingTests 2>&1 | grep -E "Executed|error:" | tail -1`
Expected: `Executed 3 tests, with 0 failures`.

- [ ] **Step 5: Commit**

```bash
git add kit/Sources/AudiobookifyKit/Wording kit/Tests/AudiobookifyKitTests/WordingTests.swift
git commit -m "feat(kit): the Mac's wording for the iPhone, with the no-jargon rule"
```

---

### Task 4: Resume position and the book key

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Listening/ResumePosition.swift`
- Test: `kit/Tests/AudiobookifyKitTests/ResumePositionTests.swift`

**Interfaces:**
- Consumes: `LibraryBook`, `PlaybackQueue` (Tasks 1–2).
- Produces:
  - `public enum ListeningKey { static func book(stableID: String, folderName: String) -> String; static func book(_ book: LibraryBook) -> String }`, matching the Mac's `ListeningKey.book` byte for byte.
  - `public struct ResumePosition: Codable, Equatable, Sendable { file: String; seconds: Double; at: Double; func merged(with:) -> ResumePosition }`. The later `at` wins; on a tie, the larger `seconds` wins.
  - `public enum ResumePolicy { static let rewind = 2.0; static let minimumListened = 5.0; static func shouldRemember(chapterIndex: Int, elapsedInChapter: Double) -> Bool; static func start(for position: ResumePosition, in queue: PlaybackQueue, folder: URL) -> (index: Int, seconds: Double) }`
  - `public protocol PositionStore: AnyObject { func position(for key: String) -> ResumePosition?; func save(_ position: ResumePosition?, for key: String) }`, and `public final class DefaultsPositionStore: PositionStore`, which stores JSON in `UserDefaults` under `"position." + key`.

- [ ] **Step 1: Write the failing tests**

```swift
import XCTest
@testable import AudiobookifyKit

final class ResumePositionTests: XCTestCase {
    let folder = URL(fileURLWithPath: "/tmp/Kniha")
    var chapters: PlaybackQueue {
        PlaybackQueue(marks: (1...3).map { .init(file: folder.appendingPathComponent("0\($0) K.m4a"), start: 0, title: "K\($0)") },
                      current: 0)
    }
    var joined: PlaybackQueue {
        PlaybackQueue(marks: [0.0, 300, 900].map { .init(file: folder.appendingPathComponent("Kniha.m4b"), start: $0, title: "K") },
                      current: 0)
    }

    func testTheKeyIsTheMacsKey() {
        // Computed with Python: "book:" + sha256(NFC(identity))[:16].hex()
        XCTAssertEqual(ListeningKey.book(stableID: "66bd1f71168c42228e69bcd83c259edc", folderName: "x"),
                       "book:32fcd9de1b9f09ebf699e21f9c7bff83")
        XCTAssertEqual(ListeningKey.book(stableID: "", folderName: "Povesti (2)"), "book:7cbb774d31e3fb951997a474378d0ed7")
    }

    func testAPlaceIsRememberedOnceShesReallyListening() {
        XCTAssertFalse(ResumePolicy.shouldRemember(chapterIndex: 0, elapsedInChapter: 4))
        XCTAssertTrue(ResumePolicy.shouldRemember(chapterIndex: 0, elapsedInChapter: 6))
        XCTAssertTrue(ResumePolicy.shouldRemember(chapterIndex: 2, elapsedInChapter: 0))
    }

    func testContinuingStartsALittleBeforeWhereSheStopped() {
        let place = ResumePosition(file: "02 K.m4a", seconds: 40, at: 1)
        let start = ResumePolicy.start(for: place, in: chapters, folder: folder)
        XCTAssertEqual(start.index, 1); XCTAssertEqual(start.seconds, 38)
        let early = ResumePolicy.start(for: ResumePosition(file: "02 K.m4a", seconds: 1, at: 1), in: chapters, folder: folder)
        XCTAssertEqual(early.seconds, 0)
    }

    func testInAJoinedFileThePlaceFindsItsChapter() {
        let start = ResumePolicy.start(for: ResumePosition(file: "Kniha.m4b", seconds: 450, at: 1), in: joined, folder: folder)
        XCTAssertEqual(start.index, 1); XCTAssertEqual(start.seconds, 448)
        let atMark = ResumePolicy.start(for: ResumePosition(file: "Kniha.m4b", seconds: 301, at: 1), in: joined, folder: folder)
        XCTAssertEqual(atMark.index, 1); XCTAssertEqual(atMark.seconds, 300)
    }

    func testAPlaceInAChapterThatIsGoneStartsTheBookAgain() {
        let start = ResumePolicy.start(for: ResumePosition(file: "09 Gone.m4a", seconds: 99, at: 1), in: chapters, folder: folder)
        XCTAssertEqual(start.index, 0); XCTAssertEqual(start.seconds, 0)
    }

    func testTheLaterPlaceWins() {
        let a = ResumePosition(file: "01 K.m4a", seconds: 10, at: 5), b = ResumePosition(file: "02 K.m4a", seconds: 3, at: 9)
        XCTAssertEqual(a.merged(with: b), b); XCTAssertEqual(b.merged(with: a), b)
    }

    func testPlacesAreKeptPerBook() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let store = DefaultsPositionStore(defaults: defaults)
        store.save(ResumePosition(file: "01 K.m4a", seconds: 12, at: 1), for: "book:a")
        XCTAssertEqual(store.position(for: "book:a")?.seconds, 12)
        XCTAssertNil(store.position(for: "book:b"))
        store.save(nil, for: "book:a")
        XCTAssertNil(store.position(for: "book:a"))
    }
}
```

- [ ] **Step 2: Run them to verify they fail**

Run: `cd kit && swift test --filter ResumePositionTests 2>&1 | grep -E "error:" | head -2`
Expected: `cannot find 'ListeningKey' in scope`.

- [ ] **Step 3: Implement**

```swift
import CryptoKit
import Foundation

/// How a book is known across devices: by the id stamped into it, or by its
/// folder for a book made before ids. Hashed, because iCloud keys are at most
/// 64 bytes. Byte for byte the Mac's ListeningKey.
public enum ListeningKey {
    public static func book(stableID: String, folderName: String) -> String {
        let identity = stableID.isEmpty ? "folder:" + folderName : "id:" + stableID
        let digest = SHA256.hash(data: Data(identity.precomposedStringWithCanonicalMapping.utf8))
        return "book:" + digest.prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    public static func book(_ book: LibraryBook) -> String {
        Self.book(stableID: book.stableID, folderName: book.folder.lastPathComponent)
    }
}

/// Where she stopped in one book: a file, a time in it, and when.
public struct ResumePosition: Codable, Equatable, Sendable {
    public let file: String
    public let seconds: Double
    public let at: Double

    public init(file: String, seconds: Double, at: Double) { (self.file, self.seconds, self.at) = (file, seconds, at) }

    /// The later place wins; at the same moment, the further one.
    public func merged(with other: ResumePosition) -> ResumePosition {
        if other.at != at { return other.at > at ? other : self }
        return other.seconds > seconds ? other : self
    }
}

public enum ResumePolicy {
    /// A few seconds back, so the sentence she stopped in starts again.
    public static let rewind = 2.0
    /// Opening a book and closing it again is not a place worth remembering.
    public static let minimumListened = 5.0

    public static func shouldRemember(chapterIndex: Int, elapsedInChapter: Double) -> Bool {
        chapterIndex > 0 || elapsedInChapter >= minimumListened
    }

    /// Which chapter to start in and where. A place whose file is gone means the
    /// book was made again or changed: start it from the beginning.
    public static func start(for position: ResumePosition, in queue: PlaybackQueue, folder: URL)
        -> (index: Int, seconds: Double) {
        let file = folder.appendingPathComponent(position.file)
        guard let index = queue.mark(in: file, at: position.seconds) else { return (0, 0) }
        let start = queue.marks[index].start
        return (index, max(start, position.seconds - rewind))
    }
}

public protocol PositionStore: AnyObject {
    func position(for key: String) -> ResumePosition?
    func save(_ position: ResumePosition?, for key: String)
}

/// On this device only. Milestone 4 mirrors it to iCloud with the same keys.
public final class DefaultsPositionStore: PositionStore {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func position(for key: String) -> ResumePosition? {
        defaults.data(forKey: "position." + key).flatMap { try? JSONDecoder().decode(ResumePosition.self, from: $0) }
    }

    public func save(_ position: ResumePosition?, for key: String) {
        guard let position, let data = try? JSONEncoder().encode(position) else {
            defaults.removeObject(forKey: "position." + key)
            return
        }
        defaults.set(data, forKey: "position." + key)
    }
}
```

- [ ] **Step 4: Run them to verify they pass**

Run: `cd kit && swift test --filter ResumePositionTests 2>&1 | grep -E "Executed|error:" | tail -1`
Expected: `Executed 7 tests, with 0 failures`.

- [ ] **Step 5: Commit**

```bash
git add kit/Sources/AudiobookifyKit/Listening kit/Tests/AudiobookifyKitTests/ResumePositionTests.swift
git commit -m "feat(kit): where she stopped, per book, keyed as the Mac keys books"
```

---

### Task 5: Voice download with byte progress

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Voice/VoiceInstaller.swift`
- Test: `kit/Tests/AudiobookifyKitTests/VoiceInstallerTests.swift`

**Interfaces:**
- Consumes: `Voices.forLanguage`, `Voices.modelURL(language:in:)`, `ConversionError.voiceMissing` (M2).
- Produces:
  - `public enum VoiceCatalogue { static func urls(for name: String) throws -> [(file: String, url: URL)] }`, model first, exactly Piper's `URL_FORMAT`.
  - `public final class VoiceInstaller: Sendable { public init(directory: URL, session: URLSession = .shared); public func isInstalled(language: String) -> Bool; public func install(language: String, progress: @escaping @Sendable (Int64, Int64?) -> Void) async throws }`. It throws `ConversionError.voiceMissing` on any network or file failure, and `CancellationError` when cancelled.

- [ ] **Step 1: Write the failing tests**

```swift
import XCTest
@testable import AudiobookifyKit

/// Serves canned bytes for the voice URLs, or fails, without the network.
final class FakeVoiceServer: URLProtocol {
    nonisolated(unsafe) static var bodies: [String: Data] = [:]
    nonisolated(unsafe) static var cutAfter: Int?
    nonisolated(unsafe) static var requested: [URL] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let url = request.url!
        Self.requested.append(url)
        guard let body = Self.bodies[url.lastPathComponent] else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return
        }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil,
                                       headerFields: ["Content-Length": "\(body.count)"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        let sent = Self.cutAfter.map { body.prefix($0) } ?? body
        client?.urlProtocol(self, didLoad: Data(sent))
        if Self.cutAfter != nil { client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost)) }
        else { client?.urlProtocolDidFinishLoading(self) }
    }
    override func stopLoading() {}
}

final class VoiceInstallerTests: XCTestCase {
    private var directory: URL!
    private var installer: VoiceInstaller!

    override func setUp() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FakeVoiceServer.self]
        installer = VoiceInstaller(directory: directory, session: URLSession(configuration: config))
        FakeVoiceServer.bodies = ["sk_SK-lili-medium.onnx": Data(repeating: 7, count: 700_000),
                                  "sk_SK-lili-medium.onnx.json": Data("{}".utf8)]
        FakeVoiceServer.cutAfter = nil
        FakeVoiceServer.requested = []
    }
    override func tearDown() { try? FileManager.default.removeItem(at: directory) }

    func testTheURLsArePipersModelFirst() throws {
        XCTAssertEqual(try VoiceCatalogue.urls(for: "sk_SK-lili-medium").map(\.url.absoluteString), [
            "https://huggingface.co/rhasspy/piper-voices/resolve/main/sk/sk_SK/lili/medium/sk_SK-lili-medium.onnx?download=true",
            "https://huggingface.co/rhasspy/piper-voices/resolve/main/sk/sk_SK/lili/medium/sk_SK-lili-medium.onnx.json?download=true",
        ])
    }

    func testAVoiceIsInstalledWithItsProgress() async throws {
        let seen = Seen()
        try await installer.install(language: "sk") { done, total in seen.add(done, total) }
        XCTAssertTrue(installer.isInstalled(language: "sk"))
        XCTAssertEqual(seen.last?.0, 700_000)
        XCTAssertEqual(seen.last?.1, 700_000)
        XCTAssertEqual(seen.values.map(\.0), seen.values.map(\.0).sorted())
        XCTAssertNoThrow(try Voices.modelURL(language: "sk", in: directory))
    }

    func testACutDownloadLeavesNothingInstalled() async throws {
        FakeVoiceServer.cutAfter = 300_000
        do { try await installer.install(language: "sk") { _, _ in }; XCTFail("expected an error") }
        catch { XCTAssertEqual(error as? ConversionError, .voiceMissing) }
        XCTAssertFalse(installer.isInstalled(language: "sk"))
        let left = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        XCTAssertEqual(left, [])
    }

    func testNoConnectionIsAPlainError() async throws {
        FakeVoiceServer.bodies = [:]
        do { try await installer.install(language: "sk") { _, _ in }; XCTFail("expected an error") }
        catch { XCTAssertEqual(error as? ConversionError, .voiceMissing) }
    }

    func testAnInstalledVoiceIsNotFetchedAgain() async throws {
        try await installer.install(language: "sk") { _, _ in }
        FakeVoiceServer.requested = []
        try await installer.install(language: "sk") { _, _ in }
        XCTAssertEqual(FakeVoiceServer.requested, [])
    }
}

private final class Seen: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var values: [(Int64, Int64?)] = []
    var last: (Int64, Int64?)? { lock.withLock { values.last } }
    func add(_ done: Int64, _ total: Int64?) { lock.withLock { values.append((done, total)) } }
}
```

- [ ] **Step 2: Run them to verify they fail**

Run: `cd kit && swift test --filter VoiceInstallerTests 2>&1 | grep -E "error:" | head -2`
Expected: `cannot find 'VoiceInstaller' in scope`.

- [ ] **Step 3: Implement**

```swift
import Foundation

/// Where Piper publishes its voices (piper.download_voices.URL_FORMAT).
public enum VoiceCatalogue {
    private static let base = "https://huggingface.co/rhasspy/piper-voices/resolve/main"

    public static func urls(for name: String) throws -> [(file: String, url: URL)] {
        // lang_family _ lang_region - voice_name - voice_quality
        let parts = name.split(separator: "-", maxSplits: 2).map(String.init)
        let language = parts.first?.split(separator: "_").map(String.init) ?? []
        guard parts.count == 3, language.count == 2 else { throw ConversionError.voiceMissing }
        let folder = "\(base)/\(language[0])/\(parts[0])/\(parts[1])/\(parts[2])"
        return [".onnx", ".onnx.json"].map { ext in
            ("\(name)\(ext)", URL(string: "\(folder)/\(name)\(ext)?download=true")!)
        }
    }
}

/// Fetches a voice once, ahead of time, so converting never needs the network.
/// Each file is written as `.part` and renamed only when complete, so a cut
/// download is never mistaken for an installed voice (voices.py).
public final class VoiceInstaller: Sendable {
    private static let chunk = 256 * 1024
    private let directory: URL
    private let session: URLSession

    public init(directory: URL, session: URLSession = .shared) {
        self.directory = directory
        self.session = session
    }

    public func isInstalled(language: String) -> Bool {
        (try? Voices.modelURL(language: language, in: directory)) != nil
    }

    public func install(language: String, progress: @escaping @Sendable (Int64, Int64?) -> Void) async throws {
        guard !isInstalled(language: language) else { return }
        let name = Voices.forLanguage[language] ?? Voices.forLanguage[Language.fallback]!
        let files = try VoiceCatalogue.urls(for: name)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            // Sequential on purpose: the model first, so the bar tracks the bytes that matter.
            for (index, file) in files.enumerated() {
                try await download(file.url, to: directory.appendingPathComponent(file.file),
                                   progress: index == 0 ? progress : nil)
            }
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var folder = directory
            try? folder.setResourceValues(values)
        } catch is CancellationError {
            removePartial(files)
            throw CancellationError()
        } catch {
            removePartial(files)
            throw ConversionError.voiceMissing
        }
        guard isInstalled(language: language) else { removePartial(files); throw ConversionError.voiceMissing }
    }

    private func download(_ url: URL, to target: URL, progress: (@Sendable (Int64, Int64?) -> Void)?) async throws {
        let partial = target.appendingPathExtension("part")
        let (bytes, response) = try await session.bytes(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let total = response.expectedContentLength > 0 ? response.expectedContentLength : nil
        FileManager.default.createFile(atPath: partial.path, contents: nil)
        let handle = try FileHandle(forWritingTo: partial)
        defer { try? handle.close() }
        var buffer = Data(capacity: Self.chunk)
        var done: Int64 = 0
        // Byte by byte from the stream, flushed in chunks so the bar moves several times a second.
        for try await byte in bytes {
            buffer.append(byte)
            if buffer.count == Self.chunk {
                try handle.write(contentsOf: buffer)
                done += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                progress?(done, total)
            }
        }
        try handle.write(contentsOf: buffer)
        done += Int64(buffer.count)
        if let total, done != total { throw URLError(.networkConnectionLost) }
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: partial, to: target)
        progress?(done, total ?? done)
    }

    private func removePartial(_ files: [(file: String, url: URL)]) {
        files.forEach {
            let target = directory.appendingPathComponent($0.file)
            try? FileManager.default.removeItem(at: target.appendingPathExtension("part"))
            try? FileManager.default.removeItem(at: target)
        }
        if (try? FileManager.default.contentsOfDirectory(atPath: directory.path))?.isEmpty == true {
            try? FileManager.default.removeItem(at: directory)
        }
    }
}
```

If `testACutDownloadLeavesNothingInstalled` sees an empty directory listing rather than no directory, that is the same outcome: the test compares against `[]` either way.

- [ ] **Step 4: Run them to verify they pass**

Run: `cd kit && swift test --filter VoiceInstallerTests 2>&1 | grep -E "Executed|error:" | tail -1`
Expected: `Executed 5 tests, with 0 failures`.

- [ ] **Step 5: Commit**

```bash
git add kit/Sources/AudiobookifyKit/Voice/VoiceInstaller.swift kit/Tests/AudiobookifyKitTests/VoiceInstallerTests.swift
git commit -m "feat(kit): fetch a voice once, with byte progress, never half-installed"
```

---

### Task 6: One conversion at a time (the queue)

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Conversion/ConversionQueue.swift`
- Test: `kit/Tests/AudiobookifyKitTests/ConversionQueueTests.swift`

**Interfaces:**
- Consumes: `ConversionRequest`, `ConversionProgress`, `ConvertedBook`, `PlainError`, `ConversionError` (M2); `Wording.waiting`, `Wording.progress`, `Wording.readyToListen`, `Wording.stopped`, `Wording.starting` (Task 3).
- Produces:

```swift
@MainActor @Observable public final class ConversionQueue {
    public typealias Run = (ConversionRequest, @escaping @Sendable (ConversionProgress) -> Void) async throws -> ConvertedBook
    public struct Job: Identifiable, Equatable { public let id: UUID; public let title: String; public internal(set) var state: State }
    public enum State: Equatable { case waiting, converting(ConversionProgress?), done(URL), failed(message: String, suggestion: String), stopped }
    public private(set) var jobs: [Job]
    public var onFinished: ((ConvertedBook) -> Void)?
    public init(run: @escaping Run)
    @discardableResult public func add(_ request: ConversionRequest) -> UUID
    public func stop(_ id: UUID)
    public func clearFinished()
    public var isConverting: Bool { get }
    public var making: [Job] { get }      // converting
    public var waiting: [Job] { get }     // in order
    public var finished: [Job] { get }    // done, failed, stopped
    public func status(of job: Job) -> String
}
```

- [ ] **Step 1: Write the failing tests**

```swift
import XCTest
@testable import AudiobookifyKit

/// A conversion that runs until the test lets it finish.
@MainActor
private final class Gate {
    private var waiters: [String: CheckedContinuation<Void, Error>] = [:]
    private(set) var started: [String] = []
    var progressFor: [String: @Sendable (ConversionProgress) -> Void] = [:]

    func run(_ request: ConversionRequest, progress: @escaping @Sendable (ConversionProgress) -> Void) async throws -> ConvertedBook {
        let title = request.book.title
        started.append(title)
        progressFor[title] = progress
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { waiters[title] = $0 }
        } onCancel: {
            Task { @MainActor in self.waiters.removeValue(forKey: title)?.resume(throwing: CancellationError()) }
        }
        return ConvertedBook(folder: URL(fileURLWithPath: "/tmp/\(title)"), files: [],
                             manifest: Manifest.make(title: title, author: "A", language: "sk", kind: "chapters", chapters: []))
    }

    func finish(_ title: String) { waiters.removeValue(forKey: title)?.resume() }
    func fail(_ title: String, _ error: Error) { waiters.removeValue(forKey: title)?.resume(throwing: error) }
}

@MainActor
final class ConversionQueueTests: XCTestCase {
    private func request(_ title: String) -> ConversionRequest {
        ConversionRequest(book: Book(title: title, author: "A", chapters: [Chapter(title: "T", text: "Veta.")], language: "sk"),
                          chapters: nil, language: nil, speed: .normal, singleFile: false)
    }
    private func settle() async { for _ in 0..<20 { await Task.yield() } }

    func testASecondBookWaitsForTheFirst() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        queue.add(request("Prvá")); queue.add(request("Druhá")); queue.add(request("Tretia"))
        await settle()
        XCTAssertEqual(gate.started, ["Prvá"])
        XCTAssertEqual(queue.waiting.map { queue.status(of: $0) }, ["Next to be made", "Waiting — 2nd in line"])
        gate.finish("Prvá"); await settle()
        XCTAssertEqual(gate.started, ["Prvá", "Druhá"])
        XCTAssertEqual(queue.finished.map { queue.status(of: $0) }, ["Ready to listen to"])
    }

    func testProgressIsShownOnTheRunningBook() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        queue.add(request("Prvá")); await settle()
        XCTAssertEqual(queue.status(of: queue.making[0]), "Starting")
        gate.progressFor["Prvá"]?(ConversionProgress(fraction: 0.5, secondsRemaining: 600, message: "Reading Úvod"))
        await settle()
        XCTAssertEqual(queue.status(of: queue.making[0]), "Reading Úvod · About 10 minutes left")
    }

    func testStoppingTheRunningBookStartsTheNext() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        let first = queue.add(request("Prvá")); queue.add(request("Druhá")); await settle()
        queue.stop(first); await settle()
        XCTAssertEqual(queue.jobs.first { $0.id == first }?.state, .stopped)
        XCTAssertEqual(gate.started, ["Prvá", "Druhá"])
    }

    func testStoppingAWaitingBookNeverStartsIt() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        queue.add(request("Prvá")); let second = queue.add(request("Druhá")); await settle()
        queue.stop(second); gate.finish("Prvá"); await settle()
        XCTAssertEqual(gate.started, ["Prvá"])
        XCTAssertEqual(queue.status(of: queue.jobs.first { $0.id == second }!), "Stopped")
    }

    func testAFailureIsShownInPlainWords() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        queue.add(request("Prvá")); await settle()
        gate.fail("Prvá", ConversionError.audioNotSaved); await settle()
        XCTAssertEqual(queue.finished.first?.state, .failed(message: "The audio couldn't be saved.",
            suggestion: "Make sure there's enough free space on the disk, then try again."))
    }

    func testAnUnplainFailureStillSaysSomethingPlain() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        queue.add(request("Prvá")); await settle()
        gate.fail("Prvá", URLError(.unknown)); await settle()
        XCTAssertEqual(queue.status(of: queue.finished[0]), ConversionError.unexpected.message)
    }

    func testFinishedBooksAreAnnouncedAndCanBeCleared() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        var announced: [String] = []
        queue.onFinished = { announced.append($0.manifest.title) }
        queue.add(request("Prvá")); await settle(); gate.finish("Prvá"); await settle()
        XCTAssertEqual(announced, ["Prvá"])
        queue.clearFinished()
        XCTAssertEqual(queue.jobs, [])
        XCTAssertFalse(queue.isConverting)
    }
}
```

- [ ] **Step 2: Run them to verify they fail**

Run: `cd kit && swift test --filter ConversionQueueTests 2>&1 | grep -E "error:" | head -2`
Expected: `cannot find 'ConversionQueue' in scope`.

- [ ] **Step 3: Implement**

```swift
import Foundation
import Observation

/// Books waiting to be made, made one at a time (spec: one conversion at a time
/// on the phone; the others are listed as waiting).
@MainActor
@Observable
public final class ConversionQueue {
    public typealias Run = (ConversionRequest, @escaping @Sendable (ConversionProgress) -> Void) async throws -> ConvertedBook

    public struct Job: Identifiable, Equatable {
        public let id: UUID
        public let title: String
        public internal(set) var state: State
    }

    public enum State: Equatable {
        case waiting, converting(ConversionProgress?), done(URL), failed(message: String, suggestion: String), stopped
    }

    public private(set) var jobs: [Job] = []
    public var onFinished: ((ConvertedBook) -> Void)?

    private let run: Run
    private var requests: [UUID: ConversionRequest] = [:]
    private var task: Task<Void, Never>?
    private var runningID: UUID?

    public init(run: @escaping Run) { self.run = run }

    @discardableResult
    public func add(_ request: ConversionRequest) -> UUID {
        let id = UUID()
        requests[id] = request
        jobs.append(Job(id: id, title: request.book.title, state: .waiting))
        startNext()
        return id
    }

    public func stop(_ id: UUID) {
        if id == runningID { task?.cancel(); return }
        guard let index = jobs.firstIndex(where: { $0.id == id }), jobs[index].state == .waiting else { return }
        jobs[index].state = .stopped
        requests[id] = nil
    }

    public func clearFinished() { jobs = jobs.filter { !Self.isFinished($0.state) } }

    public var isConverting: Bool { runningID != nil }
    public var making: [Job] { jobs.filter { if case .converting = $0.state { return true }; return false } }
    public var waiting: [Job] { jobs.filter { $0.state == .waiting } }
    public var finished: [Job] { jobs.filter { Self.isFinished($0.state) } }

    public func status(of job: Job) -> String {
        switch job.state {
        case .waiting: return Wording.waiting(position: (waiting.firstIndex(of: job) ?? 0) + 1)
        case .converting(let progress?): return Wording.progress(message: progress.message, secondsRemaining: progress.secondsRemaining)
        case .converting(nil): return Wording.starting
        case .done: return Wording.readyToListen
        case .failed(let message, _): return message
        case .stopped: return Wording.stopped
        }
    }

    private func startNext() {
        guard runningID == nil, let job = waiting.first, let request = requests[job.id] else { return }
        runningID = job.id
        update(job.id, .converting(nil))
        task = Task { [weak self] in
            guard let self else { return }
            let id = job.id
            do {
                let book = try await run(request) { progress in
                    Task { @MainActor [weak self] in
                        // A late report must not reopen a book that has finished.
                        guard self?.runningID == id else { return }
                        self?.update(id, .converting(progress))
                    }
                }
                update(id, .done(book.folder))
                onFinished?(book)
            } catch is CancellationError {
                update(id, .stopped)
            } catch let error as PlainError {
                update(id, .failed(message: error.message, suggestion: error.suggestion))
            } catch {
                update(id, .failed(message: ConversionError.unexpected.message, suggestion: ConversionError.unexpected.suggestion))
            }
            requests[id] = nil
            runningID = nil
            startNext()
        }
    }

    private func update(_ id: UUID, _ state: State) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        jobs[index].state = state
    }

    private static func isFinished(_ state: State) -> Bool {
        switch state {
        case .done, .failed, .stopped: return true
        case .waiting, .converting: return false
        }
    }
}
```

`ConversionProgress` must be `Equatable` (it is, M2). `State.converting(ConversionProgress?)` relies on that.

- [ ] **Step 4: Run them to verify they pass**

Run: `cd kit && swift test --filter ConversionQueueTests 2>&1 | grep -E "Executed|error:" | tail -1`
Expected: `Executed 7 tests, with 0 failures`.

- [ ] **Step 5: Commit**

```bash
git add kit/Sources/AudiobookifyKit/Conversion/ConversionQueue.swift kit/Tests/AudiobookifyKitTests/ConversionQueueTests.swift
git commit -m "feat(kit): books made one at a time, the rest waiting in line"
```

---

### Task 7: The iPhone app project, and first run (getting the voice)

**Files:**
- Create: `ios/Audiobookify/project.yml`, `ios/Audiobookify/Sources/Info.plist` (generated by XcodeGen from `info.properties`)
- Create: `ios/Audiobookify/Sources/AudiobookifyApp.swift`, `Sources/AppModel.swift`, `Sources/AppPaths.swift`, `Sources/Views/SetupView.swift`, `Sources/Views/RootView.swift`
- Test: `ios/Audiobookify/Tests/AppModelSetupTests.swift`

**Interfaces:**
- Consumes: `VoiceInstaller` (Task 5), `ConversionQueue` (Task 6), `Wording` (Task 3), `WithLaunchAnimation` (`ios/Shared/LaunchView.swift`).
- Produces:
  - `struct AppPaths { let library, working, inbox, voices: URL; static func standard() -> AppPaths; static func temporary() -> AppPaths /* tests */ }`
  - `protocol VoiceInstalling: Sendable { func isInstalled(language: String) -> Bool; func install(language: String, progress: @escaping @Sendable (Int64, Int64?) -> Void) async throws }`, with `extension VoiceInstaller: VoiceInstalling {}`
  - `enum SetupState: Equatable { case checking, downloading(done: Int64, total: Int64?), failed(message: String, suggestion: String), ready }`
  - `@MainActor @Observable final class AppModel { var setup: SetupState; func prepare() async; init(paths:, installer:, run: ConversionQueue.Run?) }`. Later tasks extend it.

- [ ] **Step 1: Write `project.yml`**

```yaml
name: Audiobookify
options:
  deploymentTarget: { iOS: "26.0" }
packages:
  AudiobookifyKit: { path: ../../kit }
targets:
  Audiobookify:
    type: application
    platform: iOS
    sources:
      - Sources
      - ../Shared
    dependencies: [{ package: AudiobookifyKit }]
    info:
      path: Sources/Info.plist
      properties:
        CFBundleDisplayName: Audiobookify
        UILaunchScreen:
          UIColorName: LaunchBackground
          UIImageName: LaunchMark
          UIImageRespectsSafeAreaInsets: false
        UIBackgroundModes: [audio]
        # The library is the app's Documents, shown in Files as On My iPhone › Audiobookify.
        UIFileSharingEnabled: true
        LSSupportsOpeningDocumentsInPlace: true
        ITSAppUsesNonExemptEncryption: false
        CFBundleDocumentTypes:
          - CFBundleTypeName: Book
            LSHandlerRank: Alternate
            LSItemContentTypes: [org.idpf.epub-container, com.adobe.pdf, net.daringfireball.markdown]
        UTImportedTypeDeclarations:
          - UTTypeIdentifier: net.daringfireball.markdown
            UTTypeDescription: Markdown
            UTTypeConformsTo: [public.plain-text]
            UTTypeTagSpecification: { public.filename-extension: [md, markdown] }
    settings:
      PRODUCT_BUNDLE_IDENTIFIER: com.marcomruz.audiobookify
      SWIFT_VERSION: "5.0"
      ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon
      CODE_SIGN_STYLE: Automatic
      # espeak-ng is built for Apple silicon simulators only.
      "EXCLUDED_ARCHS[sdk=iphonesimulator*]": x86_64
  AudiobookifyTests:
    type: bundle.unit-test
    platform: iOS
    sources: [Tests]
    dependencies: [{ target: Audiobookify }, { package: AudiobookifyKit }]
    settings:
      SWIFT_VERSION: "5.0"
      "EXCLUDED_ARCHS[sdk=iphonesimulator*]": x86_64
schemes:
  Audiobookify:
    build: { targets: { Audiobookify: all, AudiobookifyTests: [test] } }
    test: { targets: [AudiobookifyTests] }
```

- [ ] **Step 2: Write the failing test**

`ios/Audiobookify/Tests/AppModelSetupTests.swift`:

```swift
import AudiobookifyKit
import XCTest
@testable import Audiobookify

final class FakeInstaller: VoiceInstalling, @unchecked Sendable {
    var installed: Set<String> = []
    var failWith: Error?
    var installs: [String] = []
    func isInstalled(language: String) -> Bool { installed.contains(language) }
    func install(language: String, progress: @escaping @Sendable (Int64, Int64?) -> Void) async throws {
        installs.append(language)
        progress(18_000_000, 63_000_000)
        if let failWith { throw failWith }
        installed.insert(language)
    }
}

@MainActor
final class AppModelSetupTests: XCTestCase {
    func testFirstRunFetchesTheSlovakVoice() async {
        let installer = FakeInstaller()
        let model = AppModel(paths: .temporary(), installer: installer)
        await model.prepare()
        XCTAssertEqual(installer.installs, ["sk"])
        XCTAssertEqual(model.setup, .ready)
    }

    func testAnInstalledVoiceMeansStraightIn() async {
        let installer = FakeInstaller(); installer.installed = ["sk"]
        let model = AppModel(paths: .temporary(), installer: installer)
        await model.prepare()
        XCTAssertEqual(installer.installs, [])
        XCTAssertEqual(model.setup, .ready)
    }

    func testNoConnectionOnFirstRunSaysSoAndCanTryAgain() async {
        let installer = FakeInstaller(); installer.failWith = ConversionError.voiceMissing
        let model = AppModel(paths: .temporary(), installer: installer)
        await model.prepare()
        XCTAssertEqual(model.setup, .failed(message: ConversionError.voiceMissing.message,
                                            suggestion: ConversionError.voiceMissing.suggestion))
        installer.failWith = nil
        await model.prepare()
        XCTAssertEqual(model.setup, .ready)
    }
}
```

- [ ] **Step 3: Generate the project and run the test to verify it fails**

Run: `cd ios/Audiobookify && xcodegen generate && xcodebuild test -project Audiobookify.xcodeproj -scheme Audiobookify -destination 'platform=iOS Simulator,name=iPhone 17e' 2>&1 | grep -E "error:|Test Suite.*(passed|failed)" | head -5`
Expected: build failure, `cannot find 'AppModel' in scope` (or `AppPaths`).

- [ ] **Step 4: Implement**

`AppPaths.swift`:

```swift
import Foundation

/// Where things live on the phone.
struct AppPaths {
    /// Finished audiobooks. Files shows this as On My iPhone › Audiobookify.
    let library: URL
    /// Conversions in progress: same disk as the library, never shown in Files.
    let working: URL
    /// Private copies of books opened from Files or another app.
    let inbox: URL
    let voices: URL

    static func standard() -> AppPaths {
        let fm = FileManager.default
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return AppPaths(library: fm.urls(for: .documentDirectory, in: .userDomainMask)[0],
                        working: support.appendingPathComponent("Working"),
                        inbox: fm.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Inbox"),
                        voices: support.appendingPathComponent("voices"))
    }

    static func temporary() -> AppPaths {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return AppPaths(library: root.appendingPathComponent("Library"), working: root.appendingPathComponent("Working"),
                        inbox: root.appendingPathComponent("Inbox"), voices: root.appendingPathComponent("voices"))
    }
}
```

`AppModel.swift`:

```swift
import AudiobookifyKit
import Foundation
import Observation

protocol VoiceInstalling: Sendable {
    func isInstalled(language: String) -> Bool
    func install(language: String, progress: @escaping @Sendable (Int64, Int64?) -> Void) async throws
}

extension VoiceInstaller: VoiceInstalling {}

enum SetupState: Equatable {
    case checking, downloading(done: Int64, total: Int64?), failed(message: String, suggestion: String), ready
}

/// Everything the screens show, and everything they can ask for.
@MainActor
@Observable
final class AppModel {
    private(set) var setup: SetupState = .checking
    let paths: AppPaths
    let installer: VoiceInstalling
    let queue: ConversionQueue

    init(paths: AppPaths, installer: VoiceInstalling, run: ConversionQueue.Run? = nil) {
        self.paths = paths
        self.installer = installer
        let narrator = Converter.onDeviceNarrator(voices: paths.voices)
        queue = ConversionQueue(run: run ?? { request, progress in
            try await Converter(library: paths.library, workingRoot: paths.working, narrator: narrator)
                .convert(request, progress: progress)
        })
    }

    /// First run: the Slovak voice, with its megabytes. Afterwards: straight in.
    func prepare() async {
        guard !installer.isInstalled(language: Language.slovak) else { setup = .ready; return }
        setup = .downloading(done: 0, total: nil)
        do {
            try await installer.install(language: Language.slovak) { done, total in
                Task { @MainActor [weak self] in
                    guard case .downloading = self?.setup else { return }
                    self?.setup = .downloading(done: done, total: total)
                }
            }
            setup = .ready
        } catch let error as PlainError {
            setup = .failed(message: error.message, suggestion: error.suggestion)
        } catch {
            setup = .failed(message: ConversionError.voiceMissing.message, suggestion: ConversionError.voiceMissing.suggestion)
        }
    }
}
```

`SetupView.swift`:

```swift
import AudiobookifyKit
import SwiftUI

struct SetupView: View {
    let state: SetupState
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "waveform").font(.system(size: 56)).foregroundStyle(.tint)
            switch state {
            case .checking, .ready:
                ProgressView()
            case .downloading(let done, let total):
                Text(Wording.gettingSlovakVoice).font(.title2.weight(.semibold)).multilineTextAlignment(.center)
                if let total, total > 0 {
                    ProgressView(value: Double(done), total: Double(total)).padding(.horizontal, 40)
                } else {
                    ProgressView()
                }
                Text(Wording.downloadDetail(done: done, total: total)).foregroundStyle(.secondary)
            case .failed(let message, let suggestion):
                Text(message).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
                Text(suggestion).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button(Wording.tryAgain, action: onRetry).buttonStyle(.borderedProminent).controlSize(.large)
            }
            Spacer()
        }
        .padding(24)
    }
}
```

`RootView.swift` (the library comes in Task 9):

```swift
import SwiftUI

struct RootView: View {
    @Bindable var model: AppModel

    var body: some View {
        Group {
            if model.setup == .ready {
                Text("")   // replaced by LibraryView in Task 9
            } else {
                SetupView(state: model.setup) { Task { await model.prepare() } }
            }
        }
        .task { await model.prepare() }
    }
}
```

`Text("")` is a one-task stand-in that Task 9 replaces. Task 9's commit must not contain it; its test `testTheAppOpensOnTheLibrary` fails while it is there.

`AudiobookifyApp.swift`:

```swift
import AudiobookifyKit
import SwiftUI

@main
struct AudiobookifyApp: App {
    @State private var model = AppModel(paths: .standard(), installer: VoiceInstaller(directory: AppPaths.standard().voices))

    var body: some Scene {
        WindowGroup {
            WithLaunchAnimation { RootView(model: model) }
        }
    }
}
```

- [ ] **Step 5: Run the tests to verify they pass**

Run: `cd ios/Audiobookify && xcodegen generate && xcodebuild test -project Audiobookify.xcodeproj -scheme Audiobookify -destination 'platform=iOS Simulator,name=iPhone 17e' 2>&1 | grep -E "error:|Executed|TEST (SUCCEEDED|FAILED)" | tail -3`
Expected: `Executed 3 tests, with 0 failures` and `** TEST SUCCEEDED **`.

Add `ios/Audiobookify/Audiobookify.xcodeproj` to `.gitignore`, as VoiceProbe's is (check `git check-ignore ios/VoiceProbe/VoiceProbe.xcodeproj`). If VoiceProbe's project is committed, commit this one the same way, and record which in the ledger.

- [ ] **Step 6: Commit**

```bash
git add ios/Audiobookify .gitignore
git commit -m "feat(ios): the iPhone app, and a first run that fetches the Slovak voice"
```

---

### Task 8: Opening a book and the four choices

**Files:**
- Create: `ios/Audiobookify/Sources/BookDraft.swift`, `Sources/Views/ConfirmView.swift`, `Sources/Views/ChapterPickerView.swift`
- Modify: `ios/Audiobookify/Sources/AppModel.swift` (open, draft, make)
- Test: `ios/Audiobookify/Tests/AppModelBookTests.swift`

**Interfaces:**
- Consumes: `Reader.read`, `Reader.suffixes`, `ReadingError` (M1); `ConversionRequest`, `SpeedPreset` (M2); `OutputChoice`, `Wording` (Task 3); `ConversionQueue.add` (Task 6); `VoiceInstalling` (Task 7).
- Produces:
  - In the kit: `ConversionRequest` gains `public var source: URL?`, a new last init parameter defaulting to `nil`, and the converter ignores it. It is the private copy the book was read from, so the app can remove that copy when the job ends. The kit also gains `ReadingError.unsupportedFile` (see Step 1).
  - `struct BookDraft: Equatable { let source: URL; let book: Book; var chosen: Set<Int>; var language: String; var speed: SpeedPreset; var output: OutputChoice; var canMake: Bool; func request() -> ConversionRequest }`
  - `struct Problem: Identifiable, Equatable { let id = UUID(); let message: String; let suggestion: String; init(_ error: Error) }`
  - `AppModel` gains:
    - `var draft: BookDraft?`, `var problem: Problem?`;
    - `var isOpening: Bool`, and `var voiceDownload: (done: Int64, total: Int64?)?` for a download in progress;
    - `func open(_ url: URL) async`, `func make() async`, `func discardDraft()`.

- [ ] **Step 1: Write the failing tests**

```swift
import AudiobookifyKit
import XCTest
@testable import Audiobookify

@MainActor
final class AppModelBookTests: XCTestCase {
    static let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../../fixtures/reading/books").standardized
    let markdown = fixtures.appendingPathComponent("ukazka.md")

    private func model(installed: Set<String> = ["sk", "en"]) -> (AppModel, FakeInstaller, Recorder) {
        let installer = FakeInstaller(); installer.installed = installed
        let recorder = Recorder()
        return (AppModel(paths: .temporary(), installer: installer, run: recorder.run), installer, recorder)
    }

    func testOpeningABookOffersItWithSensibleChoices() async {
        let (model, _, _) = model()
        await model.open(markdown)
        let draft = try! XCTUnwrap(model.draft)
        XCTAssertEqual(draft.chosen, Set(draft.book.chapters.indices))
        XCTAssertEqual(draft.language, "sk")
        XCTAssertEqual(draft.speed, .normal)
        XCTAssertEqual(draft.output, .separateChapters)
        XCTAssertTrue(draft.canMake)
        XCTAssertNotEqual(draft.source.deletingLastPathComponent(), markdown.deletingLastPathComponent(), "read from a private copy")
    }

    func testChoosingNoChaptersCannotMakeAnything() async {
        let (model, _, _) = model()
        await model.open(markdown)
        model.draft?.chosen = []
        XCTAssertFalse(model.draft!.canMake)
    }

    func testMakingQueuesExactlyTheChoices() async {
        let (model, _, recorder) = model()
        await model.open(markdown)
        model.draft?.chosen = [1]; model.draft?.speed = .slower; model.draft?.output = .singleFile
        await model.make()
        await settle()
        let request = try! XCTUnwrap(recorder.requests.first)
        XCTAssertEqual(request.chapters, [1]); XCTAssertEqual(request.speed, .slower)
        XCTAssertTrue(request.singleFile); XCTAssertEqual(request.language, "sk")
        XCTAssertNil(model.draft)
    }

    func testAnEnglishBookFetchesTheEnglishVoiceFirst() async {
        let (model, installer, recorder) = model(installed: ["sk"])
        await model.open(markdown)
        model.draft?.language = "en"
        await model.make()
        await settle()
        XCTAssertEqual(installer.installs, ["en"])
        XCTAssertEqual(recorder.requests.count, 1)
    }

    func testNoConnectionForTheEnglishVoiceKeepsHerChoices() async {
        let (model, installer, recorder) = model(installed: ["sk"])
        installer.failWith = ConversionError.voiceMissing
        await model.open(markdown)
        model.draft?.language = "en"
        await model.make()
        XCTAssertEqual(model.problem?.message, ConversionError.voiceMissing.message)
        XCTAssertNotNil(model.draft)
        XCTAssertEqual(recorder.requests.count, 0)
    }

    func testAnUnreadableFileIsAPlainProblem() async throws {
        let (model, _, _) = model()
        let broken = FileManager.default.temporaryDirectory.appendingPathComponent("Zlá kniha (1).epub")
        try Data("not a zip".utf8).write(to: broken)
        await model.open(broken)
        XCTAssertNil(model.draft)
        XCTAssertEqual(model.problem?.message, ReadingError.unreadableFile.message)
    }

    func testAFileOfTheWrongKindIsAPlainProblem() async throws {
        let (model, _, _) = model()
        let text = FileManager.default.temporaryDirectory.appendingPathComponent("notes.docx")
        try Data("x".utf8).write(to: text)
        await model.open(text)
        XCTAssertEqual(model.problem?.message, "This kind of file can't be turned into an audiobook.")
    }

    func testASecondBookWaitsForTheFirst() async {
        let (model, _, recorder) = model()
        recorder.hold = true
        await model.open(markdown); await model.make(); await settle()
        await model.open(markdown); await model.make(); await settle()
        XCTAssertEqual(recorder.requests.count, 1)
        XCTAssertEqual(model.queue.waiting.map { model.queue.status(of: $0) }, ["Next to be made"])
    }

    func testTheInboxIsEmptiedAfterConverting() async throws {
        let (model, _, recorder) = model()
        await model.open(markdown)
        let copy = model.draft!.source
        await model.make(); await settle(); recorder.release(); await settle()
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
    }

    func testChoosingADifferentBookForgetsTheCopy() async {
        let (model, _, _) = model()
        await model.open(markdown)
        let copy = model.draft!.source
        model.discardDraft()
        XCTAssertNil(model.draft)
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
    }

    private func settle() async { for _ in 0..<30 { await Task.yield() } }
}

/// Records what would be converted; can hold a conversion open.
@MainActor
final class Recorder {
    var requests: [ConversionRequest] = []
    var hold = false
    private var waiting: CheckedContinuation<Void, Never>?

    func run(_ request: ConversionRequest, progress: @escaping @Sendable (ConversionProgress) -> Void) async throws -> ConvertedBook {
        requests.append(request)
        if hold { await withCheckedContinuation { waiting = $0 } }
        return ConvertedBook(folder: URL(fileURLWithPath: "/tmp/x"), files: [],
                             manifest: Manifest.make(title: request.book.title, author: "A", language: "sk", kind: "chapters", chapters: []))
    }

    func release() { waiting?.resume(); waiting = nil; hold = false }
}
```

`testTheInboxIsEmptiedAfterConverting` sets no hold, so its `release()` is a harmless no-op. The copy must still be gone once the job finishes.

The unsupported-file wording comes from `errors.py` (`UnsupportedFileError`). Add it to the kit as `ReadingError.unsupportedFile` with message "This kind of file can't be turned into an audiobook." and suggestion "Use a file ending in .epub, .pdf or .md.". Check that `Reader.read` already throws it for other suffixes (`kit/Sources/AudiobookifyKit/Reading/Reader.swift`); if it throws something else, make it throw `.unsupportedFile`. Add the case to the no-jargon list in `WordingTests`. The suggestion names file endings, as the Mac's does, so ".epub/.pdf/.md" are allowed there.

- [ ] **Step 2: Run them to verify they fail**

Run: the Task 7 `xcodebuild test …` command.
Expected: build failure, `value of type 'AppModel' has no member 'open'`.

- [ ] **Step 3: Implement**

`BookDraft.swift`:

```swift
import AudiobookifyKit
import Foundation

/// A book she has opened, with her four choices, before it is made.
struct BookDraft: Equatable {
    let source: URL
    let book: Book
    var chosen: Set<Int>
    var language: String
    var speed: SpeedPreset = .normal
    var output: OutputChoice = .separateChapters

    init(source: URL, book: Book) {
        self.source = source
        self.book = book
        chosen = Set(book.chapters.indices)
        language = book.language
    }

    var canMake: Bool { !chosen.isEmpty }

    func request() -> ConversionRequest {
        ConversionRequest(book: book, chapters: chosen.sorted(), language: language, speed: speed,
                          singleFile: output.isSingleFile, source: source)
    }
}

/// A failure, in the converter's own words.
struct Problem: Identifiable, Equatable {
    let id = UUID()
    let message: String
    let suggestion: String

    init(_ error: Error) {
        let plain = (error as? PlainError) ?? ConversionError.unexpected
        message = plain.message
        suggestion = plain.suggestion
    }

    static func == (a: Problem, b: Problem) -> Bool { a.message == b.message && a.suggestion == b.suggestion }
}
```

Add to `AppModel`:

```swift
    var draft: BookDraft?
    var problem: Problem?
    private(set) var isOpening = false
    private(set) var voiceDownload: (done: Int64, total: Int64?)?

    /// A book from Files or another app. Read from a private copy: the original
    /// may vanish (Mail attachments do), and reading happens off the main thread.
    func open(_ url: URL) async {
        discardDraft()
        isOpening = true
        defer { isOpening = false }
        do {
            let copy = try Self.copyIntoInbox(url, inbox: paths.inbox)
            do {
                let book = try await Task.detached { try Reader.read(copy) }.value
                draft = BookDraft(source: copy, book: book)
            } catch {
                try? FileManager.default.removeItem(at: copy.deletingLastPathComponent())
                throw error
            }
        } catch {
            problem = Problem(error)
        }
    }

    func discardDraft() {
        if let draft { try? FileManager.default.removeItem(at: draft.source.deletingLastPathComponent()) }
        draft = nil
    }

    /// Queue the book. A language whose voice is not here yet is fetched first,
    /// with its megabytes; without a connection, her choices stay as they were.
    func make() async {
        guard let draft, draft.canMake else { return }
        if !installer.isInstalled(language: draft.language) {
            voiceDownload = (0, nil)
            defer { voiceDownload = nil }
            do {
                try await installer.install(language: draft.language) { done, total in
                    Task { @MainActor [weak self] in if self?.voiceDownload != nil { self?.voiceDownload = (done, total) } }
                }
            } catch {
                problem = Problem(error)
                return
            }
        }
        queue.add(draft.request())
        self.draft = nil
    }

    private static func copyIntoInbox(_ url: URL, inbox: URL) throws -> URL {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let folder = inbox.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appendingPathComponent(url.lastPathComponent)
        try FileManager.default.copyItem(at: url, to: copy)
        return copy
    }
```

A failed copy throws a `CocoaError`, which `Problem` turns into "Something unexpected went wrong". That is acceptable: the file could not be reached.

`BookDraft.request()` passes `source: source`. In `init`, wrap the run so the private copy goes when the job ends, however it ends:

```swift
        let convert: ConversionQueue.Run = run ?? { request, progress in
            try await Converter(library: paths.library, workingRoot: paths.working, narrator: narrator)
                .convert(request, progress: progress)
        }
        queue = ConversionQueue(run: { request, progress in
            defer { if let source = request.source { try? FileManager.default.removeItem(at: source.deletingLastPathComponent()) } }
            return try await convert(request, progress: progress)
        })
```

`ConfirmView.swift`:

```swift
import AudiobookifyKit
import SwiftUI

struct ConfirmView: View {
    @Binding var draft: BookDraft
    let isFetchingVoice: (done: Int64, total: Int64?)?
    let onMake: () -> Void
    let onCancel: () -> Void

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(draft.book.title).font(.title2.weight(.semibold))
                    Text(draft.book.author).foregroundStyle(.secondary)
                }
            }
            Section {
                NavigationLink {
                    ChapterPickerView(chapters: draft.book.chapters, chosen: $draft.chosen)
                } label: {
                    LabeledContent(Wording.whatToRead, value: Wording.chaptersChosen(draft.chosen.count, of: draft.book.chapters.count))
                }
                Picker(Wording.bookIsIn, selection: $draft.language) {
                    Text(Wording.language(Language.slovak)).tag(Language.slovak)
                    Text(Wording.language(Language.english)).tag(Language.english)
                }
                Picker(Wording.readingSpeed, selection: $draft.speed) {
                    ForEach(SpeedPreset.allCases, id: \.self) { Text(Wording.speed($0)).tag($0) }
                }
                Picker(Wording.saveAs, selection: $draft.output) {
                    ForEach(OutputChoice.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            } footer: {
                Text(draft.output.explanation)
            }
            Section {
                if let download = isFetchingVoice {
                    VStack(alignment: .leading) {
                        Text(Wording.gettingVoice)
                        ProgressView(value: Double(download.done), total: Double(max(download.total ?? 1, 1)))
                        Text(Wording.downloadDetail(done: download.done, total: download.total)).foregroundStyle(.secondary)
                    }
                } else {
                    Button(action: onMake) {
                        Text(Wording.makeTheAudiobook).font(.headline).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(!draft.canMake)
                }
                Button(Wording.chooseDifferentBook, role: .cancel, action: onCancel).frame(maxWidth: .infinity)
            }
        }
    }
}
```

`ChapterPickerView.swift`:

```swift
import AudiobookifyKit
import SwiftUI

struct ChapterPickerView: View {
    let chapters: [Chapter]
    @Binding var chosen: Set<Int>

    var body: some View {
        List {
            Section {
                ForEach(chapters.indices, id: \.self) { index in
                    Button {
                        chosen = chosen.contains(index) ? chosen.subtracting([index]) : chosen.union([index])
                    } label: {
                        HStack {
                            Text(chapters[index].title).foregroundStyle(.primary)
                            Spacer()
                            if chosen.contains(index) { Image(systemName: "checkmark").foregroundStyle(.tint) }
                        }
                    }
                }
            }
        }
        .navigationTitle(Wording.whatToRead)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button(Wording.allChapters) { chosen = Set(chapters.indices) }
                Button(Wording.none) { chosen = [] }
            }
        }
    }
}
```

- [ ] **Step 4: Run the tests to verify they pass**

Run: the Task 7 `xcodebuild test …` command. Also run `cd kit && swift test --filter 'WordingTests|ConverterTests'`, for the `ReadingError.unsupportedFile` and `ConversionRequest.source` changes.
Expected: all tests pass (13 in the app target).

- [ ] **Step 5: Commit**

```bash
git add ios/Audiobookify kit/Sources kit/Tests
git commit -m "feat(ios): open a book from Files and make it, with the Mac's four choices"
```

---

### Task 9: The library screen, jobs and opening books from Files

**Files:**
- Create: `ios/Audiobookify/Sources/Views/LibraryView.swift`, `Sources/Views/JobRow.swift`
- Modify: `ios/Audiobookify/Sources/AppModel.swift` (library, refresh, keep-awake), `Sources/Views/RootView.swift` (library, file importer, open-in, problem alert, confirm sheet)
- Test: `ios/Audiobookify/Tests/AppModelLibraryTests.swift`

**Interfaces:**
- Consumes: `LibraryListing.list`, `LibraryBook` (Task 2); `Phrasing.summary` (Task 1); `ConversionQueue` (Task 6); `AppModel.open/make/draft/problem` (Task 8).
- Produces:
  - `AppModel` gains `private(set) var library: [LibraryBook]`, `func refreshLibrary()`, `var keepsScreenAwake: Bool { queue.isConverting }` and `var importTypes: [UTType]`.
  - `LibraryView(model:)` and `JobRow(job:status:onStop:)`.

- [ ] **Step 1: Write the failing tests**

```swift
import AudiobookifyKit
import UniformTypeIdentifiers
import XCTest
@testable import Audiobookify

@MainActor
final class AppModelLibraryTests: XCTestCase {
    private func makeBook(in library: URL, title: String, created: String) throws {
        let folder = library.appendingPathComponent(title)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appendingPathComponent("01 Úvod.m4a"))
        var manifest = Manifest.make(title: title, author: "A", language: "sk", kind: "chapters", chapters: [("Úvod", 60)])
        manifest.created = created
        try manifest.write(into: folder)
    }

    func testTheLibraryListsWhatIsOnThePhoneNewestFirst() throws {
        let paths = AppPaths.temporary()
        try makeBook(in: paths.library, title: "Staršia", created: "2026-09-01T10:00:00+00:00")
        try makeBook(in: paths.library, title: "Novšia", created: "2026-09-29T10:00:00+00:00")
        let model = AppModel(paths: paths, installer: FakeInstaller())
        model.refreshLibrary()
        XCTAssertEqual(model.library.map(\.title), ["Novšia", "Staršia"])
    }

    func testAFinishedBookAppearsWithoutAnythingElse() async throws {
        let paths = AppPaths.temporary()
        let recorder = Recorder()
        let model = AppModel(paths: paths, installer: { let i = FakeInstaller(); i.installed = ["sk"]; return i }(),
                             run: { request, progress in
            try self.makeBook(in: paths.library, title: request.book.title, created: "2026-09-29T11:00:00+00:00")
            return try await recorder.run(request, progress: progress)
        })
        await model.open(AppModelBookTests.fixtures.appendingPathComponent("ukazka.md"))
        await model.make()
        for _ in 0..<50 { await Task.yield() }
        XCTAssertEqual(model.library.count, 1)
    }

    func testConvertingKeepsTheScreenAwake() async {
        let recorder = Recorder(); recorder.hold = true
        let model = AppModel(paths: .temporary(), installer: { let i = FakeInstaller(); i.installed = ["sk"]; return i }(),
                             run: recorder.run)
        XCTAssertFalse(model.keepsScreenAwake)
        await model.open(AppModelBookTests.fixtures.appendingPathComponent("ukazka.md"))
        await model.make()
        for _ in 0..<30 { await Task.yield() }
        XCTAssertTrue(model.keepsScreenAwake)
        recorder.release()
        for _ in 0..<30 { await Task.yield() }
        XCTAssertFalse(model.keepsScreenAwake)
    }

    func testOnlyBooksCanBeChosen() {
        let types = AppModel(paths: .temporary(), installer: FakeInstaller()).importTypes
        XCTAssertTrue(types.contains(.pdf))
        XCTAssertTrue(types.contains(UTType("org.idpf.epub-container")!))
        XCTAssertTrue(types.contains(UTType(filenameExtension: "md")!))
    }

    func testTheAppOpensOnTheLibrary() {
        XCTAssertTrue(String(describing: RootView.readyScreen).contains("LibraryView"))
    }
}
```

`Manifest.created` must be settable. If it is `let` in M2, make it `var` (it already is `var`; check).

`RootView.readyScreen` is a `static let readyScreen = LibraryView.self` on `RootView`. The test pins that the ready state shows the library, not Task 7's stand-in.

- [ ] **Step 2: Run them to verify they fail**

Run: the Task 7 `xcodebuild test …` command.
Expected: build failure, `value of type 'AppModel' has no member 'refreshLibrary'`.

- [ ] **Step 3: Implement**

Add to `AppModel`:

```swift
    private(set) var library: [LibraryBook] = []

    var keepsScreenAwake: Bool { queue.isConverting }

    var importTypes: [UTType] {
        [.pdf, UTType("org.idpf.epub-container"), UTType(filenameExtension: "md"), UTType(filenameExtension: "markdown")]
            .compactMap { $0 }
    }

    func refreshLibrary() { library = LibraryListing.list(paths.library) }
```

At the end of `init`: `queue.onFinished = { [weak self] _ in self?.refreshLibrary() }` and `refreshLibrary()`.

`JobRow.swift`:

```swift
import AudiobookifyKit
import SwiftUI

struct JobRow: View {
    let job: ConversionQueue.Job
    let status: String
    let onStop: (() -> Void)?

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(job.title).font(.headline).lineLimit(2)
                if case .converting(let progress) = job.state {
                    ProgressView(value: progress?.fraction ?? 0)
                }
                Text(status).font(.subheadline).foregroundStyle(.secondary)
                if case .failed(_, let suggestion) = job.state {
                    Text(suggestion).font(.footnote).foregroundStyle(.secondary)
                }
            }
            if let onStop {
                Spacer()
                Button(Wording.stop, role: .destructive, action: onStop).buttonStyle(.bordered)
            }
        }
    }
}
```

`LibraryView.swift`:

```swift
import AudiobookifyKit
import SwiftUI

struct LibraryView: View {
    @Bindable var model: AppModel
    @State private var isChoosing = false

    var body: some View {
        List {
            Section {
                Button { isChoosing = true } label: {
                    Label(Wording.makeAnAudiobook, systemImage: "plus.circle.fill")
                        .font(.title3.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
            if !model.queue.making.isEmpty {
                Section(Wording.makingNow) {
                    ForEach(model.queue.making) { job in
                        JobRow(job: job, status: model.queue.status(of: job)) { model.queue.stop(job.id) }
                    }
                }
            }
            if !model.queue.waiting.isEmpty {
                Section(Wording.waitingSection) {
                    ForEach(model.queue.waiting) { job in
                        JobRow(job: job, status: model.queue.status(of: job)) { model.queue.stop(job.id) }
                    }
                }
            }
            if !model.queue.finished.isEmpty {
                Section {
                    ForEach(model.queue.finished) { JobRow(job: $0, status: model.queue.status(of: $0), onStop: nil) }
                } header: {
                    HStack { Text(Wording.justFinished); Spacer(); Button(Wording.clear) { model.queue.clearFinished() } }
                }
            }
            Section(Wording.myAudiobooks) {
                if model.library.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Wording.nothingYet)
                        Text(Wording.nothingYetHint).foregroundStyle(.secondary)
                    }
                }
                ForEach(model.library) { book in
                    NavigationLink(value: book) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(book.title).font(.headline)
                            Text(Phrasing.summary(chapterCount: book.chapterCount, totalSeconds: book.totalSeconds,
                                                  isSingleFile: book.isSingleFile))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle(Wording.libraryTitle)
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: model.importTypes) { result in
            if case .success(let url) = result { Task { await model.open(url) } }
        }
        .refreshable { model.refreshLibrary() }
    }
}
```

`LibraryBook` must be `Hashable` for `NavigationLink(value:)`. Add `Hashable` to `LibraryBook` and `LibraryChapter` in the kit.

`RootView.swift` replaces the stand-in:

```swift
import AudiobookifyKit
import SwiftUI

struct RootView: View {
    static let readyScreen = LibraryView.self
    @Bindable var model: AppModel
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            if model.setup == .ready {
                NavigationStack {
                    LibraryView(model: model)
                        .navigationDestination(for: LibraryBook.self) { BookView(model: model, book: $0) }
                }
                .sheet(item: Binding(get: { model.draft.map(DraftID.init) }, set: { if $0 == nil { model.discardDraft() } })) { _ in
                    NavigationStack {
                        if let binding = Binding($model.draft) {
                            ConfirmView(draft: binding, isFetchingVoice: model.voiceDownload,
                                        onMake: { Task { await model.make() } }, onCancel: model.discardDraft)
                        }
                    }
                }
                .overlay { if model.isOpening { ProgressView(Wording.openingTheBook).padding().background(.regularMaterial, in: .rect(cornerRadius: 12)) } }
            } else {
                SetupView(state: model.setup) { Task { await model.prepare() } }
            }
        }
        .alert(model.problem?.message ?? "", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button(Wording.allRight) { model.problem = nil }
        } message: { Text(model.problem?.suggestion ?? "") }
        .onOpenURL { url in Task { await model.open(url) } }
        .onChange(of: model.keepsScreenAwake, initial: true) { _, awake in UIApplication.shared.isIdleTimerDisabled = awake }
        .onChange(of: phase) { _, now in if now == .active { model.refreshLibrary() } }
        .task { await model.prepare() }
    }
}

private struct DraftID: Identifiable { let id: URL; init(_ draft: BookDraft) { id = draft.source } }
```

`BookView` arrives in Task 11. Until then, add a minimal `BookView` in `Sources/Views/BookView.swift` that shows `Text(book.title)` and takes `(model:book:)`. Task 11 replaces its body; Task 11's tests fail against the minimal one.

- [ ] **Step 4: Run the tests to verify they pass**

Run: the Task 7 `xcodebuild test …` command, then `cd kit && swift test --filter LibraryListingTests`.
Expected: all app tests pass (18), and the listing tests pass.

- [ ] **Step 5: Check it by hand on the simulator**

Run:

```bash
cd ios/Audiobookify && xcodebuild -project Audiobookify.xcodeproj -scheme Audiobookify -destination 'platform=iOS Simulator,name=iPhone 17e' -derivedDataPath build build 2>&1 | tail -1
xcrun simctl boot "iPhone 17e" 2>/dev/null
xcrun simctl install "iPhone 17e" build/Build/Products/Debug-iphonesimulator/Audiobookify.app
../VoiceProbe/copy-voice.sh 2>/dev/null
xcrun simctl launch "iPhone 17e" com.marcomruz.audiobookify
xcrun simctl io "iPhone 17e" screenshot ../../../"$(basename $PWD)-library.png"
```

Expected: after the launch animation, the setup screen fetches the Slovak voice (the simulator has a network connection). Then the library shows "Make an audiobook" and the empty state. Take the screenshot into the session scratchpad, not the repo, and read it.

To test a conversion on the simulator, drop `fixtures/reading/books/ukazka.md` onto the simulator window, choose Audiobookify, then tap "Make the audiobook". Expected: "Making now" with a progress bar, then the book under "My audiobooks".

- [ ] **Step 6: Commit**

```bash
git add ios/Audiobookify kit/Sources/AudiobookifyKit/Library/LibraryListing.swift
git commit -m "feat(ios): the library, books being made, and books opened from Files"
```

---

### Task 10: The player: Lock Screen, headphones and where she stopped

**Files:**
- Create: `ios/Audiobookify/Sources/Player/PhonePlayer.swift`, `Sources/Player/NowPlaying.swift`
- Modify: `ios/Audiobookify/Sources/AppModel.swift` (owns the player and the position store)
- Test: `ios/Audiobookify/Tests/PhonePlayerTests.swift`, `ios/Audiobookify/Tests/NowPlayingTests.swift`

**Interfaces:**
- Consumes: `PlaybackQueue`, `PlaybackError` (Task 1); `LibraryBook` (Task 2); `ResumePosition`, `ResumePolicy`, `ListeningKey`, `PositionStore`, `DefaultsPositionStore` (Task 4); `AudioFileWriter`, `PCMSpool` (M2, used by the tests to make real audio).
- Produces:
  - `@MainActor @Observable final class PhonePlayer`, with:
    - `bookID: String?`, `book: LibraryBook?`, `queue: PlaybackQueue`, `isPlaying`, `elapsed`, `chapterLength`, `problem: PlaybackError?`;
    - `init(positions: PositionStore, now: @escaping () -> Double = { Date().timeIntervalSince1970 })`;
    - `func play(_ book: LibraryBook, chapter index: Int = 0) async`, `func continueListening(_ book: LibraryBook) async`, `func hasPlace(in book: LibraryBook) -> Bool`;
    - `pause()`, `resume()`, `next()`, `previous()`, `seek(toElapsed:)`, `stop()`, `rememberPlace()`.
  - `enum NowPlaying { static func info(book: LibraryBook, chapterTitle: String, elapsed: Double, length: Double, isPlaying: Bool) -> [String: Any] }`
  - `AppModel.player: PhonePlayer`.

- [ ] **Step 1: Write the failing tests**

`NowPlayingTests.swift`:

```swift
import AudiobookifyKit
import MediaPlayer
import XCTest
@testable import Audiobookify

final class NowPlayingTests: XCTestCase {
    let book = LibraryBook.sample()

    func testTheLockScreenShowsTheChapterAndTheBook() {
        let info = NowPlaying.info(book: book, chapterTitle: "Úvod", elapsed: 12, length: 600, isPlaying: true)
        XCTAssertEqual(info[MPMediaItemPropertyTitle] as? String, "Úvod")
        XCTAssertEqual(info[MPMediaItemPropertyAlbumTitle] as? String, "Povesti")
        XCTAssertEqual(info[MPMediaItemPropertyArtist] as? String, "Pavol Dobšinský")
        XCTAssertEqual(info[MPMediaItemPropertyPlaybackDuration] as? Double, 600)
        XCTAssertEqual(info[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? Double, 12)
        XCTAssertEqual(info[MPNowPlayingInfoPropertyPlaybackRate] as? Double, 1)
        XCTAssertEqual(info[MPNowPlayingInfoPropertyMediaType] as? UInt, MPNowPlayingInfoMediaType.audio.rawValue)
    }

    func testPausedShowsAStoppedClock() {
        XCTAssertEqual(NowPlaying.info(book: book, chapterTitle: "Úvod", elapsed: 12, length: 600, isPlaying: false)
            [MPNowPlayingInfoPropertyPlaybackRate] as? Double, 0)
    }
}

extension LibraryBook {
    static func sample(folder: URL = URL(fileURLWithPath: "/tmp/Povesti"), files: [String] = ["01 Úvod.m4a"]) -> LibraryBook {
        LibraryBook(stableID: "66bd1f71168c42228e69bcd83c259edc", title: "Povesti", author: "Pavol Dobšinský", folder: folder,
                    kind: "chapters", chapterCount: files.count, totalSeconds: 600, created: "2026-09-29T07:00:00+00:00",
                    chapters: files.map { LibraryChapter(title: String($0.dropFirst(3).dropLast(4)), seconds: 10, file: $0) })
    }
}
```

`LibraryBook` needs a public memberwise-style init. Add `public init(stableID:title:author:folder:kind:chapterCount:totalSeconds:created:chapters:)` in Task 2's file, and `LibraryChapter.init(title:seconds:file:)`.

`PhonePlayerTests.swift` (real AVPlayer on the simulator with real 10-second files):

```swift
import AudiobookifyKit
import AVFoundation
import XCTest
@testable import Audiobookify

final class MemoryPositions: PositionStore {
    var saved: [String: ResumePosition] = [:]
    func position(for key: String) -> ResumePosition? { saved[key] }
    func save(_ position: ResumePosition?, for key: String) { saved[key] = position }
}

@MainActor
final class PhonePlayerTests: XCTestCase {
    private func bookWithRealAudio(chapters: Int = 2, seconds: Double = 10) async throws -> LibraryBook {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let names = (1...chapters).map { "0\($0) Kapitola \($0).m4a" }
        for name in names {
            let spool = try PCMSpool(url: folder.appendingPathComponent(name + ".pcm"), sampleRate: 22050)
            try spool.append((0..<Int(seconds * 22050)).map { Float(0.2 * sin(Double($0) * 0.1)) })
            try spool.finish()
            try await AudioFileWriter.write([spool], gain: 1, to: folder.appendingPathComponent(name), fileType: .m4a,
                                            tags: AudioTags(title: name, album: "Povesti", artist: "A", track: nil, cover: nil, coverMime: nil),
                                            chapters: [])
            spool.remove()
        }
        return LibraryBook.sample(folder: folder, files: names)
    }

    private func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    func testPausingRemembersWhereSheStopped() async throws {
        let positions = MemoryPositions()
        let player = PhonePlayer(positions: positions, now: { 100 })
        let book = try await bookWithRealAudio()
        await player.play(book, chapter: 1)
        await wait(1.5)
        player.seek(toElapsed: 7)
        await wait(0.5)
        player.pause()
        let place = try XCTUnwrap(positions.saved[ListeningKey.book(book)])
        XCTAssertEqual(place.file, "02 Kapitola 2.m4a")
        XCTAssertEqual(place.seconds, 7, accuracy: 1)
        XCTAssertTrue(player.hasPlace(in: book))
    }

    func testContinueStartsJustBeforeTheSavedPlace() async throws {
        let positions = MemoryPositions()
        let book = try await bookWithRealAudio()
        positions.saved[ListeningKey.book(book)] = ResumePosition(file: "02 Kapitola 2.m4a", seconds: 6, at: 1)
        let player = PhonePlayer(positions: positions)
        await player.continueListening(book)
        await wait(1)
        XCTAssertEqual(player.queue.current, 1)
        XCTAssertEqual(player.elapsed, 4, accuracy: 1.2)
        player.stop()
    }

    func testAMomentsListenIsNotAPlace() async throws {
        let positions = MemoryPositions()
        let player = PhonePlayer(positions: positions)
        let book = try await bookWithRealAudio()
        await player.play(book)
        await wait(1)
        player.pause()
        XCTAssertNil(positions.saved[ListeningKey.book(book)])
    }

    func testReachingTheEndForgetsThePlace() async throws {
        let positions = MemoryPositions()
        let player = PhonePlayer(positions: positions)
        let book = try await bookWithRealAudio(chapters: 1, seconds: 3)
        positions.saved[ListeningKey.book(book)] = ResumePosition(file: "01 Kapitola 1.m4a", seconds: 1, at: 1)
        await player.continueListening(book)
        await wait(4)
        XCTAssertNil(positions.saved[ListeningKey.book(book)])
        XCTAssertNil(player.bookID)
    }

    func testAMissingFileIsAPlainProblem() async throws {
        let player = PhonePlayer(positions: MemoryPositions())
        await player.play(LibraryBook.sample(folder: URL(fileURLWithPath: "/tmp/nothing-\(UUID())")))
        XCTAssertEqual(player.problem, .audioFileMissing)
    }
}
```

- [ ] **Step 2: Run them to verify they fail**

Run: the Task 7 `xcodebuild test …` command.
Expected: build failure, `cannot find 'PhonePlayer' in scope`.

- [ ] **Step 3: Implement**

`NowPlaying.swift`:

```swift
import AudiobookifyKit
import MediaPlayer

/// What the Lock Screen, Control Center and the car show.
enum NowPlaying {
    static func info(book: LibraryBook, chapterTitle: String, elapsed: Double, length: Double,
                     isPlaying: Bool) -> [String: Any] {
        [MPMediaItemPropertyTitle: chapterTitle,
         MPMediaItemPropertyAlbumTitle: book.title,
         MPMediaItemPropertyArtist: book.author,
         MPMediaItemPropertyPlaybackDuration: length,
         MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
         MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
         MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue]
    }
}
```

`PhonePlayer.swift`: copy `app/Audiobookify/Services/AudiobookPlayer.swift`, rename the class `PhonePlayer`, `import AudiobookifyKit`, and make these changes:

1. **The book type.** `SidecarEvent.Library.Book` becomes `LibraryBook`:
   - `book.chapters.map { PlaybackQueue.Mark(file: book.url(of: $0), start: 0, title: $0.title) }`;
   - `bookID = book.id`, and store `self.book = book`;
   - `markers(in:)` uses `book.chapters.first.map(book.url(of:))`.
   - Drop `onChapterChange` and `onChapterFinished`; listened-to marks come in Milestone 4.
2. **Problems.** `problem` is `PlaybackError?`: `.nothingToPlay`, `.audioFileMissing`, `.couldNotPlay`.
3. **Positions.** `init(positions: PositionStore, now: @escaping () -> Double = { Date().timeIntervalSince1970 })` stores both. `rememberPlace()`:

```swift
    /// Kept on pause, every 15 s of listening, on every chapter change and when
    /// the app leaves the screen, so a crash or a flat battery loses little.
    func rememberPlace() {
        guard let book, let mark = queue.currentMark else { return }
        guard ResumePolicy.shouldRemember(chapterIndex: queue.current, elapsedInChapter: elapsed) else { return }
        positions.save(ResumePosition(file: mark.file.lastPathComponent, seconds: mark.start + elapsed, at: now()),
                       for: ListeningKey.book(book))
    }

    func hasPlace(in book: LibraryBook) -> Bool { positions.position(for: ListeningKey.book(book)) != nil }

    func continueListening(_ book: LibraryBook) async {
        guard let place = positions.position(for: ListeningKey.book(book)) else { await play(book); return }
        await play(book, chapter: 0, startingAt: place)
    }
```

   `play(_:chapter:)` gains a private variant `play(_:chapter:startingAt:)`:
   - with a place, it builds the queue as before;
   - it computes `ResumePolicy.start(for: place, in: queue, folder: book.folder)`;
   - it calls `go(to: start.index)`, then `jump(to: start.seconds)`, and sets `elapsed = start.seconds - mark.start`.
   `pause()` calls `rememberPlace()` after `player.pause()`. `tick` calls `rememberPlace()` when `Int(elapsed) / 15` changes. `go(to:)` calls it after moving.
4. **The end of the book.** In `itemEnded`, where the Mac calls `stop()` at the end of the book, first `positions.save(nil, for: ListeningKey.book(book))`.
5. **The audio session.** In `init`:
   - `try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)`;
   - `setActive(true)` in `go(to:)` before `player.play()`.
   - Observe `AVAudioSession.interruptionNotification`: `.began` → `rememberPlace()`; `.ended` with `.shouldResume` → `resume()`.
6. **Remote commands.** In `init`, on `MPRemoteCommandCenter.shared()`:
   - `playCommand` → `resume()`, `pauseCommand` → `pause()`, `togglePlayPauseCommand`;
   - `nextTrackCommand` → `next()`, `previousTrackCommand` → `previous()`;
   - `changePlaybackPositionCommand` → `seek(toElapsed: event.positionTime)`.
   Each handler hops with `MainActor.assumeIsolated` (they arrive on the main queue) and returns `.success`, or `.noActionableNowPlayingItem` when `bookID == nil`.
7. **Now Playing.** A private `publishNowPlaying()` sets `MPNowPlayingInfoCenter.default().nowPlayingInfo` from `NowPlaying.info(...)` in `go(to:)`, in `seek`, on `isPlaying` changes and on chapter changes in `tick`. `stop()` sets it to `nil`.

In `AppModel`: `let player = PhonePlayer(positions: DefaultsPositionStore())`. In `RootView`, `.onChange(of: phase)` calls `model.player.rememberPlace()` when the scene goes `.background` or `.inactive`.

- [ ] **Step 4: Run the tests to verify they pass**

Run: the Task 7 `xcodebuild test …` command.
Expected: all app tests pass (25).

- [ ] **Step 5: Commit**

```bash
git add ios/Audiobookify kit/Sources/AudiobookifyKit/Library/LibraryListing.swift
git commit -m "feat(ios): a player for the Lock Screen and headphones that remembers where she stopped"
```

---

### Task 11: The book screen, the mini player and the full player

**Files:**
- Create: `ios/Audiobookify/Sources/Views/MiniPlayer.swift`, `Sources/Views/PlayerSheet.swift`
- Modify: `ios/Audiobookify/Sources/Views/BookView.swift` (replace the Task 9 stand-in), `Sources/Views/RootView.swift` (mini player on every screen)
- Test: `ios/Audiobookify/Tests/BookScreenTests.swift`

**Interfaces:**
- Consumes: `PhonePlayer` (Task 10); `Phrasing`, `Wording`, `LibraryBook`.
- Produces:
  - `enum BookScreen { static func primaryAction(hasPlace: Bool) -> String; static func showsPlayFromStart(hasPlace: Bool) -> Bool; static func chapterDetail(_ chapter: LibraryChapter) -> String }`, pure and tested;
  - `BookView(model:book:)`, `MiniPlayer(player:onOpen:)`, `PlayerSheet(player:)`.

- [ ] **Step 1: Write the failing test**

```swift
import AudiobookifyKit
import XCTest
@testable import Audiobookify

final class BookScreenTests: XCTestCase {
    func testOneBigButtonThatSaysWhatHappens() {
        XCTAssertEqual(BookScreen.primaryAction(hasPlace: false), "Play")
        XCTAssertEqual(BookScreen.primaryAction(hasPlace: true), "Continue")
        XCTAssertFalse(BookScreen.showsPlayFromStart(hasPlace: false))
        XCTAssertTrue(BookScreen.showsPlayFromStart(hasPlace: true))
    }

    func testChaptersSayHowLongTheyAre() {
        XCTAssertEqual(BookScreen.chapterDetail(LibraryChapter(title: "Úvod", seconds: 754, file: "01 Úvod.m4a")), "13 minutes")
        XCTAssertEqual(BookScreen.chapterDetail(LibraryChapter(title: "Úvod", seconds: 0, file: "01 Úvod.m4a")), "")
    }
}
```

- [ ] **Step 2: Run it to verify it fails**

Run: the Task 7 `xcodebuild test …` command.
Expected: build failure, `cannot find 'BookScreen' in scope`.

- [ ] **Step 3: Implement**

`BookView.swift`:

```swift
import AudiobookifyKit
import SwiftUI

enum BookScreen {
    static func primaryAction(hasPlace: Bool) -> String { hasPlace ? Wording.resume : Wording.play }
    static func showsPlayFromStart(hasPlace: Bool) -> Bool { hasPlace }
    /// A chapter whose length is not known says nothing rather than "under a minute".
    static func chapterDetail(_ chapter: LibraryChapter) -> String { chapter.seconds > 0 ? Phrasing.duration(chapter.seconds) : "" }
}

struct BookView: View {
    @Bindable var model: AppModel
    let book: LibraryBook

    var body: some View {
        let hasPlace = model.player.hasPlace(in: book)
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(book.title).font(.title.weight(.bold))
                    Text(book.author).foregroundStyle(.secondary)
                    Text(Phrasing.summary(chapterCount: book.chapterCount, totalSeconds: book.totalSeconds,
                                          isSingleFile: book.isSingleFile)).foregroundStyle(.secondary)
                }
                Button {
                    Task { await model.player.continueListening(book) }
                } label: {
                    Text(BookScreen.primaryAction(hasPlace: hasPlace)).font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
                if BookScreen.showsPlayFromStart(hasPlace: hasPlace) {
                    Button(Wording.playFromStart) { Task { await model.player.play(book) } }.frame(maxWidth: .infinity)
                }
            }
            if !book.isSingleFile {
                Section {
                    ForEach(Array(book.chapters.enumerated()), id: \.offset) { index, chapter in
                        Button { Task { await model.player.play(book, chapter: index) } } label: {
                            HStack {
                                Text("\(index + 1)").monospacedDigit().foregroundStyle(.secondary).frame(minWidth: 24, alignment: .trailing)
                                Text(chapter.title).foregroundStyle(.primary)
                                Spacer()
                                if model.player.bookID == book.id && model.player.queue.current == index {
                                    Image(systemName: "speaker.wave.2.fill").foregroundStyle(.tint)
                                        .accessibilityLabel(Wording.nowPlaying)
                                }
                                Text(BookScreen.chapterDetail(chapter)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
```

`MiniPlayer.swift`:

```swift
import AudiobookifyKit
import SwiftUI

struct MiniPlayer: View {
    @Bindable var player: PhonePlayer
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(player.queue.currentMark?.title ?? "").font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(player.book?.title ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            Button { player.isPlaying ? player.pause() : player.resume() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title2).frame(width: 44, height: 44)
            }
            .accessibilityLabel(player.isPlaying ? Wording.pause : Wording.resume)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(.regularMaterial)
    }
}
```

`PlayerSheet.swift`:

```swift
import AudiobookifyKit
import SwiftUI

struct PlayerSheet: View {
    @Bindable var player: PhonePlayer
    @State private var dragging: Double?

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            VStack(spacing: 6) {
                Text(player.queue.currentMark?.title ?? "").font(.title2.weight(.semibold)).multilineTextAlignment(.center)
                Text(player.book?.title ?? "").foregroundStyle(.secondary)
                Text(Phrasing.chapterPlace(number: player.queue.current + 1, of: player.queue.marks.count))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            VStack(spacing: 4) {
                Slider(value: Binding(get: { dragging ?? player.elapsed }, set: { dragging = $0 }),
                       in: 0...max(player.chapterLength, 1)) { editing in
                    if !editing, let value = dragging { player.seek(toElapsed: value); dragging = nil }
                }
                .accessibilityLabel(Wording.whereYouAre)
                Text(Phrasing.position(elapsed: dragging ?? player.elapsed, length: player.chapterLength))
                    .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            }
            HStack(spacing: 32) {
                labelled(Wording.previous, "backward.end.fill") { player.previous() }
                labelled(player.isPlaying ? Wording.pause : Wording.resume,
                         player.isPlaying ? "pause.circle.fill" : "play.circle.fill", large: true) {
                    player.isPlaying ? player.pause() : player.resume()
                }
                labelled(Wording.next, "forward.end.fill") { player.next() }.disabled(player.queue.next() == nil)
            }
            Spacer()
        }
        .padding(24)
        .presentationDragIndicator(.visible)
    }

    /// Icons with their words under them: nothing she has to guess.
    private func labelled(_ title: String, _ symbol: String, large: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(large ? .system(size: 64) : .title)
                Text(title).font(.caption)
            }
            .frame(minWidth: 88)
        }
        .buttonStyle(.plain)
    }
}
```

In `RootView`, inside the `NavigationStack` branch:
- add `.safeAreaInset(edge: .bottom) { if model.player.bookID != nil { MiniPlayer(player: model.player) { showsPlayer = true } } }`;
- add `.sheet(isPresented: $showsPlayer) { PlayerSheet(player: model.player) }`, with `@State private var showsPlayer = false`;
- add an `.alert` for `model.player.problem`, in the same shape as the `model.problem` alert.

- [ ] **Step 4: Run the tests and check by hand**

Run: the Task 7 `xcodebuild test …` command.
Expected: all app tests pass (27).

Then build and install on the simulator as in Task 9 Step 5. With the book converted there:
- open it;
- tap Play;
- open the full player from the mini player;
- drag the slider;
- tap Next chapter, then Pause;
- go back and check the book says "Continue".

Take screenshots of the library, the book screen and the player into the scratchpad and read them. Expected: the Don't-Make-Me-Think layout above.

- [ ] **Step 5: Commit**

```bash
git add ios/Audiobookify
git commit -m "feat(ios): the book screen, a mini player on every screen, and the full player"
```

---

### Task 12: On her phone: install, measure, and write it down

**Files:**
- Create: `docs/superpowers/specs/2026-09-29-ios-m3-results.md`
- Modify: `CLAUDE.md` (layout: `ios/Audiobookify`; commands: generate, test and run the iPhone app; counts; one Facts entry per surprise found in Tasks 7–11)

**Interfaces:**
- Consumes: the whole app.

- [ ] **Step 1: Run every suite**

Run:
- `cd kit && swift test 2>&1 | grep -E "Executed [0-9]+ tests" | tail -1`
- the Task 7 `xcodebuild test …` command
- `cd cli && .venv/bin/python -m pytest tests -q | tail -1`
- `cd app && ./run-tests.sh | tail -1`

Expected: all pass (the known flaky sidecar test is re-run once if it fails).

- [ ] **Step 2: Hand over the on-device check**

Signing for a real device needs Marco's Apple ID in Xcode, as in Milestone 0. Write the checklist into the results file and tell him in one short message. The checklist:

1. Open `ios/Audiobookify/Audiobookify.xcodeproj`, select the iPhone 16 Pro Max, and set the Team under Signing. Run.
2. First run: "Getting the Slovak voice ready" with megabytes, over Wi-Fi.
3. In Files, pick `slovak_classic.pdf` (AirDrop it from the Mac first) and make it with the defaults. Note how long it takes, the screen staying awake, and whether the phone gets warm.
4. Make an English book (Alice, AirDropped). "Getting the voice ready" should appear first, then conversion. Note whether the app is ended during the longest sentences: the Milestone 2 memory question.
5. Play, lock the phone, and use the Lock Screen controls and headphones. Pause, close the app from the switcher, reopen it, and tap "Continue".
6. Numbers to send back: minutes to make each book, the peak memory from Xcode's memory gauge during the English book, and anything that looked wrong.

The results file lists these as "to be checked on the phone". Numbers are filled in only from what he reports; nothing here is claimed as verified.

- [ ] **Step 3: Update `CLAUDE.md` and commit**

```bash
git add docs/superpowers/specs/2026-09-29-ios-m3-results.md CLAUDE.md
git commit -m "docs: iPhone app commands, facts and the on-device checklist"
```
