# iOS Milestone 2: Voice and audio in the kit, implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `AudiobookifyKit` turns a `Book` into a finished audiobook folder: the same spoken text, pauses, file names, manifest and loudness as the Mac, written as AAC through AVFoundation.

**Architecture:**
- **Python is the specification** again. The Mac pipeline in `sidecar.py`, `synth.py`, `audio.py`, `estimate.py` and `library.py` is ported function by function. Pure rules (speed, pauses, slug, estimate) are checked against values Python records.
- **Streaming, two passes per output file.** Synthesis appends samples to a temporary PCM file on disk while a loudness meter watches them. A second pass reads the file back in blocks, applies one gain and encodes AAC. Memory stays flat whatever the chapter length.
- **Loudness is one measured gain**, in place of ffmpeg `loudnorm`. The gain aims at −18 LUFS and is capped so the true peak stays at or below −3 dBTP. Measured on a real Slovak paragraph: raw Piper output is −14.7 LUFS with a 0.0 dBTP peak, so a gain of −3.3 dB gives −18.0 LUFS at −3.3 dBTP. The Mac's `loudnorm` gives −18.1 LUFS at −3.2 dBTP on the same audio.
- **One AVAssetWriter path** writes both shapes: chapter `.m4a` files, and one `.m4b` with a chapter track and cover.

**Tech Stack:**
- Swift 6 toolchain (language mode 5), AVFoundation, CoreMedia
- The M0 voice: `Speaker`, `Phonemizer`, onnxruntime 1.19.2
- Python 3.12, numpy and ffmpeg/ffprobe (Homebrew, at `/opt/homebrew/bin`), only to record fixtures and to verify

**Spec:** `docs/superpowers/specs/2026-09-28-ios-port-design.md`, Milestone 2 and "Conversion" steps 4–6. Milestone 0 results: `docs/superpowers/specs/2026-09-28-ios-m0-results.md`.

## Global Constraints

- **Deployment targets:** iOS 26.0 and macOS 14.0. `swift test` runs on macOS. Nothing in `Sources/AudiobookifyKit` may use a macOS-only API.
- **Pauses exactly as the Mac:** after a title 0.45 s, a paragraph 0.55 s, a sentence 0.30 s, mid-sentence 0.05 s. The silence is `Int(Double(sampleRate) * seconds)` samples.
- **Speed presets exactly as the Mac:** `slower` 1.30, `normal` 1.15, `faster` 1.00 (Piper `length_scale`). An unknown name means `normal`.
- **The title is spoken first:** `Chunk(title with every trailing "." removed + ".")`, followed by the title pause.
- **Audio:** mono AAC at the voice's sample rate (22050 Hz), 64 kbps. `applicableEncodeBitRates` at 22050 Hz mono includes 64000 (checked on this machine).
- **Loudness:** integrated −18 LUFS (BS.1770-4 gating). True peak ≤ −3 dBTP. Per chapter file; over the whole book for the joined file, as ffmpeg does over the concatenated stream.
- **Names exactly as the Mac:**
  - book folder `_slug(title)`, or `name (2)` up to `(99)` when taken;
  - chapter files `"\(index, 2 digits) \(slug(chapter title)).m4a"`;
  - joined file `"\(slug(book title)).m4b"`;
  - working folder `.\(slug)-\(jobID)-working`.
- **Manifest** `audiobook.json` with the same keys as `library.write_manifest`: `version` 1, `id` (32 lowercase hex), `title`, `author`, `language`, `kind` (`"chapters"`/`"single"`), `chapters` `[{title, seconds}]`, `total_seconds`, `created` (`yyyy-MM-dd'T'HH:mm:ss+00:00`). Seconds are rounded to 2 decimals. A chapter's seconds are the samples before encoding divided by the sample rate.
- **Publish order:** the finished folder is moved out of the working folder, then the working folder is deleted, and only then is the book reported as done. The working folder is deleted on failure and on cancel too.
- **User-facing text:** only wording already in `errors.py` and `sidecar.py`. The one new sentence, for scanned PDFs, is in Task 7.
- **No network** anywhere in conversion. Voices are looked up on disk only.
- **Python does not change behaviour.** Only new fixture scripts are added under `fixtures/audio/`.
- **Commits:** on the branch `feat/ios-m2-voice-audio`, created with `git checkout -b feat/ios-m2-voice-audio --no-track main`. Nothing is pushed.

## Review Focus

1. **A long chapter must not sit in memory.** A one-hour chapter is 79 million samples (317 MB as Float). Samples must go to disk as they are made. → Task 5 `testRenderingKeepsOnlyOneChunkInMemory`.
2. **The joined file's chapter marks must line up with the manifest.** A chapter mark that drifts by the AAC priming delay (2112 samples) or by rounding makes "next chapter" land mid-sentence. → Task 4 `testChapterMarksStartWhereTheManifestSays`.
3. **Titles that slug to nothing, or to the same name.** A title of only punctuation must give `Audiobook`. Two chapters with the same title must give two files, kept apart by their numbers. → Task 1 slug parity cases and Task 6 `testChaptersWithTheSameTitleStayApart`.
4. **Cancel, failure or a full disk half-way through** must leave nothing in the library: no half-written folder, no working folder. → Task 7 `testCancellingLeavesNothingBehind` and `testAFailedWriteLeavesNothingBehind`.
5. **Silent or near-silent audio** (a chapter whose every chunk speaks as nothing, or a chapter of only digits and symbols). The loudness gate yields −∞, and the gain must then be 0 dB, not NaN or +∞. → Task 2 `testSilenceGetsNoGain`.

## Reference fixture (used by Tasks 1 and 2)

`fixtures/audio/export.py` writes `fixtures/audio/reference.json` and float32 WAVs under `fixtures/audio/signals/`. It is run from `cli/`:

```bash
cd cli && .venv/bin/python ../fixtures/audio/export.py
```

`reference.json`:

```json
{
  "speed": {"slower": 1.3, "normal": 1.15, "faster": 1.0, "unknown": 1.15, " Faster ": 1.0},
  "pauses": [{"text": "…", "ends_sentence": true, "ends_paragraph": false, "is_title": false, "seconds": 0.3}],
  "title_chunks": [{"title": "Kapitola 1...", "text": "Kapitola 1."}],
  "slug": [{"in": "…", "out": "…"}],
  "progress": [{"done": 10, "total": 100, "elapsed": 2.0, "fraction": 0.1, "remaining": 18.0}],
  "humanise": [{"seconds": null, "out": "Working out how long this will take"}],
  "loudness": [{"file": "signals/tone-1k.wav", "integrated": -23.0, "true_peak": -20.0}],
  "manifest": {"version": 1, "id": "…", "title": "…", "…": "…"}
}
```

Loudness values come from `ffmpeg -af ebur128=peak=true`, parsed from its summary. The manifest example comes from calling `library.write_manifest` into a temporary folder.

---

### Task 1: Narration rules, estimate and names (pure, parity with Python)

**Files:**
- Create: `fixtures/audio/export.py`, `fixtures/audio/reference.json`, `fixtures/audio/signals/*.wav`
- Create: `kit/Sources/AudiobookifyKit/Narration/Narration.swift`
- Create: `kit/Sources/AudiobookifyKit/Narration/Estimate.swift`
- Create: `kit/Sources/AudiobookifyKit/Library/LibraryNames.swift`
- Create: `kit/Tests/AudiobookifyKitTests/AudioReference.swift`, `NarrationTests.swift`, `EstimateTests.swift`, `LibraryNamesTests.swift`

**Interfaces:**
- Consumes: `Chunk(text:endsSentence:endsParagraph:)`, `PyText.count`, `PyText.strip`, `PyText.wordClass` (M1).
- Produces:
  - `public enum SpeedPreset: String, CaseIterable, Sendable { case slower, normal, faster; public var lengthScale: Float; public static func resolve(_ name: String) -> SpeedPreset }`
  - `public enum Narration { static let pauseAfterTitle = 0.45, pauseAfterParagraph = 0.55, pauseAfterSentence = 0.30, pauseMidSentence = 0.05; public static func pauseAfter(_ chunk: Chunk, isTitle: Bool) -> Double; public static func titleChunk(_ title: String) -> Chunk; public static func silence(seconds: Double, sampleRate: Int) -> Int }`
  - `public struct Progress: Equatable, Sendable { charactersDone: Int, charactersTotal: Int, elapsedSeconds: Double; var fraction: Double; var secondsRemaining: Double? }` and `public enum Estimate { static func humanise(_ seconds: Double?) -> String }`
  - `public enum LibraryNames { static func slug(_ value: String) -> String; static func uniqueFolder(in parent: URL, name: String, fileManager: FileManager = .default) -> URL; static func chapterFileName(index: Int, title: String) -> String; static func joinedFileName(bookTitle: String) -> String; static func workingFolderName(bookTitle: String, jobID: String) -> String }`
  - Test helper `AudioReference.load()` decoding `reference.json`, and `AudioReference.signal(_ file: String) -> URL`.

- [ ] **Step 1: Branch**

```bash
cd /Users/marcomruz/development/tts-app && git checkout -b feat/ios-m2-voice-audio --no-track main
```

- [ ] **Step 2: Write the exporter**

`fixtures/audio/export.py`:

