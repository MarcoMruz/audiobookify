# Resume Mid-Chapter Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A paused or relaunched book carries on from the last chunk it finished, not from 0 %.

**Architecture:**
- The kit's `Converter` keeps its working folder on a cancel and writes `resume.json` after every chunk.
- On the next run with the same working folder, it skips finished chapters and reopens the chapter in progress, cutting its PCM back to the checkpoint and re-measuring its loudness.
- It then carries on from the next chunk.
- The app gives each queued book a stable working folder inside `Queue/<id>/`.

**Tech Stack:** Swift 5 mode, kit (SwiftPM, XCTest), iPhone app (XcodeGen).

**Spec:** `docs/superpowers/specs/2026-09-30-ios-background-conversion-design.md`, section "Addendum, 2026-09-30: a paused book carries on where it stopped".

## Global Constraints

- The Python converter stays the reference for *what* is said. Resuming must not change the chunks, pauses or chapter titles, only skip what is already on disk.
- One checkpoint file, `resume.json`, written atomically (`Data.write(options: .atomic)`).
- Loudness after a resume is within 0.1 LU of an uninterrupted run.
- A checkpoint that doesn't fit is discarded silently, and the book starts from the beginning.
- The in-app Stop still removes everything; only a pause keeps the work.
- Commits are local only, and end with the two attribution lines. Functional iteration, no `void f()`, no skipped tests.

Commands:
- Kit: `cd kit && swift test --filter <Class>`; full: `cd kit && swift test`.
- App unit: `cd ios/Audiobookify && xcodebuild test -project Audiobookify.xcodeproj -scheme "Audiobookify iPhone" -destination 'id=AFD972A4-7A7D-407A-87E6-A696A69B22F4' -derivedDataPath build [-only-testing:AudiobookifyTests/<Class>]`.

## Review Focus

1. **Killed between writing a chunk's samples and its checkpoint:** the spool on disk is longer than the checkpoint and is cut back, so no chunk is doubled. Pinned in Task 1, `testReopeningCutsBackToTheCheckpoint`.
2. **Paused during a chapter's title chunk (position 0):** it resumes at position 0, never skipping the title. Task 3, `testResumingAtTheStartOfAChapterSaysItsTitle`.
3. **Paused after the last chunk but before the chapter file is written:** the chapter is finished from its spool, not spoken again. Task 4, `testAPauseBeforeTheChapterFileIsWrittenFinishesItFromTheSpool`.
4. **A checkpoint from another plan** (different chapter or chunk counts): it starts over. Task 2, `testACheckpointFromAnotherPlanDoesNotFit`.
5. **Time left right after a resume:** not over-optimistic. Task 4, `testTimeLeftCountsOnlyWhatWasSpokenSinceTheResume`.

---

### Task 1: A spool can be reopened at a checkpoint

**Files:**
- Modify: `kit/Sources/AudiobookifyKit/Audio/PCMSpool.swift`
- Test: `kit/Tests/AudiobookifyKitTests/PCMSpoolTests.swift`

**Interfaces:**
- Produces: `public static func reopen(url: URL, sampleRate: Int, keeping samples: Int) throws -> PCMSpool`
  - cuts the file to `samples × 2` bytes;
  - measures loudness over the kept samples;
  - leaves the spool open for `append`.
  - Throws when the file holds fewer samples than asked.

- [ ] **Step 1: Failing tests**

```swift
    private func tone(_ count: Int) -> [Float] { (0..<count).map { Float(0.6 * sin(Double($0) * 0.11)) } }

    func testReopeningKeepsTheSamplesAndTheLoudness() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm")
        let whole = try PCMSpool(url: url, sampleRate: 22050)
        try whole.append(tone(44_100))
        try whole.finish()
        let expected = whole.loudness.integratedLUFS
        let reopened = try PCMSpool.reopen(url: url, sampleRate: 22050, keeping: 44_100)
        XCTAssertEqual(reopened.sampleCount, 44_100)
        XCTAssertEqual(reopened.loudness.integratedLUFS, expected, accuracy: 0.1)
        try reopened.append(tone(100))
        try reopened.finish()
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int, (44_100 + 100) * 2)
    }

    func testReopeningCutsBackToTheCheckpoint() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm")
        let spool = try PCMSpool(url: url, sampleRate: 22050)
        try spool.append(tone(1_000))
        try spool.finish()
        let reopened = try PCMSpool.reopen(url: url, sampleRate: 22050, keeping: 600)
        try reopened.finish()
        XCTAssertEqual(reopened.sampleCount, 600)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int, 1_200)
    }

    func testReopeningPastTheEndIsRefused() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm")
        let spool = try PCMSpool(url: url, sampleRate: 22050)
        try spool.append(tone(10))
        try spool.finish()
        XCTAssertThrowsError(try PCMSpool.reopen(url: url, sampleRate: 22050, keeping: 11))
    }
```

Check the real property name for integrated loudness in `LoudnessMeasurement` (`Loudness.swift`) and use it. If it's named differently, record a ruling.

- [ ] **Step 2: Run, expect FAIL** ("no member 'reopen'"). `cd kit && swift test --filter PCMSpoolTests`
- [ ] **Step 3: Implement**

```swift
    /// A spool from an earlier run, cut back to the last checkpoint and measured again:
    /// anything written after the checkpoint was never recorded as done.
    public static func reopen(url: URL, sampleRate: Int, keeping samples: Int) throws -> PCMSpool {
        let size = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        guard size >= samples * MemoryLayout<Int16>.size else { throw CocoaError(.fileReadCorruptFile) }
        let handle = try FileHandle(forUpdating: url)
        try handle.truncate(atOffset: UInt64(samples * MemoryLayout<Int16>.size))
        try handle.close()
        let spool = try PCMSpool(existing: url, sampleRate: sampleRate)
        spool.blocks(of: 65_536).forEach { spool.meter.add($0); spool.sampleCount += $0.count }
        spool.writer = try FileHandle(forWritingTo: url)
        try spool.writer?.seekToEnd()
        return spool
    }

    /// Opens a file without emptying it; only `reopen` uses this.
    private init(existing url: URL, sampleRate: Int) throws {
        self.url = url
        self.sampleRate = sampleRate
        meter = LoudnessMeter(sampleRate: sampleRate)
    }
```

`blocks(of:)` opens its own reader and never reads while `writer` is nil, so reading before the writer is attached is safe.

- [ ] **Step 4: Run, expect PASS.** Then `cd kit && swift test --filter PCMSpool`.
- [ ] **Step 5: Mutation.** Remove the `truncate`: `testReopeningCutsBackToTheCheckpoint` fails. Restore it.
- [ ] **Step 6: Commit** `feat(kit): a chapter's samples can be reopened at a checkpoint`

---

### Task 2: The checkpoint

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Conversion/ResumePoint.swift`
- Test: `kit/Tests/AudiobookifyKitTests/ResumePointTests.swift`

**Interfaces:**
- Produces:

```swift
public struct ResumePoint: Codable, Equatable, Sendable {
    public var finished: [Double]        // seconds of each finished chapter, in order
    public var chapter: Int              // the chapter in progress (== finished.count)
    public var position: Int             // the next chunk to speak in it (0 = its title; == its chunk count: all spoken)
    public var samples: Int              // samples of that chapter on disk at this checkpoint
    public var characters: Int           // characters spoken across the book so far
    public var shape: [Int]              // chunk count per chapter (title included), to recognise the plan
}
public enum ResumeFile {
    public static func read(_ folder: URL, fitting shape: [Int]) -> ResumePoint?
    public static func write(_ point: ResumePoint, to folder: URL) throws
}
```

- [ ] **Step 1: Failing tests**

```swift
import XCTest
@testable import AudiobookifyKit

final class ResumePointTests: XCTestCase {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let point = ResumePoint(finished: [12.5], chapter: 1, position: 3, samples: 4_410, characters: 220, shape: [4, 6])