```python
"""Record what the Mac converter does with audio-side rules, for the Swift kit.

Run from cli/:  .venv/bin/python ../fixtures/audio/export.py
"""
from __future__ import annotations

import json
import re
import subprocess
import tempfile
from pathlib import Path

import numpy as np

from audiobookify.audio import write_wav
from audiobookify.chunking import Chunk
from audiobookify.estimate import Progress, humanise
from audiobookify.library import write_manifest
from audiobookify.sidecar import _slug
from audiobookify.synth import SPEED_PRESETS, Speaker, pause_after, resolve_speed

HERE = Path(__file__).resolve().parent
SIGNALS = HERE / "signals"
RATE = 22050

SLUG_CASES = [
    "Alice's Adventures in Wonderland", "Povesti: zväzok 1", "  Ľudové   rozprávky  ",
    "Chapter 1 — The Beginning!", "?!…", "", "A" * 80, "Kapitola 1/2", "e\u0301 decomposed",
    "Tab\tand\nnewline", "under_score-dash", "Čo je nové? (2. vydanie)", "日本語のタイトル",
    "ﬁrst ligature", "emoji 📚 book",
]
PAUSE_CASES = [
    (Chunk("Veta.", ends_sentence=True, ends_paragraph=False), False),
    (Chunk("Koniec odseku.", ends_sentence=True, ends_paragraph=True), False),
    (Chunk("pol vety", ends_sentence=False, ends_paragraph=False), False),
    (Chunk("pol vety", ends_sentence=False, ends_paragraph=True), False),
    (Chunk("Nadpis.", ends_sentence=True, ends_paragraph=True), True),
]
TITLES = ["Kapitola 1", "Kapitola 1.", "Kapitola 1...", "Dr.", "", "...", "Part 2. ", "Title.\n"]
PROGRESS_CASES = [(0, 100, 5.0), (10, 100, 2.0), (3, 100, 10.0), (50, 100, 1.0), (100, 100, 30.0),
                  (120, 100, 30.0), (5, 0, 3.0), (40, 100, 0.0)]
HUMANISE_CASES = [None, 0, 44.9, 45, 89, 90, 149.9, 150, 3599, 3600, 3600 + 7 * 60 + 29,
                  3600 + 8 * 60, 7200, 7200 + 30 * 60, 36000]


def ebur128(path: Path) -> tuple[float, float]:
    err = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", str(path),
                          "-af", "ebur128=peak=true", "-f", "null", "-"],
                         capture_output=True, text=True, check=True).stderr
    summary = err[err.rindex("Summary:"):]
    integrated = float(re.search(r"I:\s+(-?[\d.]+|-inf) LUFS", summary).group(1))
    peak = float(re.search(r"Peak:\s+(-?[\d.]+|-inf) dBFS", summary).group(1))
    return integrated, peak


def signals() -> dict[str, np.ndarray]:
    t = np.arange(RATE * 4) / RATE
    rng = np.random.default_rng(1770)
    tone = (0.1 * np.sin(2 * np.pi * 1000 * t)).astype(np.float32)
    gap = np.concatenate([tone[: RATE * 2], np.zeros(RATE * 3, np.float32), tone[: RATE]])
    noise = (0.05 * rng.standard_normal(RATE * 4)).astype(np.float32)
    # A sine at a quarter of the rate, phase-shifted so no sample lands on a crest:
    # the true peak sits about 3 dB above the sample peak.
    quarter = (0.5 * np.sin(2 * np.pi * (RATE / 4) * t + np.pi / 4)).astype(np.float32)
    low = (0.3 * np.sin(2 * np.pi * 60 * t)).astype(np.float32)
    quiet = (1e-5 * rng.standard_normal(RATE * 2)).astype(np.float32)
    speaker = Speaker.for_language("sk", allow_download=False)
    voice = np.concatenate([np.concatenate([speaker.say(text, SPEED_PRESETS["normal"]),
                                            np.zeros(int(RATE * 0.3), np.float32)])
                            for text in ["Dobrý deň, toto je ukážka slovenského hlasu.",
                                         "Kapitola prvá sa začína na ďalšej strane.",
                                         "Ľudia v meste hovorili o tom, čo sa stalo včera večer."]])
    return {"tone-1k": tone, "tone-gap": gap, "noise": noise, "quarter-rate": quarter,
            "low-60hz": low, "near-silence": quiet, "silence": np.zeros(RATE * 2, np.float32),
            "voice-sk": voice.astype(np.float32)}


def main() -> None:
    SIGNALS.mkdir(parents=True, exist_ok=True)
    loudness = []
    for name, samples in signals().items():
        path = SIGNALS / f"{name}.wav"
        write_wav(str(path), samples, RATE)
        integrated, peak = ebur128(path)
        loudness.append({"file": f"signals/{name}.wav", "integrated": integrated, "true_peak": peak})

    with tempfile.TemporaryDirectory() as folder:
        manifest_path = write_manifest(Path(folder), title="Povesti", author="Pavol Dobšinský",
                                       language="sk", kind="chapters",
                                       chapters=[{"title": "Úvod", "seconds": 12.35},
                                                 {"title": "Soľ nad zlato", "seconds": 600.0}],
                                       total_seconds=612.35)
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))

    reference = {
        "speed": {name: resolve_speed(name) for name in ["slower", "normal", "faster", "unknown", " Faster "]},
        "pauses": [{"text": c.text, "ends_sentence": c.ends_sentence, "ends_paragraph": c.ends_paragraph,
                    "is_title": title, "seconds": pause_after(c, is_title=title)} for c, title in PAUSE_CASES],
        "title_chunks": [{"title": t, "text": t.rstrip(".") + "."} for t in TITLES],
        "silence_samples": {str(s): int(RATE * s) for s in [0.45, 0.55, 0.30, 0.05]},
        "slug": [{"in": s, "out": _slug(s)} for s in SLUG_CASES],
        "progress": [{"done": d, "total": n, "elapsed": e,
                      "fraction": Progress(d, n, e).fraction, "remaining": Progress(d, n, e).seconds_remaining}
                     for d, n, e in PROGRESS_CASES],
        "humanise": [{"seconds": s, "out": humanise(s)} for s in HUMANISE_CASES],
        "loudness": loudness,
        "manifest": manifest,
    }
    (HERE / "reference.json").write_text(json.dumps(reference, ensure_ascii=False, indent=2) + "\n",
                                         encoding="utf-8")


if __name__ == "__main__":
    main()
```

- [ ] **Step 3: Run the exporter**

Run: `cd cli && .venv/bin/python ../fixtures/audio/export.py && ls ../fixtures/audio/signals && head -c 400 ../fixtures/audio/reference.json`
Expected: 8 WAVs; `reference.json` starts with `"speed": {"slower": 1.3`. Add `fixtures/audio/signals/*.wav binary` to `.gitattributes`.

- [ ] **Step 4: Write the failing tests**

`AudioReference.swift` decodes `reference.json` from `#filePath`-relative `../../../fixtures/audio/`, as `VoiceReference.swift` does for the voice fixtures. Decode `seconds`/`remaining` as `Double?`.

`NarrationTests.swift`:

```swift
import XCTest
@testable import AudiobookifyKit

final class NarrationTests: XCTestCase {
    let ref = AudioReference.load()

    func testSpeedPresetsMatchTheMac() {
        for (name, scale) in ref.speed {
            XCTAssertEqual(SpeedPreset.resolve(name).lengthScale, Float(scale), name)
        }
    }

    func testPausesMatchTheMac() {
        for c in ref.pauses {
            let chunk = Chunk(text: c.text, endsSentence: c.endsSentence, endsParagraph: c.endsParagraph)
            XCTAssertEqual(Narration.pauseAfter(chunk, isTitle: c.isTitle), c.seconds, c.text)
        }
    }

    func testSilenceLengthsMatchTheMac() {
        for (seconds, samples) in ref.silenceSamples {
            XCTAssertEqual(Narration.silence(seconds: Double(seconds)!, sampleRate: 22050), samples, seconds)
        }
    }

    func testTheTitleIsSpokenAsOneSentence() {
        for c in ref.titleChunks {
            let chunk = Narration.titleChunk(c.title)
            XCTAssertEqual(chunk.text, c.text, c.title)
            XCTAssertTrue(chunk.endsSentence)
            XCTAssertFalse(chunk.endsParagraph)
        }
    }
}
```

`EstimateTests.swift` loops `ref.progress` (asserting `fraction` to 1e-12 and `secondsRemaining` equal, both nil or within 1e-9) and `ref.humanise` (exact string). `LibraryNamesTests.swift`:

```swift
func testSlugMatchesTheMac() {
    for c in AudioReference.load().slug { XCTAssertEqual(LibraryNames.slug(c.in), c.out, c.in) }
}

func testFileNamesMatchTheMac() {
    XCTAssertEqual(LibraryNames.chapterFileName(index: 3, title: "Soľ nad zlato!"), "03 Soľ nad zlato.m4a")
    XCTAssertEqual(LibraryNames.chapterFileName(index: 120, title: "?"), "120 Audiobook.m4a")
    XCTAssertEqual(LibraryNames.joinedFileName(bookTitle: "Povesti"), "Povesti.m4b")
    XCTAssertEqual(LibraryNames.workingFolderName(bookTitle: "Povesti", jobID: "ab12"), ".Povesti-ab12-working")
}

func testATakenFolderNameGetsANumber() throws {
    let parent = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: parent.appendingPathComponent("Povesti"), withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: parent.appendingPathComponent("Povesti (2)"), withIntermediateDirectories: true)
    XCTAssertEqual(LibraryNames.uniqueFolder(in: parent, name: "Povesti").lastPathComponent, "Povesti (3)")
    XCTAssertEqual(LibraryNames.uniqueFolder(in: parent, name: "Iné").lastPathComponent, "Iné")
}
```

- [ ] **Step 5: Run them to verify they fail**

Run: `cd kit && swift test --filter 'NarrationTests|EstimateTests|LibraryNamesTests' 2>&1 | tail -5`
Expected: build failure, `cannot find 'SpeedPreset' in scope` (and the other new names).

- [ ] **Step 6: Implement**

`Narration.swift`:

```swift
import Foundation

/// How fast the book is read. Piper's length scale is a duration multiplier,
/// so a larger number is slower (synth.py SPEED_PRESETS).
public enum SpeedPreset: String, CaseIterable, Sendable {
    case slower, normal, faster

    public var lengthScale: Float {
        switch self {
        case .slower: return 1.30
        case .normal: return 1.15
        case .faster: return 1.00
        }
    }

    public static func resolve(_ name: String) -> SpeedPreset {
        SpeedPreset(rawValue: PyText.strip(name).lowercased()) ?? .normal
    }
}

/// The silences between spoken chunks and the spoken title (synth.py).
public enum Narration {
    public static let pauseAfterTitle = 0.45
    public static let pauseAfterParagraph = 0.55
    public static let pauseAfterSentence = 0.30
    public static let pauseMidSentence = 0.05

    public static func pauseAfter(_ chunk: Chunk, isTitle: Bool) -> Double {
        if isTitle { return pauseAfterTitle }
        if !chunk.endsSentence { return pauseMidSentence }
        return chunk.endsParagraph ? pauseAfterParagraph : pauseAfterSentence
    }

    /// Every chapter opens with its title, read as one sentence.
    public static func titleChunk(_ title: String) -> Chunk {
        let trimmed = String(title.reversed().drop(while: { $0 == "." }).reversed())
        return Chunk(text: trimmed + ".")
    }

    public static func silence(seconds: Double, sampleRate: Int) -> Int {
        Int(Double(sampleRate) * seconds)
    }
}
```

`titleChunk` must drop trailing `.` scalars the way `rstrip(".")` does. `"Title.\n"` keeps its dot, because `\n` is last. `Character` comparison is enough here: `.` never combines with the scalar before it.

`Estimate.swift` ports `estimate.py` line for line: `minFractionForEstimate = 0.04`, `minSecondsForEstimate = 1.5`, the same guards in the same order, and `humanise` with `Int(seconds / 60 + 0.5)` and the same seven strings.

`LibraryNames.swift`:

```swift
import Foundation

/// File and folder names, exactly as the Mac makes them (sidecar._slug and friends).
public enum LibraryNames {
    private static let unsafe = PyRegex("[^\(PyText.wordClass)\\s-]")
    private static let spaces = PyRegex("\\s+")

    public static func slug(_ value: String) -> String {
        let kept = PyText.strip(unsafe.sub(value, with: ""))
        let spaced = spaces.sub(kept, with: " ")
        let cut = String(String.UnicodeScalarView(spaced.unicodeScalars.prefix(60)))
        return cut.isEmpty ? "Audiobook" : cut
    }

    public static func uniqueFolder(in parent: URL, name: String, fileManager: FileManager = .default) -> URL {
        let names = [name] + (2..<100).map { "\(name) (\($0))" }
        return names.lazy.map { parent.appendingPathComponent($0) }
            .first { !fileManager.fileExists(atPath: $0.path) } ?? parent.appendingPathComponent(name)
    }

    public static func chapterFileName(index: Int, title: String) -> String {
        String(format: "%02d", index) + " \(slug(title)).m4a"
    }

    public static func joinedFileName(bookTitle: String) -> String { "\(slug(bookTitle)).m4b" }

    public static func workingFolderName(bookTitle: String, jobID: String) -> String {
        ".\(slug(bookTitle))-\(jobID)-working"
    }
}
```

`PyRegex`, `PyText.strip` and `PyText.wordClass` exist from M1. ICU's `\s` (`\p{White_Space}`) and Python's (`str.isspace`) differ on U+001C–U+001F; if a slug case shows it, spell the class out from `PyText.isSpace`. The parity cases decide. Python's `[:60]` counts code points, so the cut is on `unicodeScalars`.

- [ ] **Step 7: Run them to verify they pass**

Run: `cd kit && swift test --filter 'NarrationTests|EstimateTests|LibraryNamesTests' 2>&1 | tail -5`
Expected: all pass. Then mutation-check one line: change `0.45` to `0.40` and see `testPausesMatchTheMac` fail, then revert.

- [ ] **Step 8: Commit**

```bash
git add .gitattributes fixtures/audio kit/Sources/AudiobookifyKit/Narration kit/Sources/AudiobookifyKit/Library kit/Tests/AudiobookifyKitTests
git commit -m "feat(kit): speed, pauses, spoken title, estimate and file names as the Mac has them"
```

---

### Task 2: Loudness meter and gain (BS.1770-4, checked against ffmpeg ebur128)

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Audio/Loudness.swift`
- Test: `kit/Tests/AudiobookifyKitTests/LoudnessTests.swift`

**Interfaces:**
- Consumes: `AudioReference.load().loudness`, `AudioReference.signal(_:)` (Task 1).
- Produces:
  - `public struct LoudnessMeter { public init(sampleRate: Int); public mutating func add(_ samples: [Float]); public var measurement: LoudnessMeasurement }`
  - `public struct LoudnessMeasurement: Equatable, Sendable { public var blockPowers: [Double]; public var truePeak: Float; public var integrated: Double /* LUFS, -.infinity when gated out */; public var truePeakDB: Double; public func combined(with other: LoudnessMeasurement) -> LoudnessMeasurement; public static let empty }`
  - `public enum Loudness { public static let targetLUFS = -18.0, truePeakCeilingDB = -3.0; public static func gain(for m: LoudnessMeasurement) -> Float /* linear */ }`

- [ ] **Step 1: Write the failing tests**

```swift
import AVFoundation
import XCTest
@testable import AudiobookifyKit

final class LoudnessTests: XCTestCase {
    private func samples(_ file: String) throws -> [Float] {
        let audio = try AVAudioFile(forReading: AudioReference.signal(file))
        let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(audio.length))!
        try audio.read(into: buffer)
        return Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
    }

    func testMeasuresAsFfmpegDoes() throws {
        for c in AudioReference.load().loudness {
            var meter = LoudnessMeter(sampleRate: 22050)
            // Uneven pieces, as synthesis delivers them.
            let all = try samples(c.file)
            stride(from: 0, to: all.count, by: 7919).forEach { meter.add(Array(all[$0..<min($0 + 7919, all.count)])) }
            let m = meter.measurement
            if c.integrated <= -70 { XCTAssertLessThanOrEqual(m.integrated, -70, c.file) }
            else { XCTAssertEqual(m.integrated, c.integrated, accuracy: 0.1, c.file) }
            if c.truePeak > -100 { XCTAssertEqual(m.truePeakDB, c.truePeak, accuracy: 0.3, c.file) }
        }
    }

    func testCombinedMeasurementIsTheWholeStream() throws {
        let all = try samples("signals/voice-sk.wav")
        let half = all.count / 2
        var a = LoudnessMeter(sampleRate: 22050), b = LoudnessMeter(sampleRate: 22050), whole = LoudnessMeter(sampleRate: 22050)
        a.add(Array(all[..<half])); b.add(Array(all[half...])); whole.add(all)
        XCTAssertEqual(a.measurement.combined(with: b.measurement).integrated, whole.measurement.integrated, accuracy: 0.1)
    }

    func testGainReachesTheTargetUnderTheCeiling() throws {
        var meter = LoudnessMeter(sampleRate: 22050)
        meter.add(try samples("signals/voice-sk.wav"))
        let m = meter.measurement, g = Loudness.gain(for: m)
        let gainDB = 20 * log10(Double(g))
        XCTAssertLessThanOrEqual(m.truePeakDB + gainDB, -3.0 + 1e-6)
        XCTAssertEqual(min(m.integrated + gainDB, -18.0), m.integrated + gainDB, accuracy: 1e-9)
        XCTAssertTrue(abs(m.integrated + gainDB + 18) < 0.01 || abs(m.truePeakDB + gainDB + 3) < 0.01)
    }

    func testSilenceGetsNoGain() {
        var meter = LoudnessMeter(sampleRate: 22050)
        meter.add([Float](repeating: 0, count: 44100))
        XCTAssertEqual(Loudness.gain(for: meter.measurement), 1)
        XCTAssertEqual(Loudness.gain(for: .empty), 1)
    }
}
```

- [ ] **Step 2: Run them to verify they fail**

Run: `cd kit && swift test --filter LoudnessTests 2>&1 | tail -5`
Expected: build failure, `cannot find 'LoudnessMeter' in scope`.

- [ ] **Step 3: Implement**

`Loudness.swift` implements:

- **K-weighting.** Two biquads, with coefficients derived for any sample rate from the BS.1770 analogue prototypes, as libebur128 does:
  - shelf: `f0 = 1681.974450955533`, `G = 3.999843853973347` dB, `Q = 0.7071752369554196`;
  - high-pass: `f0 = 38.13547087602444`, `Q = 0.5003270373238773`.
  Filter state persists across `add` calls.
- **Blocks.**
  - Energy is summed over 100 ms steps (`sampleRate / 10` samples; 2205 at 22050).
  - Each full step closes one 400 ms block, the mean of the last four steps.
  - `blockPowers` appends that block's mean square once four steps exist.
  - A trailing partial step is not a block, matching ebur128.
- **Integrated.**
  - Keep blocks above −70 LUFS, where a block's loudness is `-0.691 + 10·log10(power)`.
  - Relative gate: the absolute-gated mean's loudness − 10 LU.
  - The result is the loudness of the mean of the blocks above both gates, or `-.infinity` if no block passes.
- **True peak.** 4× oversampling through a 48-tap windowed-sinc polyphase filter (Kaiser β 8), carried across `add` calls. `truePeak` is the max absolute interpolated value, and never less than the sample peak. `truePeakDB` is `20·log10(truePeak)`, or `-.infinity` at 0.
- **`combined(with:)`.** Concatenates `blockPowers` and takes the max `truePeak`.
- **`gain(for:)`.**
  - If `integrated` is not finite, return 1.
  - Otherwise `db = min(targetLUFS - integrated, truePeakCeilingDB - truePeakDB)` and return `Float(pow(10, db / 20))`.
  - Loud input gives a negative `db`; quiet input may give a positive one.

The per-sample loops (the biquads and the FIR) stay imperative `for` loops. Add a one-line comment saying why: a hot per-sample path over millions of samples, as AGENTS.md allows.

- [ ] **Step 4: Run them to verify they pass**

Run: `cd kit && swift test --filter LoudnessTests 2>&1 | tail -5`
Expected: 4 pass. Mutation-check: drop the relative gate and see `tone-gap` fail; change the shelf gain to 0 and see `testMeasuresAsFfmpegDoes` fail; revert both.

- [ ] **Step 5: Commit**

```bash
git add kit/Sources/AudiobookifyKit/Audio/Loudness.swift kit/Tests/AudiobookifyKitTests/LoudnessTests.swift
git commit -m "feat(kit): loudness measured as ffmpeg's ebur128 does, one gain to -18 LUFS"
```

---

### Task 3: PCM spool (samples on disk, read back in blocks)

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Audio/PCMSpool.swift`
- Test: `kit/Tests/AudiobookifyKitTests/PCMSpoolTests.swift`