    override func setUp() { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }

    func testACheckpointComesBackAsWritten() throws {
        try ResumeFile.write(point, to: folder)
        XCTAssertEqual(ResumeFile.read(folder, fitting: [4, 6]), point)
    }

    func testACheckpointFromAnotherPlanDoesNotFit() throws {
        try ResumeFile.write(point, to: folder)
        XCTAssertNil(ResumeFile.read(folder, fitting: [4, 7]))
        XCTAssertNil(ResumeFile.read(folder, fitting: [4]))
    }

    func testAFullySpokenChapterStillFits() throws {
        var done = point
        done.position = 6
        try ResumeFile.write(done, to: folder)
        XCTAssertEqual(ResumeFile.read(folder, fitting: [4, 6]), done)
    }

    func testACheckpointPointingPastTheBookDoesNotFit() throws {
        var wrong = point
        wrong.position = 7
        try ResumeFile.write(wrong, to: folder)
        XCTAssertNil(ResumeFile.read(folder, fitting: [4, 6]))
        wrong = point
        wrong.chapter = 2
        try ResumeFile.write(wrong, to: folder)
        XCTAssertNil(ResumeFile.read(folder, fitting: [4, 6]))
    }

    func testAnUnreadableCheckpointIsNoCheckpoint() throws {
        try Data("{".utf8).write(to: folder.appendingPathComponent("resume.json"))
        XCTAssertNil(ResumeFile.read(folder, fitting: [4, 6]))
        XCTAssertNil(ResumeFile.read(folder.appendingPathComponent("missing"), fitting: [4, 6]))
    }
}
```

- [ ] **Step 2: Run, expect FAIL to compile.** `cd kit && swift test --filter ResumePointTests`
- [ ] **Step 3: Implement**

```swift
import Foundation

/// How far a book got: what a later run needs to carry on without redoing anything
/// but the chunk that was being spoken.
public struct ResumePoint: Codable, Equatable, Sendable {
    public var finished: [Double]
    public var chapter: Int
    public var position: Int
    public var samples: Int
    public var characters: Int
    public var shape: [Int]

    public init(finished: [Double], chapter: Int, position: Int, samples: Int, characters: Int, shape: [Int]) {
        (self.finished, self.chapter, self.position, self.samples, self.characters, self.shape) =
            (finished, chapter, position, samples, characters, shape)
    }
}

public enum ResumeFile {
    static let name = "resume.json"