**Interfaces:**
- Consumes: `LoudnessMeter` (Task 2).
- Produces: `public final class PCMSpool { public init(url: URL, sampleRate: Int) throws; public func append(_ samples: [Float]) throws; public func appendSilence(_ count: Int) throws; public var sampleCount: Int { get }; public var seconds: Double { get }; public var loudness: LoudnessMeasurement { get }; public func finish() throws; public func blocks(of size: Int) throws -> AnySequence<[Float]>; public func remove() }`. `blocks` may only be called after `finish()`.

- [ ] **Step 1: Write the failing tests**

```swift
import XCTest
@testable import AudiobookifyKit

final class PCMSpoolTests: XCTestCase {
    private func spool() throws -> PCMSpool {
        try PCMSpool(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm"),
                     sampleRate: 22050)
    }

    func testSamplesComeBackInOrderAndInBlocks() throws {
        let s = try spool()
        try s.append([1, 2, 3]); try s.appendSilence(2); try s.append([4])
        try s.finish()
        XCTAssertEqual(s.sampleCount, 6)
        XCTAssertEqual(Array(try s.blocks(of: 4)), [[1, 2, 3, 0], [0, 4]])
        s.remove()
    }

    func testDurationIsSamplesOverRate() throws {
        let s = try spool()
        try s.appendSilence(22050 + 11025)
        XCTAssertEqual(s.seconds, 1.5)
        s.remove()
    }

    func testLoudnessIsMeasuredOnTheWayIn() throws {
        let s = try spool()
        let tone = (0..<(22050 * 3)).map { Float(0.1 * sin(2 * Double.pi * 1000 * Double($0) / 22050)) }
        try s.append(tone)
        var meter = LoudnessMeter(sampleRate: 22050); meter.add(tone)
        XCTAssertEqual(s.loudness, meter.measurement)
        s.remove()
    }

    func testRemoveDeletesTheFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm")
        let s = try PCMSpool(url: url, sampleRate: 22050)
        try s.append([1]); try s.finish(); s.remove()
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }
}
```

- [ ] **Step 2: Run them to verify they fail**

Run: `cd kit && swift test --filter PCMSpoolTests 2>&1 | tail -5`
Expected: build failure, `cannot find 'PCMSpool' in scope`.

- [ ] **Step 3: Implement**

`PCMSpool` writes raw little-endian Float32 through a `FileHandle` opened for writing (`FileManager.createFile` first). `appendSilence` writes zeros in pieces of at most 65,536 samples, so a long pause never allocates much. Both feed the `LoudnessMeter`. `finish()` closes the write handle. `blocks(of:)` opens a read handle and yields `[Float]` of `size` samples until the end; the last block is shorter. Write errors propagate as thrown errors, which is how a full disk shows up.

- [ ] **Step 4: Run them to verify they pass**

Run: `cd kit && swift test --filter PCMSpoolTests 2>&1 | tail -5`
Expected: 4 pass.

- [ ] **Step 5: Commit**

```bash
git add kit/Sources/AudiobookifyKit/Audio/PCMSpool.swift kit/Tests/AudiobookifyKitTests/PCMSpoolTests.swift
git commit -m "feat(kit): samples go to disk as they are made, measured on the way in"
```

---

### Task 4: AAC writer (chapter files and the joined file with chapter marks)

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Audio/AudioFileWriter.swift`
- Test: `kit/Tests/AudiobookifyKitTests/AudioFileWriterTests.swift`

**Interfaces:**
- Consumes: `PCMSpool` (Task 3), `Loudness.gain` (Task 2).
- Produces:
  - `public struct AudioTags: Sendable { title: String; album: String; artist: String; track: (number: Int, total: Int)?; cover: Data?; coverMime: String? }`, with genre always `Audiobook`.
  - `public struct ChapterMark: Equatable, Sendable { title: String; start: Double; duration: Double }`
  - `public enum AudioFileWriter { public static let bitRate = 64_000; public static func write(_ spools: [PCMSpool], gain: Float, to url: URL, fileType: AVFileType, tags: AudioTags, chapters: [ChapterMark]) async throws }`. With several spools, they are written one after another as one stream. `chapters` may be empty. `fileType` is `.m4a`, for both the `.m4a` and the `.m4b` name.
  - `public enum AudioWriteError: Error, Equatable { case couldNotWrite }`

- [ ] **Step 1: Prove the chapter track works (spike, kept as a test)**

Write this first test, run it and read the result before writing the rest:

```swift
import AVFoundation
import XCTest
@testable import AudiobookifyKit

final class AudioFileWriterTests: XCTestCase {
    private func spool(seconds: Double, level: Float = 0.1) throws -> PCMSpool {
        let s = try PCMSpool(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm"),
                             sampleRate: 22050)
        let n = Int(seconds * 22050)
        try s.append((0..<n).map { level * Float(sin(2 * Double.pi * 440 * Double($0) / 22050)) })
        try s.finish()
        return s
    }
    private func out(_ ext: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + ext)
    }
    private let tags = AudioTags(title: "Povesti", album: "Povesti", artist: "Pavol Dobšinský",
                                 track: nil, cover: nil, coverMime: nil)

    func testChapterMarksStartWhereTheManifestSays() async throws {
        let parts = [try spool(seconds: 2.5), try spool(seconds: 1.25), try spool(seconds: 3)]
        let marks = [ChapterMark(title: "Úvod", start: 0, duration: 2.5),
                     ChapterMark(title: "Soľ nad zlato", start: 2.5, duration: 1.25),
                     ChapterMark(title: "Koniec", start: 3.75, duration: 3)]
        let url = out("m4b")
        try await AudioFileWriter.write(parts, gain: 1, to: url, fileType: .m4a, tags: tags, chapters: marks)
        let asset = AVURLAsset(url: url)
        let groups = try await asset.loadChapterMetadataGroups(bestMatchingPreferredLanguages: ["sk", "en"])
        XCTAssertEqual(groups.count, 3)
        for (group, mark) in zip(groups, marks) {
            XCTAssertEqual(group.timeRange.start.seconds, mark.start, accuracy: 0.01)
            let title = try await group.items.first { $0.commonKey == .commonKeyTitle }?.load(.stringValue)
            XCTAssertEqual(title, mark.title)
        }
        XCTAssertEqual(try await asset.load(.duration).seconds, 6.75, accuracy: 0.05)
    }
}
```

Run: `cd kit && swift test --filter testChapterMarksStartWhereTheManifestSays 2>&1 | tail -5`
Expected: build failure, `cannot find 'AudioFileWriter' in scope`.

- [ ] **Step 2: Write the remaining failing tests**

Add to the same class:

```swift
func testAChapterFileIsMonoAACAtTheVoiceRate() async throws {
    let url = out("m4a")
    try await AudioFileWriter.write([try spool(seconds: 2)], gain: 1, to: url, fileType: .m4a,
                                    tags: AudioTags(title: "Úvod", album: "Povesti", artist: "Pavol Dobšinský",
                                                    track: (1, 12), cover: nil, coverMime: nil), chapters: [])
    let track = try await AVURLAsset(url: url).loadTracks(withMediaType: .audio)[0]
    let format = try await track.load(.formatDescriptions)[0]
    let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(format)!.pointee
    XCTAssertEqual(asbd.mFormatID, kAudioFormatMPEG4AAC)
    XCTAssertEqual(asbd.mSampleRate, 22050)
    XCTAssertEqual(asbd.mChannelsPerFrame, 1)
    let rate = try await track.load(.estimatedDataRate)
    XCTAssertEqual(Double(rate), 64_000, accuracy: 12_000)
}

func testTagsAreWritten() async throws {
    let url = out("m4a")
    try await AudioFileWriter.write([try spool(seconds: 1)], gain: 1, to: url, fileType: .m4a,
                                    tags: AudioTags(title: "Úvod", album: "Povesti", artist: "Pavol Dobšinský",
                                                    track: (3, 12), cover: nil, coverMime: nil), chapters: [])
    let items = try await AVURLAsset(url: url).load(.metadata)
    func value(_ key: AVMetadataKey) async throws -> String? {
        try await items.first { $0.commonKey?.rawValue == key.rawValue }?.load(.stringValue)
    }
    let title = try await value(.commonKeyTitle), album = try await value(.commonKeyAlbumName),
        artist = try await value(.commonKeyArtist)
    XCTAssertEqual(title, "Úvod"); XCTAssertEqual(album, "Povesti"); XCTAssertEqual(artist, "Pavol Dobšinský")
}

func testGainIsApplied() async throws {
    let url = out("m4a")
    try await AudioFileWriter.write([try spool(seconds: 2, level: 0.5)], gain: 0.5, to: url, fileType: .m4a,
                                    tags: tags, chapters: [])
    let file = try AVAudioFile(forReading: url)
    let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
    try file.read(into: buffer)
    let peak = UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)).map(abs).max()!
    XCTAssertEqual(peak, 0.25, accuracy: 0.03)
}

func testACoverIsEmbedded() async throws {
    let url = out("m4b")
    let png = try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../../packaging/icon-1024.png").standardized)
    try await AudioFileWriter.write([try spool(seconds: 1)], gain: 1, to: url, fileType: .m4a,
                                    tags: AudioTags(title: "Povesti", album: "Povesti", artist: "A",
                                                    track: nil, cover: png, coverMime: "image/png"), chapters: [])
    let items = try await AVURLAsset(url: url).load(.metadata)
    XCTAssertNotNil(items.first { $0.commonKey == .commonKeyArtwork })
}

func testAnUnwritablePlaceIsAPlainError() async throws {
    let url = URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString)/a.m4a")
    do {
        try await AudioFileWriter.write([try spool(seconds: 1)], gain: 1, to: url, fileType: .m4a, tags: tags, chapters: [])
        XCTFail("expected an error")
    } catch { XCTAssertEqual(error as? AudioWriteError, .couldNotWrite) }
}
```

- [ ] **Step 3: Implement**

`AudioFileWriter.write`:

1. `AVAssetWriter(outputURL: url, fileType: fileType)`. Any throw from creating it or starting to write maps to `AudioWriteError.couldNotWrite`.
2. Audio input: `AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: bitRate])`, with `expectsMediaDataInRealTime = false`.
3. Metadata as `AVMutableMetadataItem`s:
   - `.commonIdentifierTitle`, `.commonIdentifierAlbumName`, `.commonIdentifierArtist`;
   - `.iTunesMetadataUserGenre` = `"Audiobook"`;
   - with a track, `.iTunesMetadataTrackNumber` as 8 bytes `[0, 0, hi(n), lo(n), hi(t), lo(t), 0, 0]` with `dataType` `kCMMetadataBaseDataType_RawData`;
   - with a cover, `.commonIdentifierArtwork` with `dataType` JPEG or PNG from the MIME type.
4. Chapters, when not empty:
   - A text input: `AVAssetWriterInput(mediaType: .text, outputSettings: nil, sourceFormatHint:)`. The format description is `CMTextFormatDescriptionCreateFromBigEndianTextDescriptionData` over a minimal QuickTime `'text'` sample description; the Apple sample code for chapter tracks shows its exact bytes.
   - Each chapter title is one sample: a 2-byte big-endian length, then UTF-8. Its presentation time is `mark.start` and its duration `mark.duration`, on a timescale of the sample rate.
   - `audioInput.addTrackAssociation(withTrackOf: textInput, type: AVAssetTrack.AssociationType.chapterList.rawValue)`, and `textInput.marksOutputTrackAsEnabled = false`.
5. Audio samples:
   - Read each spool with `blocks(of: 4096)`, multiply by `gain`, clamp to [−1, 1].
   - Wrap each block in a `CMSampleBuffer`: LPCM Float32 mono, `CMAudioFormatDescription`, timestamp = samples written so far over the sample rate.
   - Append when `isReadyForMoreMediaData`, waiting with `requestMediaDataWhenReady` bridged to a continuation. Check `Task.checkCancellation()` between blocks.
6. `markAsFinished` on each input, then `await finishWriting()`. A `.failed` status maps to `couldNotWrite`.

If step 4 fails at `canAdd(textInput)` for `.m4a`, try `fileType: .mp4` with the `.m4b` name. Record the ruling, and check that `loadChapterMetadataGroups` and ffprobe both read the marks.

The chapter marks sit on the presentation timeline, which AVFoundation already offsets for AAC priming. The test pins that at 10 ms.

- [ ] **Step 4: Run them to verify they pass**

Run: `cd kit && swift test --filter AudioFileWriterTests 2>&1 | tail -5`
Expected: 6 pass. Then check the joined file outside AVFoundation:

Run: `ffprobe -v error -show_chapters -show_entries stream=codec_name,sample_rate,channels -of compact <the m4b the chapter test wrote, printed by a temporary print(url.path)>`
Expected: `codec_name=aac|sample_rate=22050|channels=1` and three `chapter|` lines titled `Úvod`, `Soľ nad zlato`, `Koniec`. Remove the temporary print.

- [ ] **Step 5: Commit**

```bash
git add kit/Sources/AudiobookifyKit/Audio/AudioFileWriter.swift kit/Tests/AudiobookifyKitTests/AudioFileWriterTests.swift
git commit -m "feat(kit): mono AAC chapter files and a joined file with chapter marks and cover"
```

---

### Task 5: Chapter renderer (spoken chunks and pauses into a spool)

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Narration/ChapterRenderer.swift`
- Modify: `kit/Sources/AudiobookifyKit/Voice/Speaker.swift` (conform to `Narrator`)
- Test: `kit/Tests/AudiobookifyKitTests/ChapterRendererTests.swift`

**Interfaces:**
- Consumes: `Narration.titleChunk`, `pauseAfter`, `silence` (Task 1); `PCMSpool` (Task 3); `Chunking.chunkText`, `Speech.speak`, `PyText.strip` (M1).
- Produces:
  - `public protocol Narrator: AnyObject { var sampleRate: Int { get }; func say(_ text: String, lengthScale: Float) async throws -> [Float] }`, with `extension Speaker: Narrator {}`.
  - `public struct PlannedChapter: Sendable { public let title: String; public let chunks: [Chunk] }`
  - `public enum ChapterRenderer { public static func plan(_ chapters: [Chapter], language: String) -> (chapters: [PlannedChapter], totalCharacters: Int); public static func render(_ chapter: PlannedChapter, language: String, narrator: Narrator, lengthScale: Float, into spool: PCMSpool, spoken: (Int) -> Void) async throws }`
  - `spoken(n)` is called after each spoken non-title chunk, with `n` its `PyText.count(chunk.text)`.
  - `totalCharacters` is the sum of `PyText.count(chunk.text)` over every chunk, or 1 when that is 0, as the sidecar computes it.

- [ ] **Step 1: Write the failing tests**

```swift
import XCTest
@testable import AudiobookifyKit

/// Speaks every text as its length in samples, each sample equal to the call number.
private final class CountingNarrator: Narrator {
    let sampleRate = 22050
    private(set) var said: [String] = []
    private(set) var largestCall = 0
    func say(_ text: String, lengthScale: Float) async throws -> [Float] {
        said.append(text)
        let n = PyText.count(text)
        largestCall = max(largestCall, n)
        return [Float](repeating: Float(said.count), count: n)
    }
}

final class ChapterRendererTests: XCTestCase {
    private func spool() throws -> PCMSpool {
        try PCMSpool(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm"),
                     sampleRate: 22050)
    }

    func testTitleThenChunksWithTheirPauses() async throws {
        let chapter = PlannedChapter(title: "Kapitola 1...", chunks: [
            Chunk(text: "Prvá veta.", endsSentence: true, endsParagraph: false),
            Chunk(text: "Koniec odseku.", endsSentence: true, endsParagraph: true)])
        let narrator = CountingNarrator(), s = try spool()
        var counted: [Int] = []
        try await ChapterRenderer.render(chapter, language: "sk", narrator: narrator, lengthScale: 1.15,
                                         into: s, spoken: { counted.append($0) })
        try s.finish()
        let expectedSaid = [Speech.speak("Kapitola 1.", language: "sk"),
                            Speech.speak("Prvá veta.", language: "sk"),
                            Speech.speak("Koniec odseku.", language: "sk")]
        XCTAssertEqual(narrator.said, expectedSaid)
        XCTAssertEqual(counted, [10, 14])
        let pauses = [9922, 6615, 12127]
        XCTAssertEqual(s.sampleCount, zip(expectedSaid, pauses).map { PyText.count($0) + $1 }.reduce(0, +))
        s.remove()
    }

    func testAChunkThatSpeaksAsNothingIsSkippedWithItsPause() async throws {
        let chapter = PlannedChapter(title: "T", chunks: [Chunk(text: "   "), Chunk(text: "Áno.")])
        let narrator = CountingNarrator(), s = try spool()
        var counted: [Int] = []
        try await ChapterRenderer.render(chapter, language: "sk", narrator: narrator, lengthScale: 1,
                                         into: s, spoken: { counted.append($0) })
        XCTAssertEqual(narrator.said.count, 2)
        XCTAssertEqual(counted, [4])
        s.remove()
    }

    func testPlanMatchesTheSidecarTotals() {
        let chapters = [Chapter(title: "A", text: "Prvá veta. Druhá veta.\n\nNový odsek."), Chapter(title: "B", text: "")]
        let plan = ChapterRenderer.plan(chapters, language: "sk")
        XCTAssertEqual(plan.chapters.map(\.title), ["A", "B"])
        XCTAssertEqual(plan.chapters[0].chunks, Chunking.chunkText(chapters[0].text, language: "sk"))
        XCTAssertEqual(plan.totalCharacters, plan.chapters[0].chunks.map { PyText.count($0.text) }.reduce(0, +))
        XCTAssertEqual(ChapterRenderer.plan([Chapter(title: "B", text: "")], language: "sk").totalCharacters, 1)
    }

    func testRenderingKeepsOnlyOneChunkInMemory() async throws {
        let long = (1...2000).map { "Toto je veta číslo \($0)." }.joined(separator: " ")
        let chapter = ChapterRenderer.plan([Chapter(title: "Dlhá", text: long)], language: "sk").chapters[0]
        let narrator = CountingNarrator(), s = try spool()
        try await ChapterRenderer.render(chapter, language: "sk", narrator: narrator, lengthScale: 1,
                                         into: s, spoken: { _ in })
        XCTAssertGreaterThan(s.sampleCount, 40_000)
        XCTAssertLessThanOrEqual(narrator.largestCall, Chunking.maxSentenceCharacters)
        s.remove()
    }

    func testCancellingStopsBetweenChunks() async throws {
        let chapter = ChapterRenderer.plan([Chapter(title: "T", text: "Jedna. Dva. Tri.")], language: "sk").chapters[0]
        let s = try spool()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await ChapterRenderer.render(chapter, language: "sk", narrator: CountingNarrator(),
                                             lengthScale: 1, into: s, spoken: { _ in })
        }
        do { try await task.value; XCTFail("expected cancellation") } catch { XCTAssertTrue(error is CancellationError) }
        s.remove()
    }
}
```