    /// Nil when there is none, it doesn't parse, or it belongs to another plan.
    public static func read(_ folder: URL, fitting shape: [Int]) -> ResumePoint? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(name)),
              let point = try? JSONDecoder().decode(ResumePoint.self, from: data),
              point.shape == shape, point.finished.count == point.chapter,
              shape.indices.contains(point.chapter), point.position <= shape[point.chapter],
              point.samples >= 0, point.characters >= 0 else { return nil }
        return point
    }

    public static func write(_ point: ResumePoint, to folder: URL) throws {
        try JSONEncoder().encode(point).write(to: folder.appendingPathComponent(name), options: .atomic)
    }
}
```

`position == shape[chapter]` means every chunk of that chapter is spoken, but its file (separate mode) or its place in the joined list (one file) is not done yet. A resume then speaks nothing more and finishes the chapter from its spool.

- [ ] **Step 4: Run, expect PASS.**
- [ ] **Step 5: Commit** `feat(kit): a checkpoint of how far a book got`

---

### Task 3: A chapter can be spoken from a chunk onward

**Files:**
- Modify: `kit/Sources/AudiobookifyKit/Narration/ChapterRenderer.swift`
- Test: `kit/Tests/AudiobookifyKitTests/ChapterRendererTests.swift`

**Interfaces:**
- Produces:
  - `ChapterRenderer.chunkCount(_ chapter: PlannedChapter) -> Int`: title plus chunks.
  - `render(_:language:narrator:lengthScale:into:from position: Int = 0, spoken: (Int) -> Void, reached: (Int) -> Void = { _ in })`
    - `reached(p)` is called after chunk `p` is fully in the spool, with its pause.
    - The next position to speak is `p + 1`.

- [ ] **Step 1: Failing tests** (append; reuse the file's existing fake narrator and planned-chapter helper. Read the file first. If it has none, add a narrator that records texts, like `ToneNarrator` in ConverterTests.)

```swift
    func testResumingSkipsTheChunksAlreadySpoken() async throws {
        let narrator = RecordingNarrator()
        let chapter = ChapterRenderer.plan([Chapter(title: "Úvod", text: "Prvá veta.\n\nDruhá veta.\n\nTretia veta.")], language: "sk").chapters[0]
        let spool = try PCMSpool(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), sampleRate: narrator.sampleRate)
        var reached: [Int] = []
        try await ChapterRenderer.render(chapter, language: "sk", narrator: narrator, lengthScale: 1, into: spool,
                                         from: 2, spoken: { _ in }, reached: { reached.append($0) })
        XCTAssertEqual(narrator.texts.count, ChapterRenderer.chunkCount(chapter) - 2)
        XCTAssertEqual(reached, Array(2..<ChapterRenderer.chunkCount(chapter)))
    }

    func testResumingAtTheStartOfAChapterSaysItsTitle() async throws {
        let narrator = RecordingNarrator()
        let chapter = ChapterRenderer.plan([Chapter(title: "Úvod", text: "Prvá veta.")], language: "sk").chapters[0]
        let spool = try PCMSpool(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), sampleRate: narrator.sampleRate)
        try await ChapterRenderer.render(chapter, language: "sk", narrator: narrator, lengthScale: 1, into: spool,
                                         from: 0, spoken: { _ in })
        XCTAssertTrue(narrator.texts.first?.contains("Úvod") ?? false)
    }
```

- [ ] **Step 2: Run, expect FAIL to compile.** `cd kit && swift test --filter ChapterRendererTests`
- [ ] **Step 3: Implement.** In `render`, iterate `chunks.enumerated().dropFirst(position)`, and call `reached(position)` after `appendSilence`. That includes chunks whose text is empty: call `reached` for them too, then `continue`, so positions always advance. Add `static func chunkCount(_ c: PlannedChapter) -> Int { c.chunks.count + 1 }`.
- [ ] **Step 4: Run, expect PASS**, plus the whole kit `swift test --filter Chapter` and `ConverterTests`, which are unchanged.
- [ ] **Step 5: Commit** `feat(kit): a chapter can be spoken from a given chunk onward`

---

### Task 4: The converter checkpoints and resumes

**Files:**
- Modify: `kit/Sources/AudiobookifyKit/Conversion/Converter.swift`
- Modify: `kit/Sources/AudiobookifyKit/Narration/Estimate.swift` (`charactersAtStart`)
- Test: `kit/Tests/AudiobookifyKitTests/ConverterResumeTests.swift`, `kit/Tests/AudiobookifyKitTests/EstimateTests.swift`

**Interfaces:**
- Consumes: Task 1 `PCMSpool.reopen`, Task 2 `ResumePoint` / `ResumeFile`, Task 3 `render(from:reached:)`, `chunkCount`.
- Produces:
  - Same `Converter.init`. A run with the same `workingRoot` and `jobID` as a cancelled one resumes it.
  - `ReadingProgress.init(charactersDone:charactersTotal:elapsedSeconds:charactersAtStart: Int = 0)`.

- [ ] **Step 1: Failing tests**

`EstimateTests` (append):
```swift
    func testTimeLeftCountsOnlyWhatWasSpokenSinceTheResume() {
        // 500 of 1000 were done before; 100 more in 10 s means 10 a second, so 40 s left.
        let resumed = ReadingProgress(charactersDone: 600, charactersTotal: 1000, elapsedSeconds: 10, charactersAtStart: 500)
        XCTAssertEqual(resumed.fraction, 0.6)
        XCTAssertEqual(resumed.secondsRemaining ?? -1, 40, accuracy: 0.001)
    }