The first test's pause numbers come from the fixture's `silence_samples` (0.45 → 9922, 0.30 → 6615, 0.55 → 12127). Read them from `AudioReference` rather than trusting this plan's arithmetic, if they differ.

- [ ] **Step 2: Run them to verify they fail**

Run: `cd kit && swift test --filter ChapterRendererTests 2>&1 | tail -5`
Expected: build failure, `cannot find type 'Narrator' in scope`.

- [ ] **Step 3: Implement**

```swift
import Foundation

public protocol Narrator: AnyObject {
    var sampleRate: Int { get }
    func say(_ text: String, lengthScale: Float) async throws -> [Float]
}

public struct PlannedChapter: Sendable {
    public let title: String
    public let chunks: [Chunk]
    public init(title: String, chunks: [Chunk]) { self.title = title; self.chunks = chunks }
}

/// One chapter's speech, chunk by chunk, into a spool on disk (sidecar._synthesise).
public enum ChapterRenderer {
    public static func plan(_ chapters: [Chapter], language: String) -> (chapters: [PlannedChapter], totalCharacters: Int) {
        let planned = chapters.map { PlannedChapter(title: $0.title, chunks: Chunking.chunkText($0.text, language: language)) }
        let total = planned.flatMap(\.chunks).reduce(0) { $0 + PyText.count($1.text) }
        return (planned, max(total, 1))
    }

    public static func render(_ chapter: PlannedChapter, language: String, narrator: Narrator,
                              lengthScale: Float, into spool: PCMSpool, spoken: (Int) -> Void) async throws {
        let chunks = [Narration.titleChunk(chapter.title)] + chapter.chunks
        for (position, chunk) in chunks.enumerated() {
            try Task.checkCancellation()
            let text = Speech.speak(PyText.strip(chunk.text.replacingOccurrences(of: "\n", with: " ")), language: language)
            guard !text.isEmpty else { continue }
            try spool.append(try await narrator.say(text, lengthScale: lengthScale))
            let isTitle = position == 0
            try spool.appendSilence(Narration.silence(seconds: Narration.pauseAfter(chunk, isTitle: isTitle),
                                                      sampleRate: narrator.sampleRate))
            if !isTitle { spoken(PyText.count(chunk.text)) }
        }
    }
}
```

The loop stays `for` because of the `await` and the early `continue` (an early-exit loop with side effects, allowed by AGENTS.md). Add that one-line comment. Add `extension Speaker: Narrator {}` in `Speaker.swift`. Its `say(_:lengthScale:)` already has the right signature; drop the default argument if the protocol requires it.

- [ ] **Step 4: Run them to verify they pass**

Run: `cd kit && swift test --filter ChapterRendererTests 2>&1 | tail -5`
Expected: 5 pass.

- [ ] **Step 5: Commit**

```bash
git add kit/Sources/AudiobookifyKit/Narration/ChapterRenderer.swift kit/Sources/AudiobookifyKit/Voice/Speaker.swift kit/Tests/AudiobookifyKitTests/ChapterRendererTests.swift
git commit -m "feat(kit): a chapter spoken as the Mac speaks it, title first, straight to disk"
```

---

### Task 6: Manifest and publishing a finished folder

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Library/Manifest.swift`
- Test: `kit/Tests/AudiobookifyKitTests/ManifestTests.swift`

**Interfaces:**
- Consumes: `LibraryNames` (Task 1), `AudioReference.load().manifest` (Task 1).
- Produces:
  - `public struct Manifest: Codable, Equatable, Sendable { version: Int; id: String; title: String; author: String; language: String; kind: String; chapters: [ManifestChapter]; totalSeconds: Double; created: String }`, with coding key `total_seconds`.
  - `public struct ManifestChapter: Codable, Equatable, Sendable { title: String; seconds: Double }`
  - `public static let fileName = "audiobook.json"`
  - `public static func make(title:author:language:kind:chapters: [(title: String, seconds: Double)], now: Date = Date(), id: String = newID()) -> Manifest`
  - `public func write(into folder: URL) throws`
  - `public static func newID() -> String`: 32 lowercase hex characters from a UUID with the dashes removed, as `uuid4().hex` gives.
  - `public enum Publisher { public static func publish(_ built: URL, into library: URL, name: String) throws -> URL }`: moves `built` to `LibraryNames.uniqueFolder(in: library, name: name)` and returns where it landed.

- [ ] **Step 1: Write the failing tests**

```swift
import XCTest
@testable import AudiobookifyKit

final class ManifestTests: XCTestCase {
    func testWritesWhatTheMacWrites() throws {
        let mac = AudioReference.load().manifest
        let ours = Manifest.make(title: mac.title, author: mac.author, language: mac.language, kind: mac.kind,
                                 chapters: mac.chapters.map { ($0.title, $0.seconds) },
                                 now: ISO8601DateFormatter().date(from: mac.created.replacingOccurrences(of: "+00:00", with: "Z"))!,
                                 id: mac.id)
        XCTAssertEqual(ours, mac)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try ours.write(into: folder)
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appendingPathComponent("audiobook.json"))) as! [String: Any]
        XCTAssertEqual(Set(json.keys), ["version", "id", "title", "author", "language", "kind", "chapters", "total_seconds", "created"])
    }

    func testSecondsAreRoundedAndSummed() {
        let m = Manifest.make(title: "T", author: "A", language: "sk", kind: "chapters",
                              chapters: [("a", 1.004), ("b", 2.126)])
        XCTAssertEqual(m.chapters.map(\.seconds), [1.0, 2.13])
        XCTAssertEqual(m.totalSeconds, 3.13)
    }

    func testCreatedIsUTCWithAnOffset() {
        let m = Manifest.make(title: "T", author: "A", language: "sk", kind: "single", chapters: [],
                              now: Date(timeIntervalSince1970: 1_790_000_000.7))
        XCTAssertEqual(m.created, "2026-09-21T14:13:20+00:00")
    }

    func testIDsAreNewAndHex() {
        let a = Manifest.newID(), b = Manifest.newID()
        XCTAssertNotEqual(a, b)
        XCTAssertNotNil(a.range(of: "^[0-9a-f]{32}$", options: .regularExpression))
    }

    func testPublishingNeverOverwritesABook() throws {
        let library = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: library.appendingPathComponent("Povesti"), withIntermediateDirectories: true)
        let built = library.appendingPathComponent(".Povesti-1-working/book")
        try FileManager.default.createDirectory(at: built, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: built.appendingPathComponent("01 Úvod.m4a"))
        let landed = try Publisher.publish(built, into: library, name: "Povesti")
        XCTAssertEqual(landed.lastPathComponent, "Povesti (2)")
        XCTAssertTrue(FileManager.default.fileExists(atPath: landed.appendingPathComponent("01 Úvod.m4a").path))
    }

    func testChaptersWithTheSameTitleStayApart() {
        XCTAssertNotEqual(LibraryNames.chapterFileName(index: 1, title: "Kapitola"),
                          LibraryNames.chapterFileName(index: 2, title: "Kapitola"))
    }
}
```

The `created` expectation was checked with Python: `datetime.fromtimestamp(1790000000.7, timezone.utc).isoformat(timespec='seconds')` is `2026-09-21T14:13:20+00:00`.

- [ ] **Step 2: Run them to verify they fail**

Run: `cd kit && swift test --filter ManifestTests 2>&1 | tail -5`
Expected: build failure, `cannot find 'Manifest' in scope`.

- [ ] **Step 3: Implement**

- Rounding: `(value * 100).rounded() / 100`. `totalSeconds` rounds the sum of the unrounded seconds, as `write_manifest` rounds `total_seconds` once.
- `created`: a `DateFormatter` with `en_US_POSIX`, UTC, `"yyyy-MM-dd'T'HH:mm:ssxxx"`. `xxx` gives `+00:00`. Seconds are truncated, as `timespec="seconds"` does.
- `write(into:)`: a `JSONEncoder` with `.prettyPrinted`, `.withoutEscapingSlashes` and `.sortedKeys`; key order does not matter to `read_entry`. It writes atomically.
- `Publisher.publish`: `FileManager.moveItem`.

- [ ] **Step 4: Run them to verify they pass**

Run: `cd kit && swift test --filter ManifestTests 2>&1 | tail -5`
Expected: 6 pass. Then prove the Mac reads a Swift manifest, using the folder `testWritesWhatTheMacWrites` wrote (print its path once):

Run: `cd cli && .venv/bin/python -c "import sys; from pathlib import Path; from audiobookify.library import read_entry; print(read_entry(Path(sys.argv[1])))" <folder>`
Expected: `None`, because the folder holds no audio. Then `touch <folder>/01\ a.m4a` and run it again. Expected: a `LibraryEntry` with the title and both chapters.

- [ ] **Step 5: Commit**

```bash
git add kit/Sources/AudiobookifyKit/Library/Manifest.swift kit/Tests/AudiobookifyKitTests/ManifestTests.swift
git commit -m "feat(kit): the Mac's manifest, and publishing that never overwrites a book"
```

---

### Task 7: Converter (the whole book, progress, cancel, plain errors)

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Conversion/Converter.swift`
- Create: `kit/Sources/AudiobookifyKit/Conversion/PlainError.swift`
- Test: `kit/Tests/AudiobookifyKitTests/ConverterTests.swift`

**Interfaces:**
- Consumes: everything above; `BookText.selectChapters`, `Language.normaliseCode`, `ReadingError` (M1); `Speaker(modelURL:phonemizer:)`, `Phonemizer.shared()` (M0).
- Produces:
  - `public struct ConversionRequest: Sendable { book: Book; chapters: [Int]?; language: String?; speed: SpeedPreset; singleFile: Bool }`
  - `public struct ConversionProgress: Equatable, Sendable { fraction: Double; secondsRemaining: Double?; message: String }`. The message is `"Reading <chapter title>"`, `"Reading"` or `"Getting the voice ready"`, as the sidecar has it.
  - `public struct ConvertedBook: Sendable { folder: URL; files: [URL]; manifest: Manifest }`
  - `public protocol PlainError: Error { var message: String { get }; var suggestion: String { get } }`
  - `public enum ConversionError: PlainError, Equatable { case voiceMissing, audioNotSaved }`
  - `extension ReadingError: PlainError`
  - `public enum Voices { public static let forLanguage = ["sk": "sk_SK-lili-medium", "en": "en_US-lessac-medium"]; public static func modelURL(language: String, in directory: URL) throws -> URL /* throws voiceMissing */ }`
  - `public final class Converter { public init(library: URL, workingRoot: URL? = nil, narrator: @escaping (String) async throws -> Narrator, clock: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime }, jobID: String = Manifest.newID()); public func convert(_ request: ConversionRequest, progress: @escaping (ConversionProgress) -> Void) async throws -> ConvertedBook }`
  - `public static func onDeviceNarrator(voices: URL) -> (String) async throws -> Narrator`: loads a `Speaker` for the language's voice with `Phonemizer.shared()`.

Wording (from `errors.py` and `sidecar.py`; the scanned sentence is new):

| Case | message | suggestion |
|---|---|---|
| `voiceMissing` | The reading voice hasn't finished downloading yet. | Connect to the internet and open the app once to finish setting it up. After that, books can be made without a connection. |
| `audioNotSaved` | The audio couldn't be saved. | Make sure there's enough free space on the disk, then try again. |
| `.drmProtected` | This book is copy-protected, so it can't be opened. | Books bought from most stores are protected this way. Try a book you downloaded as a plain file, or one from your own library. |
| `.unreadableFile` | This file looks damaged and can't be read. | Try downloading or copying it again, then add it once more. |
| `.noTextFound` | No readable words were found in this book. | If it's a book made of scanned photos of pages, the pages may be too blurry to read. Try a clearer copy. |
| `.noChaptersChosen` | No chapters were chosen, so there's nothing to read. | Tick at least one chapter, then try again. |
| `.scannedNotSupported` | This book is made of photos of pages, which only the Mac can read. | Open it in Audiobookify on your Mac instead. |

- [ ] **Step 1: Write the failing tests**

```swift
import AVFoundation
import XCTest
@testable import AudiobookifyKit

private final class ToneNarrator: Narrator {
    let sampleRate = 22050
    var failAfter: Int?
    private var calls = 0
    func say(_ text: String, lengthScale: Float) async throws -> [Float] {
        calls += 1
        if let failAfter, calls > failAfter { throw CancellationError() }
        return (0..<(PyText.count(text) * 200)).map { Float(0.8 * sin(Double($0) * 0.13)) }
    }
}

final class ConverterTests: XCTestCase {
    private var library: URL!
    override func setUp() {
        library = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }
    private func book() -> Book {
        Book(title: "Povesti: zväzok 1", author: "Pavol Dobšinský",
             chapters: [Chapter(title: "Úvod", text: "Prvá veta. Druhá veta.\n\nNový odsek."),
                        Chapter(title: "Soľ nad zlato", text: "Bol raz jeden kráľ.")], language: "sk")
    }
    private func converter(_ narrator: ToneNarrator = ToneNarrator(), clock: @escaping () -> Double = { 0 }) -> Converter {
        Converter(library: library, narrator: { _ in narrator }, clock: clock, jobID: "job1")
    }
    private func visible() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: library.path).sorted()
    }

    func testChaptersBecomeNumberedFilesAndAManifest() async throws {
        let result = try await converter().convert(
            ConversionRequest(book: book(), chapters: nil, language: nil, speed: .normal, singleFile: false),
            progress: { _ in })
        XCTAssertEqual(result.folder.lastPathComponent, "Povesti zväzok 1")
        XCTAssertEqual(result.files.map(\.lastPathComponent), ["01 Úvod.m4a", "02 Soľ nad zlato.m4a"])
        XCTAssertEqual(result.manifest.kind, "chapters")
        XCTAssertEqual(result.manifest.chapters.map(\.title), ["Úvod", "Soľ nad zlato"])
        XCTAssertEqual(try visible(), ["Povesti zväzok 1"])
        let saved = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: result.folder.appendingPathComponent("audiobook.json")))
        XCTAssertEqual(saved, result.manifest)
    }

    func testOneFileHasAChapterPerChapter() async throws {
        let result = try await converter().convert(
            ConversionRequest(book: book(), chapters: nil, language: nil, speed: .normal, singleFile: true),
            progress: { _ in })
        XCTAssertEqual(result.files.map(\.lastPathComponent), ["Povesti zväzok 1.m4b"])
        XCTAssertEqual(result.manifest.kind, "single")
        let groups = try await AVURLAsset(url: result.files[0]).loadChapterMetadataGroups(bestMatchingPreferredLanguages: ["sk"])
        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(groups[1].timeRange.start.seconds, result.manifest.chapters[0].seconds, accuracy: 0.02)
    }

    func testEachChapterIsBroughtToTheTargetLoudness() async throws {
        let result = try await converter().convert(
            ConversionRequest(book: book(), chapters: nil, language: nil, speed: .normal, singleFile: false),
            progress: { _ in })
        let file = try AVAudioFile(forReading: result.files[0])
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: buffer)
        var meter = LoudnessMeter(sampleRate: 22050)
        meter.add(Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))))
        let m = meter.measurement
        // A 0.8 sine is loud enough that the peak cap cannot bind: the gain alone decides.
        XCTAssertEqual(m.integrated, -18, accuracy: 0.5)
        XCTAssertLessThanOrEqual(m.truePeakDB, -2.7)
    }

    func testChosenChaptersAndLanguageAreHonoured() async throws {
        let result = try await converter().convert(
            ConversionRequest(book: book(), chapters: [1], language: "EN", speed: .faster, singleFile: false),
            progress: { _ in })
        XCTAssertEqual(result.manifest.chapters.map(\.title), ["Soľ nad zlato"])
        XCTAssertEqual(result.manifest.language, "en")
    }

    func testNoChaptersChosenIsAPlainError() async throws {
        do {
            _ = try await converter().convert(
                ConversionRequest(book: book(), chapters: [], language: nil, speed: .normal, singleFile: false),
                progress: { _ in })
            XCTFail("expected an error")
        } catch let error as PlainError {
            XCTAssertEqual(error.message, "No chapters were chosen, so there's nothing to read.")
        }
    }

    func testProgressRisesToOneAndNamesTheChapter() async throws {
        var now = 0.0
        var seen: [ConversionProgress] = []
        _ = try await converter(clock: { now += 1; return now }).convert(
            ConversionRequest(book: book(), chapters: nil, language: nil, speed: .normal, singleFile: false),
            progress: { seen.append($0) })
        XCTAssertEqual(seen.first?.message, "Getting the voice ready")
        XCTAssertTrue(seen.contains { $0.message == "Reading Soľ nad zlato" })
        XCTAssertEqual(seen.last?.fraction, 1)
        XCTAssertEqual(seen.map(\.fraction), seen.map(\.fraction).sorted())
    }

    func testCancellingLeavesNothingBehind() async throws {
        let narrator = ToneNarrator(); narrator.failAfter = 3
        do {
            _ = try await converter(narrator).convert(
                ConversionRequest(book: book(), chapters: nil, language: nil, speed: .normal, singleFile: false),
                progress: { _ in })
            XCTFail("expected cancellation")
        } catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertEqual(try visible().filter { !$0.hasPrefix(".") }, [])
        XCTAssertEqual(try visible(), [])
    }

    func testAFailedWriteLeavesNothingBehind() async throws {
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        // A file where the working folder must go makes every write fail.
        try Data().write(to: library.appendingPathComponent(".Povesti zväzok 1-job1-working"))
        do {
            _ = try await converter().convert(
                ConversionRequest(book: book(), chapters: nil, language: nil, speed: .normal, singleFile: false),
                progress: { _ in })
            XCTFail("expected an error")
        } catch { XCTAssertEqual(error as? ConversionError, .audioNotSaved) }
        XCTAssertEqual(try visible().filter { !$0.hasPrefix(".") }, [])
    }

    func testAMissingVoiceIsAPlainError() throws {
        let empty = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        XCTAssertThrowsError(try Voices.modelURL(language: "sk", in: empty)) {
            XCTAssertEqual($0 as? ConversionError, .voiceMissing)
        }
    }

    func testErrorWordingHasNoJargon() {
        let all: [PlainError] = [ConversionError.voiceMissing, ConversionError.audioNotSaved,
                                 ReadingError.drmProtected, ReadingError.unreadableFile, ReadingError.noTextFound,
                                 ReadingError.noChaptersChosen, ReadingError.scannedNotSupported]
        let banned = ["onnx", "piper", "espeak", "aac", "m4a", "m4b", "pcm", "json", "error", "file path", "sk_SK"]
        for e in all {
            XCTAssertFalse(e.message.isEmpty || e.suggestion.isEmpty)
            banned.forEach { XCTAssertFalse((e.message + e.suggestion).lowercased().contains($0.lowercased()), $0) }
        }
    }
}
```