```

`ConverterResumeTests.swift`:
```swift
import XCTest
@testable import AudiobookifyKit

/// Speaks tones; stops (as a pause does) after `stopAfter` calls, then speaks on again.
private final class PausingNarrator: Narrator {
    let sampleRate = 22050
    var stopAfter: Int?
    private(set) var texts: [String] = []
    func say(_ text: String, lengthScale: Float) async throws -> [Float] {
        if let stopAfter, texts.count >= stopAfter { throw CancellationError() }
        texts.append(text)
        return (0..<(PyText.count(text) * 200)).map { Float(0.8 * sin(Double($0) * 0.13)) }
    }
}

final class ConverterResumeTests: XCTestCase {
    private var library: URL!
    override func setUp() { library = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }

    private let book = Book(title: "Povesti", author: "A",
                            chapters: [Chapter(title: "Úvod", text: "Prvá veta.\n\nDruhá veta."),
                                       Chapter(title: "Soľ", text: "Bol raz kráľ.\n\nMal tri dcéry.\n\nNajmladšia bola múdra.")],
                            language: "sk")
    private func request(single: Bool = false) -> ConversionRequest {
        ConversionRequest(book: book, chapters: nil, language: nil, speed: .normal, singleFile: single)
    }
    private func converter(_ narrator: PausingNarrator, library: URL) -> Converter {
        Converter(library: library, workingRoot: self.library.appendingPathComponent("work"), narrator: { _ in narrator },
                  clock: { 0 }, jobID: "same")
    }

    private func straight(single: Bool) async throws -> (ConvertedBook, [String]) {
        let narrator = PausingNarrator()
        let book = try await Converter(library: library.appendingPathComponent("straight"), narrator: { _ in narrator },
                                       clock: { 0 }, jobID: "other").convert(request(single: single), progress: { _ in })
        return (book, narrator.texts)
    }

    private func resumed(single: Bool, stopAfter: Int) async throws -> (ConvertedBook, [String], [String]) {
        let narrator = PausingNarrator()
        narrator.stopAfter = stopAfter
        let out = library.appendingPathComponent("resumed")
        do {
            _ = try await converter(narrator, library: out).convert(request(single: single), progress: { _ in })
            XCTFail("the first run stops")
        } catch is CancellationError {}
        let before = narrator.texts
        narrator.stopAfter = nil
        let book = try await converter(narrator, library: out).convert(request(single: single), progress: { _ in })
        return (book, before, Array(narrator.texts.dropFirst(before.count)))
    }

    func testAResumedBookSpeaksEachChunkOnceAndMatchesAStraightOne() async throws {
        // Chapter 1: title + 2 chunks; stopping after 4 calls is inside chapter 2, after its title.
        let (book, before, after) = try await resumed(single: false, stopAfter: 4)
        let (whole, texts) = try await straight(single: false)
        XCTAssertEqual(before + after, texts, "nothing said twice, nothing left out")
        XCTAssertEqual(book.manifest.chapters.map(\.title), whole.manifest.chapters.map(\.title))
        XCTAssertEqual(book.manifest.chapters.map(\.seconds), whole.manifest.chapters.map(\.seconds))
    }

    func testAResumedOneFileBookMatchesAStraightOne() async throws {
        let (book, _, _) = try await resumed(single: true, stopAfter: 4)
        let (whole, _) = try await straight(single: true)
        XCTAssertEqual(book.manifest.chapters.map(\.seconds), whole.manifest.chapters.map(\.seconds))
        // Measured with the helper the existing loudness tests use on a written file (see Step 1 note).
        let a = try await measuredLUFS(book.files[0])
        let b = try await measuredLUFS(whole.files[0])
        XCTAssertEqual(a, b, accuracy: 0.1)
    }

    func testAPauseBeforeTheChapterFileIsWrittenFinishesItFromTheSpool() async throws {
        // Stopping after 3 calls: chapter 1 fully spoken; chapter 2's title is next.
        let (_, before, after) = try await resumed(single: false, stopAfter: 3)
        XCTAssertEqual(before.count, 3)
        XCTAssertTrue(after.first?.contains("Soľ") ?? false, "chapter 1 is not spoken again")
    }