For `testAFailedWriteLeavesNothingBehind`, the pre-existing blocking file is removed by the converter's cleanup, which removes whatever sits at the working path. That is acceptable: the name is the converter's own. Record this in the ledger.

- [ ] **Step 2: Run them to verify they fail**

Run: `cd kit && swift test --filter ConverterTests 2>&1 | tail -5`
Expected: build failure, `cannot find 'Converter' in scope`.

- [ ] **Step 3: Implement**

`Converter.convert`, in the sidecar's order:

1. Apply the language override: `request.language.flatMap(Language.normaliseCode)` replaces `book.language`.
2. `BookText.selectChapters(book.chapters, chosen: request.chapters)`, which throws `.noChaptersChosen`.
3. Report `"Getting the voice ready"` at fraction 0. Get the narrator with `try await narrator(language)`, then `lengthScale = request.speed.lengthScale`.
4. `ChapterRenderer.plan(...)`.
5. Create the working folder `workingRoot ?? library` / `LibraryNames.workingFolderName(bookTitle:jobID:)`, and inside it `book/` and `pcm/`. From here, a `defer` removes the working folder whatever happens.
6. Render each chapter into `pcm/NNN.pcm` (3 digits, as the Mac names its WAVs). Track `done` characters through `spoken`. Report at most every 0.25 s of `clock()` as `Progress(charactersDone:charactersTotal:elapsedSeconds:)`, with the message `"Reading \(title)"`. Elapsed is measured from the start of step 6.
7. Write the audio into `book/`:
   - **chapters:** for each spool, `AudioFileWriter.write([spool], gain: Loudness.gain(for: spool.loudness), …)` named `LibraryNames.chapterFileName(index:title:)`, with tags title = chapter title, album = book title, artist = author and track (i, n);
   - **single:** one write of all spools, with gain from `spools.map(\.loudness).reduce(.empty) { $0.combined(with: $1) }`, marks built from cumulative `spool.seconds`, the cover and cover MIME from the book, named `LibraryNames.joinedFileName`.
8. `Manifest.make(kind: singleFile ? "single" : "chapters", chapters: zip(titles, spools.map(\.seconds)))`, then `.write(into: book/)`.
9. `Publisher.publish(book/, into: library, name: LibraryNames.slug(book.title))`. The `defer` then removes the working folder. After that, report fraction 1 with the message `"Reading \(last title)"` (the sidecar's final report), and return.

Errors:
- `CancellationError` passes through unchanged.
- `ReadingError` and `ConversionError` pass through.
- Any other error from steps 5–9 (file system or `AudioWriteError`) becomes `ConversionError.audioNotSaved`.

`onDeviceNarrator(voices:)` returns a closure that calls `Voices.modelURL` and then `try await Speaker(modelURL:phonemizer: try Phonemizer.shared())`. It caches one `Speaker` per language in an actor-isolated dictionary, as the sidecar keeps `self._local.speakers`.

- [ ] **Step 4: Run them to verify they pass**

Run: `cd kit && swift test --filter ConverterTests 2>&1 | tail -5`
Expected: 10 pass.

- [ ] **Step 5: Add and run one test with the real Slovak voice**

```swift
func testTheRealSlovakVoiceMakesABook() async throws {
    let converter = Converter(library: library, narrator: Converter.onDeviceNarrator(voices: VoiceReference.voicesDirectory))
    let result = try await converter.convert(
        ConversionRequest(book: book(), chapters: [0], language: nil, speed: .normal, singleFile: false),
        progress: { _ in })
    XCTAssertGreaterThan(result.manifest.chapters[0].seconds, 2)
}
```

Run: `cd kit && swift test --filter testTheRealSlovakVoiceMakesABook 2>&1 | tail -5`
Expected: pass. The M0 voice tests already require the voices in `~/Library/Application Support/Audiobookify/voices`.

- [ ] **Step 6: Commit**

```bash
git add kit/Sources/AudiobookifyKit/Conversion kit/Tests/AudiobookifyKitTests/ConverterTests.swift
git commit -m "feat(kit): a whole book converted on the device, with progress, cancel and plain errors"
```

---

### Task 8: Compare with the Mac on real books, and record the results

**Files:**
- Modify: `kit/Package.swift` (add the executable target `abk-convert`, depending on `AudiobookifyKit`)
- Create: `kit/Sources/abk-convert/main.swift`
- Create: `fixtures/audio/compare.sh`
- Create: `docs/superpowers/specs/2026-09-29-ios-m2-results.md`
- Modify: `CLAUDE.md` (layout line for `kit/`, commands, test counts, one "Facts" entry on loudness), `AGENTS.md` (only if it lists kit commands)

**Interfaces:**
- Consumes: `Reader.read`, `Converter`, `Converter.onDeviceNarrator`, `SpeedPreset.resolve`.
- Produces: `swift run -c release abk-convert <book> --out <dir> [--single] [--speed slower|normal|faster]`, printing the finished folder.

- [ ] **Step 1: Write the command**

```swift
import AudiobookifyKit
import Foundation

let arguments = Array(CommandLine.arguments.dropFirst())
guard let input = arguments.first, let outIndex = arguments.firstIndex(of: "--out"), outIndex + 1 < arguments.count else {
    FileHandle.standardError.write(Data("usage: abk-convert <book> --out <dir> [--single] [--speed normal]\n".utf8))
    exit(2)
}
let speed = arguments.firstIndex(of: "--speed").map { SpeedPreset.resolve(arguments[$0 + 1]) } ?? .normal
let voices = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/Audiobookify/voices")
let converter = Converter(library: URL(fileURLWithPath: arguments[outIndex + 1]),
                          narrator: Converter.onDeviceNarrator(voices: voices))
do {
    let book = try Reader.read(URL(fileURLWithPath: input))
    let result = try await converter.convert(
        ConversionRequest(book: book, chapters: nil, language: nil, speed: speed, singleFile: arguments.contains("--single")),
        progress: { FileHandle.standardError.write(Data("\(Int($0.fraction * 100))% \($0.message)\n".utf8)) })
    print(result.folder.path)
} catch let error as PlainError {
    FileHandle.standardError.write(Data("\(error.message) \(error.suggestion)\n".utf8))
    exit(1)
}
```

Add `.executableTarget(name: "abk-convert", dependencies: ["AudiobookifyKit"], swiftSettings: [.swiftLanguageMode(.v5)])` to `Package.swift`.

Run: `cd kit && swift build -c release --product abk-convert 2>&1 | tail -2`
Expected: `Build complete!`

- [ ] **Step 2: Write the comparison script**

`fixtures/audio/compare.sh`:
- converts `samples/slovak.epub` and `fixtures/reading/books/ukazka.md` with the Mac CLI (`cli/.venv/bin/python -m audiobookify.cli <book> --out <tmp>/mac`, and `--m4b` for the joined run);
- converts the same books with `abk-convert` into `<tmp>/ios`, with and without `--single`;
- for every output file, prints `ffprobe` codec, sample rate, channels and duration, and `ffmpeg -af ebur128=peak=true` integrated loudness and true peak;
- for joined files, prints the chapter count and chapter start times from `ffprobe -show_chapters`;
- prints both manifests' chapter titles and seconds side by side.

The script uses `set -euo pipefail` and writes nothing outside its `mktemp -d` folder.

- [ ] **Step 3: Run it and check the acceptance numbers**

Run: `bash fixtures/audio/compare.sh 2>&1 | tee /tmp/…/compare.txt | tail -40` (use the scratchpad for the copy)

Expected, for every book:
- iPhone files are `aac`, `22050`, `1` channel;
- chapter titles are identical and in the same order;
- chapter seconds are within 5% of the Mac's (Piper's noise makes each run differ slightly);
- the joined file has one chapter mark per chapter, each within 0.05 s of the manifest's running total;
- integrated loudness is within ±1 LU of −18, and within ±1 LU of the Mac's file for the same chapter;
- true peak ≤ −2.7 dBTP (AAC overshoot allowance over the −3 target).

Any miss is a finding for systematic debugging, not a number to write down.

- [ ] **Step 4: Measure memory on a long chapter**

Run: `/usr/bin/time -l kit/.build/release/abk-convert samples/<the longest sample book> --out <scratchpad>/mem 2>&1 | grep "maximum resident"`
Expected: well under 500 MB, and not growing with the chapter length. Compare against a short book: the difference should be the voice, not the audio.

- [ ] **Step 5: Write the results**

`docs/superpowers/specs/2026-09-29-ios-m2-results.md`: a table per book (Mac vs iPhone: duration, LUFS, true peak, chapters), the peak memory, and a list of what still needs the phone (speed on the device, heat). Numbers only from the runs above.

Update `CLAUDE.md`:
- the `kit/` layout line: add `Audio/`, `Narration/`, `Library/`, `Conversion/`;
- the kit commands: `swift run -c release abk-convert …` and `bash fixtures/audio/compare.sh`;
- the kit test count, from the final `swift test` run;
- one "Facts" entry: *The kit's loudness is one measured gain, not loudnorm.* Piper output peaks at 0 dBFS and measures about −14.7 LUFS, so the −3 dBTP cap rarely binds. Include the measured Mac vs iPhone numbers from the results file.

- [ ] **Step 6: Full suites and commit**

Run: `cd kit && swift test 2>&1 | tail -3` and `cd cli && .venv/bin/python -m pytest tests -q 2>&1 | tail -2`
Expected: both pass (Python unchanged; the known flaky `test_books_beyond_the_worker_count_report_themselves_as_waiting` is re-run once if it fails).

```bash
git add kit/Package.swift kit/Sources/abk-convert fixtures/audio/compare.sh docs/superpowers/specs/2026-09-29-ios-m2-results.md CLAUDE.md AGENTS.md
git commit -m "feat(kit): convert from the command line; iPhone audio compared with the Mac"
```