    func testAnUnfittingCheckpointStartsOver() async throws {
        let work = library.appendingPathComponent("work")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let narrator = PausingNarrator()
        narrator.stopAfter = 4
        _ = try? await converter(narrator, library: library.appendingPathComponent("resumed")).convert(request(), progress: { _ in })
        let folder = try XCTUnwrap(try FileManager.default.contentsOfDirectory(at: work, includingPropertiesForKeys: nil).first)
        try Data("{".utf8).write(to: folder.appendingPathComponent("resume.json"))
        narrator.stopAfter = nil
        let spokenBefore = narrator.texts.count
        _ = try await converter(narrator, library: library.appendingPathComponent("resumed")).convert(request(), progress: { _ in })
        XCTAssertEqual(narrator.texts.count - spokenBefore, 6, "all 6 chunks again")
    }

    func testAFinishedBookLeavesNoWorkBehind() async throws {
        let narrator = PausingNarrator()
        _ = try await converter(narrator, library: library.appendingPathComponent("resumed")).convert(request(), progress: { _ in })
        let left = (try? FileManager.default.contentsOfDirectory(atPath: library.appendingPathComponent("work").path)) ?? []
        XCTAssertEqual(left, [])
    }
}
```

`measuredLUFS(_:)` is a small private helper in this test file. It reads the file back with `AVAudioFile` into a `LoudnessMeter`, the same way `testEachChapterIsBroughtToTheTargetLoudness` in `ConverterTests` measures its output. Copy that approach, and record a ruling if the existing helper has a different shape.

- [ ] **Step 2: Run, expect FAIL.** The second run respeaks everything, and the estimate test fails to compile. `cd kit && swift test --filter ConverterResumeTests` and `--filter EstimateTests`.

- [ ] **Step 3: Implement**

*Estimate:* add `public let charactersAtStart: Int` (default 0 in the init). In `secondsRemaining`, let `since = charactersDone - charactersAtStart` and guard `since > 0` and `Double(since) / Double(charactersTotal) >= minFractionForEstimate`. Rate = `Double(since) / elapsedSeconds`.

*Converter.convert:*
- The working folder must survive a cancel. Replace `defer { try? FileManager.default.removeItem(at: working) }` with explicit removal on success, and in the `catch` arms for PlainError and other errors. Keep it on `CancellationError`.
- Remove `try? FileManager.default.removeItem(at: working)` before creating `built` and `pcm`. Use `createDirectory(withIntermediateDirectories: true)`, which is fine when they exist.
- Compute `shape = plan.chapters.map(ChapterRenderer.chunkCount)`. Then `let start = ResumeFile.read(working, fitting: shape)`. If nil, empty `built` and `pcm` (remove and recreate), so a stale half-run never mixes in.
- Pass `start` into `speak`.

*Converter.speak(…, from start: ResumePoint?, checkpoint folder: URL):*
- `done` starts at `start?.characters ?? 0`, and the `ReadingProgress` uses `charactersAtStart: start?.characters ?? 0`.
- `seconds` starts as `start?.finished ?? []`.
- **One file:** `spools` starts with the finished chapters' spools, reopened with
  `PCMSpool.reopen(url: pcm/NNN.pcm, sampleRate:, keeping: <file size / 2>)` and then `finish()`ed.
  The *finished* spools are kept whole, so the keep count is the file length.
- **Separate chapters:** finished chapters already have their `.m4a` in `built`. Nothing is reopened.
- Iterate `plan.chapters.enumerated().dropFirst(start?.chapter ?? 0)`.
- For the chapter in progress (`index == start?.chapter`), open the spool with `PCMSpool.reopen(..., keeping: start!.samples)`. Every later chapter gets a fresh `PCMSpool(url:)`.
- Render with `from: index == start?.chapter ? start!.position : 0`. The `reached` callback writes:
  `ResumeFile.write(ResumePoint(finished: seconds, chapter: index, position: p + 1, samples: spool.sampleCount, characters: done, shape: shape), to: working)`
  Use `try?`: a failed checkpoint only costs resume precision.
- After `spool.finish()` and the chapter file is written (separate mode), or the spool is kept (one file), append its seconds. Then write a checkpoint with `chapter: index + 1, position: 0, samples: 0`, but only if `index + 1 < shape.count`.

*Review Focus 3:* when `start.position == chunkCount` for the chapter in progress, `render(from:)` speaks nothing, and the chapter is finished from its reopened spool (Task 2 allows this position).

- [ ] **Step 4: Run, expect PASS**, then the whole kit: `cd kit && swift test`. All existing Converter tests must still pass, because an uninterrupted run is unchanged.
- [ ] **Step 5: Mutation.** Make `speak` ignore `start` (always start at chapter 0): `testAResumedBookSpeaksEachChunkOnceAndMatchesAStraightOne` fails. Restore it.
- [ ] **Step 6: Commit** `feat(kit): a paused book carries on from the last chunk it spoke`

---

### Task 5: The app keeps each book's work with its job

**Files:**
- Modify: `ios/Audiobookify/Sources/AppModel.swift` (the run closure)
- Modify: `kit/Sources/AudiobookifyKit/Wording/Wording.swift` (`pausedExplained`, `openToCarryOn` stay)
- Test: `ios/Audiobookify/Tests/AppModelBookTests.swift`, `kit/Tests/AudiobookifyKitTests/WordingTests.swift`

**Interfaces:**
- Consumes: Task 4 (same `workingRoot` + `jobID` resumes).
- Produces: `static func workingRoot(for request: ConversionRequest, fallback: URL) -> URL` on `AppModel`. It returns the source's folder, which is the job folder under `paths.queue`, or `fallback` when there is no source.

- [ ] **Step 1: Failing tests**

```swift
    func testEachBookWorksInsideItsOwnJobFolder() {
        let source = URL(fileURLWithPath: "/q/1000-a/kniha.md")
        let request = ConversionRequest(book: Book(title: "T", author: "A", chapters: [], language: "sk"),
                                        chapters: nil, language: nil, speed: .normal, singleFile: false, source: source)
        XCTAssertEqual(AppModel.workingRoot(for: request, fallback: URL(fileURLWithPath: "/w")).path, "/q/1000-a")
    }
```

`Book`'s memberwise init is internal to the kit. If it can't be built here, use a draft-made request from the `markdown` fixture, as the other `AppModelBookTests` do. Record a ruling.

`WordingTests`: `XCTAssertTrue(Wording.pausedExplained.contains("from where it stopped"))`.

- [ ] **Step 2: Run, expect FAIL.**
- [ ] **Step 3: Implement**
  - The run closure: `Converter(library: library, workingRoot: Self.workingRoot(for: request, fallback: paths.working), narrator: narrator, jobID: "work")`. The fixed job id means the same folder name on every run of this job.
  - `pausedExplained`: "Your iPhone paused it while you were away. It carries on from where it stopped and will be in your library when it's done. Stay in the app or leave it; it carries on."
- [ ] **Step 4: Run app unit and kit, expect PASS.**
- [ ] **Step 5: Commit** `feat(ios): a paused book resumes from its own work folder`

---

### Task 6: On the iPhone

- [ ] Install on Marco's iPhone, as in the previous plan's Task 8. Launch with the console:
  `DEVICECTL_CHILD_OS_ACTIVITY_DT_MODE=YES xcrun devicectl device process launch --device 00008140-0014681102BB801C --terminate-existing --console com.marcomruz.audiobookify`.
- [ ] Let a book reach a few percent, then relaunch with `--terminate-existing`. The first progress line after the relaunch continues from about the same percent, not 0.
- [ ] Record the result in `docs/superpowers/specs/2026-09-30-ios-background-results.md`, then commit.
