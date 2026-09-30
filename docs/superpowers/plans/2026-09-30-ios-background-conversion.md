# iPhone Background Conversion Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A book keeps converting after she leaves the app. iOS shows its progress, a notice says when it is ready (tap to play), and nothing is lost if iOS stops or kills the app.

**Architecture:**
- One `BGContinuedProcessingTask` per batch, driven by queue changes. Its title and progress come from a pure `BackgroundProgress`.
- The kit's `ConversionQueue` gains pause/resume and end callbacks.
- Notices are chosen by a pure `NoticePlan` and posted through `UNUserNotificationCenter` behind a protocol.
- Each job's source copy and choices live in `Application Support/Queue/<id>/`, so a relaunch requeues them.

**Tech Stack:** Swift 5 mode, SwiftUI, iOS 26, BackgroundTasks, UserNotifications, XCTest, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-09-30-ios-background-conversion-design.md`

## Global Constraints

- Deployment target iOS 26.0; Swift language mode 5 (app and kit).
- Task identifier prefix: `com.marcomruz.audiobookify.convert.` + a UUID; `BGTaskSchedulerPermittedIdentifiers: [com.marcomruz.audiobookify.convert.*]`.
- Every user-facing string lives in `Wording` and is added to `Wording.all` (no-jargon test).
- No widget extension, no new entitlement, no push.
- One conversion at a time (existing queue rule).
- Commits: local only, never push; end with the two attribution lines from CLAUDE.md.
- No `void f()`; functional iteration over loops (AGENTS.md); no skipped or stub tests.
- After editing `project.yml`: `cd ios/Audiobookify && xcodegen generate` and commit the project.

Test commands used below:
- Kit: `cd kit && swift test --filter <Class>`
- App unit: `cd ios/Audiobookify && xcodebuild test -project Audiobookify.xcodeproj -scheme "Audiobookify iPhone" -destination 'id=AFD972A4-7A7D-407A-87E6-A696A69B22F4' -derivedDataPath build -only-testing:AudiobookifyTests/<Class>`
- Full: kit `swift test`; app scheme "Audiobookify iPhone" and "Audiobookify iPhone UI" on the same simulator.

## Review Focus

1. Two books queued and the app left: the second book runs under the same task, with the title changed. Pinned in Task 5, `testTheNextBookKeepsTheSameTask`.
2. Expiry between books, with nothing running: the queue still pauses, and resumes on active. Task 1, `testPausingWithNothingRunningHoldsTheNextBook`.
3. Tapping a "ready" notice on a cold launch, before the model exists: the tap is kept and delivered. Task 6, `testATapBeforeTheModelIsReadyIsKept`.
4. A relaunch with a job folder missing `job.json` or its source: it is skipped and removed, never a crash. Task 4, `testAFolderWithoutItsJobIsRemoved`.
5. Stopping a waiting (or paused) book in the app deletes its job folder. Task 1, `testStoppingAWaitingBookEndsIt` (callback); Task 4 wiring, `testStoppingDeletesTheJobFolder`.

---

### Task 1: Queue pause, resume and callbacks (kit)

**Files:**
- Modify: `kit/Sources/AudiobookifyKit/Conversion/ConversionQueue.swift`
- Test: `kit/Tests/AudiobookifyKitTests/ConversionQueueTests.swift`

**Interfaces:**
- Produces:
  - `public private(set) var isPaused: Bool`, `public func pause()`, `public func resume()`
  - `public var onPaused: ((Job) -> Void)?`: the running job was put back as waiting
  - `public var onEnded: ((ConversionRequest, State) -> Void)?`: done / failed / stopped, including a waiting job stopped
  - `public var onChange: (() -> Void)?`: after any job state change, add or clear
  - `public var current: Job?` (the running job) and `public var fraction: Double?` (its progress)

- [ ] **Step 1: Write the failing tests** (append inside `ConversionQueueTests`)

```swift
    func testPausingPutsTheRunningBookBackFirstAndStartsNothing() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        var paused: [String] = []
        queue.onPaused = { paused.append($0.title) }
        queue.add(request("Prvá")); queue.add(request("Druhá")); await settle()
        queue.pause(); await settle()
        XCTAssertTrue(queue.isPaused)
        XCTAssertEqual(queue.waiting.map(\.title), ["Prvá", "Druhá"])
        XCTAssertEqual(paused, ["Prvá"])
        XCTAssertEqual(gate.started, ["Prvá"], "nothing new starts while paused")
        queue.resume(); await settle()
        XCTAssertEqual(gate.started, ["Prvá", "Prvá"], "the paused book starts again")
    }

    func testAReportAfterPausingDoesNotReopenTheBook() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        queue.add(request("Prvá")); await settle()
        let late = gate.progressFor["Prvá"]
        queue.pause(); await settle()
        late?(ConversionProgress(fraction: 0.4, secondsRemaining: 60, message: "Reading"))
        await settle()
        XCTAssertEqual(queue.waiting.map(\.title), ["Prvá"])
        XCTAssertNil(queue.current)
    }

    func testPausingWithNothingRunningHoldsTheNextBook() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        queue.pause()
        queue.add(request("Prvá")); await settle()
        XCTAssertEqual(gate.started, [])
        queue.resume(); await settle()
        XCTAssertEqual(gate.started, ["Prvá"])
    }

    func testEveryEndIsReportedButAPauseIsNot() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        var ended: [String] = []
        queue.onEnded = { request, state in ended.append("\(request.book.title) \(state == .stopped ? "stopped" : "other")") }
        queue.add(request("Prvá")); queue.add(request("Druhá")); await settle()
        queue.pause(); await settle()
        XCTAssertEqual(ended, [])
        queue.resume(); await settle()
        gate.finish("Prvá"); await settle()
        queue.stop(queue.current!.id); await settle()
        XCTAssertEqual(ended, ["Prvá other", "Druhá stopped"])
    }

    func testStoppingAWaitingBookEndsIt() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        var ended: [String] = []
        queue.onEnded = { request, _ in ended.append(request.book.title) }
        queue.add(request("Prvá")); queue.add(request("Druhá")); await settle()
        queue.stop(queue.waiting[0].id)
        XCTAssertEqual(ended, ["Druhá"])
    }

    func testChangesAreAnnouncedAndProgressIsReadable() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        var changes = 0
        queue.onChange = { changes += 1 }
        queue.add(request("Prvá")); await settle()
        gate.progressFor["Prvá"]?(ConversionProgress(fraction: 0.25, secondsRemaining: nil, message: "Reading"))
        await settle()
        XCTAssertEqual(queue.fraction, 0.25)
        XCTAssertGreaterThanOrEqual(changes, 3, "added, started, progressed")
    }
```

- [ ] **Step 2: Run, expect a FAIL to compile** ("value of type 'ConversionQueue' has no member 'pause'")

Run: `cd kit && swift test --filter ConversionQueueTests`

- [ ] **Step 3: Implement** in `ConversionQueue.swift`:

```swift
    public var onPaused: ((Job) -> Void)?
    public var onEnded: ((ConversionRequest, State) -> Void)?
    public var onChange: (() -> Void)?
    public private(set) var isPaused = false
    private var pausing: UUID?

    public var current: Job? { runningID.flatMap { id in jobs.first { $0.id == id } } }
    public var fraction: Double? {
        if case .converting(let progress?) = current?.state { return progress.fraction }
        return nil
    }

    /// iOS ended the background work: the running book goes back first in line and
    /// nothing new starts until `resume()`.
    public func pause() {
        isPaused = true
        guard let runningID else { return }
        pausing = runningID
        task?.cancel()
    }

    public func resume() {
        isPaused = false
        startNext()
    }
```

- `add`: after `jobs.append(...)`, call `onChange?()` (then `startNext()`).
- `stop(_:)`, waiting branch: after `jobs[index].state = .stopped`, call `if let request = requests[id] { onEnded?(request, .stopped) }` *before* `requests[id] = nil`, then `onChange?()`.
- `clearFinished`: call `onChange?()` after filtering.
- `startNext`: first guard becomes `guard !isPaused, runningID == nil, ...`.
- `update(_:_:)`: call `onChange?()` after the assignment.
- In the task body, replace the `catch is CancellationError` arm and the tail:

```swift
            } catch is CancellationError where pausing == id {
                pausing = nil
                update(id, .waiting)
                runningID = nil
                if let job = jobs.first(where: { $0.id == id }) { onPaused?(job) }
                startNext()
                return
            } catch is CancellationError {
                update(id, .stopped)
            } catch let error as PlainError {
                update(id, .failed(message: error.message, suggestion: error.suggestion))
            } catch {
                update(id, .failed(message: ConversionError.unexpected.message, suggestion: ConversionError.unexpected.suggestion))
            }
            if let state = jobs.first(where: { $0.id == id })?.state { onEnded?(request, state) }
            requests[id] = nil
            runningID = nil
            startNext()
```

The running job is always ahead of every waiting job in `jobs`, because jobs start in order. So setting it back to `.waiting` puts it first in `waiting` with no reordering. `startNext()` returns at once while `isPaused`.

- [ ] **Step 4: Run, expect PASS** (all `ConversionQueueTests`, old and new)

Run: `cd kit && swift test --filter ConversionQueueTests`

- [ ] **Step 5: Mutation check.** Remove `!isPaused,` from `startNext`'s guard: `testPausingPutsTheRunningBookBackFirstAndStartsNothing` must fail. Restore it.

- [ ] **Step 6: Commit** `feat(kit): the conversion queue can pause, resume and report each end`

---

### Task 2: Wording for the background work (kit)

**Files:**
- Modify: `kit/Sources/AudiobookifyKit/Wording/Wording.swift`
- Test: `kit/Tests/AudiobookifyKitTests/WordingTests.swift`

**Interfaces:**
- Produces: `Wording.makingBook(_ title: String) -> String`, `Wording.moreWaiting(_ n: Int) -> String`, `Wording.bookReady(_:)`, `Wording.tapToListen`, `Wording.couldNotMake(_:)`, `Wording.pausedMaking(_:)`, `Wording.openToCarryOn`

- [ ] **Step 1: Failing test** (append to `WordingTests`)

```swift
    func testTheBackgroundWordsAreCalm() {
        XCTAssertEqual(Wording.makingBook("Malý princ"), "Making “Malý princ”")
        XCTAssertEqual(Wording.moreWaiting(0), "")
        XCTAssertEqual(Wording.moreWaiting(1), "1 more waiting")
        XCTAssertEqual(Wording.moreWaiting(3), "3 more waiting")
        XCTAssertEqual(Wording.bookReady("Malý princ"), "“Malý princ” is ready.")
        XCTAssertEqual(Wording.couldNotMake("Malý princ"), "Couldn't make “Malý princ”.")
        XCTAssertEqual(Wording.pausedMaking("Malý princ"), "Paused making “Malý princ”.")
        XCTAssertTrue(Wording.all.contains(Wording.tapToListen))
        XCTAssertTrue(Wording.all.contains(Wording.openToCarryOn))
    }
```

- [ ] **Step 2: Run, expect FAIL to compile.** Run: `cd kit && swift test --filter WordingTests`

- [ ] **Step 3: Implement**

```swift
    public static let tapToListen = "Tap to listen."
    public static let openToCarryOn = "Open Audiobookify to carry on."
    public static func makingBook(_ title: String) -> String { "Making “\(title)”" }
    public static func moreWaiting(_ count: Int) -> String { count == 0 ? "" : "\(count) more waiting" }
    public static func bookReady(_ title: String) -> String { "“\(title)” is ready." }
    public static func couldNotMake(_ title: String) -> String { "Couldn't make “\(title)”." }
    public static func pausedMaking(_ title: String) -> String { "Paused making “\(title)”." }
```

Add `tapToListen, openToCarryOn` to `Wording.all`.

- [ ] **Step 4: Run, expect PASS**, including the existing no-jargon test. Run: `cd kit && swift test --filter WordingTests`
- [ ] **Step 5: Commit** `feat(kit): words for background making and its notices`

---

### Task 3: What the system shows, and which notice (pure, app)

**Files:**
- Create: `ios/Audiobookify/Sources/Background/BackgroundProgress.swift`
- Create: `ios/Audiobookify/Sources/Background/NoticePlan.swift`
- Test: `ios/Audiobookify/Tests/BackgroundPlanTests.swift`

**Interfaces:**
- Consumes: Task 2 wording; `ConversionQueue.State`.
- Produces:
  - `struct BackgroundStatus: Equatable { let title: String; let subtitle: String; let completed: Int64; static let total: Int64 = 1000 }`
  - `enum BackgroundProgress { static func status(making title: String?, fraction: Double?, nextTitle: String?, waitingAfter: Int) -> BackgroundStatus? }`: nil means nothing is left, so the task ends.
  - `enum Notice: Equatable { case ready(title: String, folder: String), failed(title: String, message: String), paused(title: String) }` with `var heading: String`, `var body: String`, `var folder: String?`
  - `enum NoticePlan { static func notice(after state: ConversionQueue.State, title: String, appActive: Bool) -> Notice? }`

- [ ] **Step 1: Failing tests**

```swift
import AudiobookifyKit
import XCTest
@testable import Audiobookify

final class BackgroundPlanTests: XCTestCase {
    func testTheRunningBookIsNamedWithItsProgress() {
        XCTAssertEqual(BackgroundProgress.status(making: "Malý princ", fraction: 0.5, nextTitle: nil, waitingAfter: 2),
                       BackgroundStatus(title: "Making “Malý princ”", subtitle: "2 more waiting", completed: 500))
    }

    func testABookNotYetReportingStartsAtNothing() {
        XCTAssertEqual(BackgroundProgress.status(making: "A", fraction: nil, nextTitle: nil, waitingAfter: 0)?.completed, 0)
    }

    func testBetweenBooksTheNextOneIsNamed() {
        XCTAssertEqual(BackgroundProgress.status(making: nil, fraction: nil, nextTitle: "B", waitingAfter: 1),
                       BackgroundStatus(title: "Making “B”", subtitle: "1 more waiting", completed: 0))
    }

    func testNothingLeftEndsTheTask() {
        XCTAssertNil(BackgroundProgress.status(making: nil, fraction: nil, nextTitle: nil, waitingAfter: 0))
    }

    func testProgressStaysInRange() {
        XCTAssertEqual(BackgroundProgress.status(making: "A", fraction: 1.3, nextTitle: nil, waitingAfter: 0)?.completed, 1000)
        XCTAssertEqual(BackgroundProgress.status(making: "A", fraction: -1, nextTitle: nil, waitingAfter: 0)?.completed, 0)
    }

    func testAFinishedBookIsAnnouncedOnlyWhenSheIsAway() {
        let done = ConversionQueue.State.done(URL(fileURLWithPath: "/lib/Malý princ"))
        XCTAssertEqual(NoticePlan.notice(after: done, title: "Malý princ", appActive: false),
                       .ready(title: "Malý princ", folder: "Malý princ"))
        XCTAssertNil(NoticePlan.notice(after: done, title: "Malý princ", appActive: true))
    }

    func testAFailureCarriesTheConvertersWords() {
        let failed = ConversionQueue.State.failed(message: "This book has no text.", suggestion: "Try another.")
        XCTAssertEqual(NoticePlan.notice(after: failed, title: "X", appActive: false), .failed(title: "X", message: "This book has no text."))
        XCTAssertNil(NoticePlan.notice(after: failed, title: "X", appActive: true))
    }

    func testAStopIsNeverAnnounced() {
        XCTAssertNil(NoticePlan.notice(after: .stopped, title: "X", appActive: false))
    }

    func testNoticeWords() {
        let ready = Notice.ready(title: "M", folder: "M")
        XCTAssertEqual([ready.heading, ready.body], ["“M” is ready.", "Tap to listen."])
        XCTAssertEqual(ready.folder, "M")
        let paused = Notice.paused(title: "M")
        XCTAssertEqual([paused.heading, paused.body], ["Paused making “M”.", "Open Audiobookify to carry on."])
        XCTAssertNil(paused.folder)
        XCTAssertEqual(Notice.failed(title: "M", message: "No text.").heading, "Couldn't make “M”.")
    }
}
```

- [ ] **Step 2: Run, expect FAIL to compile.** Run the app unit command with `BackgroundPlanTests`. Run `xcodegen generate` first, because the files are new.

- [ ] **Step 3: Implement**

`BackgroundProgress.swift`:
```swift
import AudiobookifyKit

/// What iOS's own progress for the batch says.
struct BackgroundStatus: Equatable {
    static let total: Int64 = 1000
    let title: String
    let subtitle: String
    let completed: Int64
}

enum BackgroundProgress {
    static func status(making title: String?, fraction: Double?, nextTitle: String?, waitingAfter: Int) -> BackgroundStatus? {
        guard let name = title ?? nextTitle else { return nil }
        let share = min(max(title == nil ? 0 : fraction ?? 0, 0), 1)
        return BackgroundStatus(title: Wording.makingBook(name), subtitle: Wording.moreWaiting(waitingAfter),
                                completed: Int64((share * Double(BackgroundStatus.total)).rounded()))
    }
}
```

`NoticePlan.swift`:
```swift
import AudiobookifyKit
import Foundation

enum Notice: Equatable {
    case ready(title: String, folder: String), failed(title: String, message: String), paused(title: String)

    var heading: String {
        switch self {
        case .ready(let title, _): return Wording.bookReady(title)
        case .failed(let title, _): return Wording.couldNotMake(title)
        case .paused(let title): return Wording.pausedMaking(title)
        }
    }

    var body: String {
        switch self {
        case .ready: return Wording.tapToListen
        case .failed(_, let message): return message
        case .paused: return Wording.openToCarryOn
        }
    }

    /// The finished book's folder, so a tap can play it.
    var folder: String? { if case .ready(_, let folder) = self { return folder }; return nil }
}

/// In the app the rows already say it; away from it, a notice does.
enum NoticePlan {
    static func notice(after state: ConversionQueue.State, title: String, appActive: Bool) -> Notice? {
        guard !appActive else { return nil }
        switch state {
        case .done(let folder): return .ready(title: title, folder: folder.lastPathComponent)
        case .failed(let message, _): return .failed(title: title, message: message)
        case .waiting, .converting, .stopped: return nil
        }
    }
}
```

- [ ] **Step 4: Run, expect PASS.**
- [ ] **Step 5: Commit** `feat(ios): what the background progress and the notices say`

---

### Task 4: Jobs that survive a relaunch

**Files:**
- Create: `ios/Audiobookify/Sources/Background/PendingJobs.swift`
- Modify: `ios/Audiobookify/Sources/AppPaths.swift` (add `queue`)
- Modify: `ios/Audiobookify/Sources/BookDraft.swift` (`request(source:)`)
- Modify: `ios/Audiobookify/Sources/AppModel.swift` (`make()`, the run closure, `init`, `clearLeftovers` comment)
- Test: `ios/Audiobookify/Tests/PendingJobsTests.swift`; `ios/Audiobookify/Tests/AppModelBookTests.swift`

**Interfaces:**
- Consumes: Task 1 `onEnded`.
- Produces:
  - `AppPaths.queue: URL` (Application Support/Queue; temporary(): root/Queue)
  - `struct PendingJob: Codable, Equatable { let file: String; let chapters: [Int]; let language: String; let speed: String; let singleFile: Bool }`
  - `enum PendingJobs { static func keep(_ draft: BookDraft, in queue: URL) throws -> URL` (moves the draft's source into `queue/<millis>-<uuid>/`, writes `job.json`, returns the new source URL)
  - `static func restore(from queue: URL) -> [(source: URL, job: PendingJob)]` (sorted oldest first; a folder without a readable `job.json` or source is removed) `}`
  - `BookDraft.request(source: URL) -> ConversionRequest`
  - `AppModel.restorePending() async` (called from `init` through a `Task`)

- [ ] **Step 1: Failing tests** `PendingJobsTests.swift`

```swift
import XCTest
@testable import Audiobookify

final class PendingJobsTests: XCTestCase {
    let queue = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let job = PendingJob(file: "kniha.md", chapters: [0, 2], language: "sk", speed: "slower", singleFile: true)

    private func folder(_ name: String, job: PendingJob?, source: Bool) throws -> URL {
        let folder = queue.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let job { try JSONEncoder().encode(job).write(to: folder.appendingPathComponent("job.json")) }
        if source { try Data("# A".utf8).write(to: folder.appendingPathComponent(job?.file ?? "kniha.md")) }
        return folder
    }

    func testJobsComeBackOldestFirst() throws {
        _ = try folder("2000-b", job: job, source: true)
        _ = try folder("1000-a", job: job, source: true)
        let restored = PendingJobs.restore(from: queue)
        XCTAssertEqual(restored.map { $0.source.deletingLastPathComponent().lastPathComponent }, ["1000-a", "2000-b"])
        XCTAssertEqual(restored.first?.job, job)
    }

    func testAFolderWithoutItsJobIsRemoved() throws {
        let noJob = try folder("1000-a", job: nil, source: true)
        let noSource = try folder("2000-b", job: job, source: false)
        let broken = try folder("3000-c", job: nil, source: false)
        try Data("not json".utf8).write(to: broken.appendingPathComponent("job.json"))
        XCTAssertEqual(PendingJobs.restore(from: queue).count, 0)
        [noJob, noSource, broken].forEach { XCTAssertFalse(FileManager.default.fileExists(atPath: $0.path)) }
    }

    func testNoQueueFolderIsNoJobs() {
        XCTAssertEqual(PendingJobs.restore(from: queue).count, 0)
    }
}
```

Append to `AppModelBookTests`. Use the existing `model()` helper and `Recorder`; read `Recorder` at line 117 first. If it has no way to hold a job open, extend it with a gate like the kit's `Gate` and record the rule in the ledger.

```swift
    func testMakingKeepsTheBookAndItsChoicesUntilItEnds() async throws {
        let (model, _, recorder) = model()
        await model.open(markdown)
        model.draft?.chosen = [0]
        await model.make()
        let source = try XCTUnwrap(recorder.requests.first?.source)
        XCTAssertTrue(source.path.hasPrefix(model.paths.queue.path), "kept where a relaunch finds it")
        let job = try JSONDecoder().decode(PendingJob.self, from: Data(contentsOf: source.deletingLastPathComponent().appendingPathComponent("job.json")))
        XCTAssertEqual(job.chapters, [0])
        await recorder.finishAll()
        XCTAssertFalse(FileManager.default.fileExists(atPath: source.deletingLastPathComponent().path), "gone once made")
    }

    func testStoppingDeletesTheJobFolder() async throws {
        let (model, _, recorder) = model()
        recorder.holds = true
        await model.open(markdown); await model.make()
        await model.open(markdown); await model.make()
        let second = try XCTUnwrap(model.queue.waiting.first)
        let folders = try FileManager.default.contentsOfDirectory(atPath: model.paths.queue.path)
        XCTAssertEqual(folders.count, 2)
        model.queue.stop(second.id)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: model.paths.queue.path).count, 1)
    }

    func testAPausedBookKeepsItsFolder() async throws {
        let (model, _, recorder) = model()
        recorder.holds = true
        await model.open(markdown); await model.make()
        for _ in 0..<20 { await Task.yield() }
        model.queue.pause()
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: model.paths.queue.path).count, 1)
    }

    func testARelaunchQueuesWhatWasLeft() async throws {
        let paths = AppPaths.temporary()
        let folder = paths.queue.appendingPathComponent("1000-a")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: markdown, to: folder.appendingPathComponent("ukazka.md"))
        try JSONEncoder().encode(PendingJob(file: "ukazka.md", chapters: [1], language: "sk", speed: "normal", singleFile: false))
            .write(to: folder.appendingPathComponent("job.json"))
        let installer = FakeInstaller(); installer.installed = ["sk"]
        let recorder = Recorder(); recorder.holds = true
        let model = AppModel(paths: paths, installer: installer, run: recorder.run, restore: false)
        await model.restorePending()
        XCTAssertEqual(model.queue.jobs.count, 1)
        XCTAssertEqual(recorder.requests.first?.chapters, [1])
    }
```

`Recorder` needs `requests: [ConversionRequest]`, `holds: Bool` (when true, `run` suspends until `finishAll()`) and `finishAll() async`. Add them to the existing class. `AppModel.init` gains `restore: Bool = true`. `testARelaunchQueuesWhatWasLeft` passes `false` and calls `restorePending()` itself, so the job is added exactly once.

- [ ] **Step 2: Run both classes, expect FAIL to compile.**

- [ ] **Step 3: Implement**

`AppPaths`: `let queue: URL`. In standard: `support.appendingPathComponent("Queue")`; in temporary: `root.appendingPathComponent("Queue")`. Update the memberwise calls.

`BookDraft`:
```swift
    func request(source: URL) -> ConversionRequest {
        ConversionRequest(book: book, chapters: chosen.sorted(), language: language, speed: speed,
                          singleFile: output.isSingleFile, source: source)
    }
```
Make `request()` return `request(source: source)`.

`PendingJobs.swift`:
```swift
import Foundation

/// A book waiting or being made, with her choices, kept where a relaunch finds it:
/// iOS may end the app in the background without a word.
struct PendingJob: Codable, Equatable {
    let file: String
    let chapters: [Int]
    let language: String
    let speed: String
    let singleFile: Bool
}

enum PendingJobs {
    static func keep(_ draft: BookDraft, in queue: URL) throws -> URL {
        let folder = queue.appendingPathComponent("\(Int(Date().timeIntervalSince1970 * 1000))-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let source = folder.appendingPathComponent(draft.source.lastPathComponent)
        try FileManager.default.moveItem(at: draft.source, to: source)
        let job = PendingJob(file: source.lastPathComponent, chapters: draft.chosen.sorted(), language: draft.language,
                             speed: draft.speed.rawValue, singleFile: draft.output.isSingleFile)
        try JSONEncoder().encode(job).write(to: folder.appendingPathComponent("job.json"))
        try? FileManager.default.removeItem(at: draft.source.deletingLastPathComponent())
        return source
    }

    static func restore(from queue: URL) -> [(source: URL, job: PendingJob)] {
        let fm = FileManager.default
        let names = ((try? fm.contentsOfDirectory(atPath: queue.path)) ?? []).sorted()
        return names.compactMap { name in
            let folder = queue.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: folder.appendingPathComponent("job.json")),
                  let job = try? JSONDecoder().decode(PendingJob.self, from: data),
                  fm.fileExists(atPath: folder.appendingPathComponent(job.file).path) else {
                try? fm.removeItem(at: folder)
                return nil
            }
            return (folder.appendingPathComponent(job.file), job)
        }
    }
}
```

`AppModel`:
- The run closure no longer deletes anything: remove its `defer`. Delete on end instead:
  `queue.onEnded = { request, _ in if let source = request.source { try? FileManager.default.removeItem(at: source.deletingLastPathComponent()) } }`
- `make()`: replace `queue.add(draft.request())` with
  ```swift
  do {
      let source = try PendingJobs.keep(draft, in: paths.queue)
      queue.add(draft.request(source: source))
  } catch {
      problem = Problem(error)
      return
  }
  ```
  `self.draft = nil` stays after it. `keep` has already moved the source, so `discardDraft` must not run for it: set `self.draft = nil` directly, as the code does now.
- `restorePending()`:
  ```swift
  func restorePending() async {
      let pending = PendingJobs.restore(from: paths.queue)
      let requests = await Task.detached {
          pending.compactMap { entry -> ConversionRequest? in
              guard let book = try? Reader.read(entry.source) else { return nil }
              return ConversionRequest(book: book, chapters: entry.job.chapters, language: entry.job.language,
                                       speed: SpeedPreset(rawValue: entry.job.speed) ?? .normal,
                                       singleFile: entry.job.singleFile, source: entry.source)
          }
      }.value
      requests.forEach { queue.add($0) }
  }
  ```
  A source that no longer reads is dropped from the queue. Delete its folder too: collect the unread ones and remove their folders.
- `init`: add a parameter `restore: Bool = true`; at the end, `if restore { Task { await restorePending() } }`. Other tests keep the default: their temporary queue folder is empty.
- `clearLeftovers` comment: "Whatever a conversion or an opened book left behind is removed at launch; books still to be made are kept in `paths.queue`."

- [ ] **Step 4: Run both classes, then the whole app unit scheme. Expect PASS.**
- [ ] **Step 5: Mutation check.** In `restore`, drop the `try? fm.removeItem(at: folder)`: `testAFolderWithoutItsJobIsRemoved` fails. Restore it.
- [ ] **Step 6: Commit** `feat(ios): a book waiting or being made survives iOS ending the app`

---

### Task 5: The background task

**Files:**
- Create: `ios/Audiobookify/Sources/Background/BackgroundConversion.swift`
- Test: `ios/Audiobookify/Tests/BackgroundConversionTests.swift`

**Interfaces:**
- Consumes: Task 3 `BackgroundStatus`.
- Produces:
  - `@MainActor protocol BackgroundTaskHandle: AnyObject { var progress: Progress { get }; var onExpire: (() -> Void)? { get set }; func show(title: String, subtitle: String); func complete(success: Bool) }`
  - `@MainActor protocol BackgroundScheduling { func start(id: String, title: String, subtitle: String, run: @escaping (BackgroundTaskHandle) -> Void) throws }`
  - `@MainActor final class BackgroundConversion { init(scheduler: BackgroundScheduling, onExpired: @escaping () -> Void); func update(_ status: BackgroundStatus?, appActive: Bool, lastSucceeded: Bool) }`
  - `final class SystemScheduler: BackgroundScheduling` (the real one, `BGTaskScheduler`)

- [ ] **Step 1: Failing tests**

```swift
import XCTest
@testable import Audiobookify

@MainActor
private final class FakeHandle: BackgroundTaskHandle {
    let progress = Progress(totalUnitCount: 0)
    var onExpire: (() -> Void)?
    var shown: [String] = []
    var completed: Bool?
    func show(title: String, subtitle: String) { shown.append(title) }
    func complete(success: Bool) { completed = success }
}

@MainActor
private final class FakeScheduler: BackgroundScheduling {
    var starts: [String] = []
    var handles: [FakeHandle] = []
    var refuses = false
    func start(id: String, title: String, subtitle: String, run: @escaping (BackgroundTaskHandle) -> Void) throws {
        if refuses { throw NSError(domain: "BGTaskSchedulerErrorDomain", code: 1) }
        starts.append(title)
        let handle = FakeHandle()
        handles.append(handle)
        run(handle)
    }
}

@MainActor
final class BackgroundConversionTests: XCTestCase {
    private let a = BackgroundStatus(title: "Making “A”", subtitle: "1 more waiting", completed: 0)
    private let a2 = BackgroundStatus(title: "Making “A”", subtitle: "1 more waiting", completed: 400)
    private let b = BackgroundStatus(title: "Making “B”", subtitle: "", completed: 100)

    func testOneTaskForTheWholeBatch() {
        let scheduler = FakeScheduler()
        let background = BackgroundConversion(scheduler: scheduler, onExpired: {})
        background.update(a, appActive: true, lastSucceeded: false)
        background.update(a2, appActive: true, lastSucceeded: false)
        XCTAssertEqual(scheduler.starts, ["Making “A”"])
        XCTAssertEqual(scheduler.handles[0].progress.completedUnitCount, 400)
        XCTAssertEqual(scheduler.handles[0].progress.totalUnitCount, 1000)
    }

    func testTheNextBookKeepsTheSameTask() {
        let scheduler = FakeScheduler()
        let background = BackgroundConversion(scheduler: scheduler, onExpired: {})
        background.update(a, appActive: true, lastSucceeded: false)
        background.update(b, appActive: false, lastSucceeded: true)
        XCTAssertEqual(scheduler.starts.count, 1)
        XCTAssertEqual(scheduler.handles[0].shown.last, "Making “B”")
        XCTAssertEqual(scheduler.handles[0].progress.completedUnitCount, 100)
    }

    func testNothingLeftEndsTheTaskWithTheLastResult() {
        let scheduler = FakeScheduler()
        let background = BackgroundConversion(scheduler: scheduler, onExpired: {})
        background.update(a, appActive: true, lastSucceeded: false)
        background.update(nil, appActive: false, lastSucceeded: true)
        XCTAssertEqual(scheduler.handles[0].completed, true)
    }

    func testNoTaskCanStartFromTheBackground() {
        let scheduler = FakeScheduler()
        let background = BackgroundConversion(scheduler: scheduler, onExpired: {})
        background.update(a, appActive: false, lastSucceeded: false)
        XCTAssertEqual(scheduler.starts, [])
    }

    func testExpiryPausesAndTheNextVisitStartsAgain() {
        let scheduler = FakeScheduler()
        var expired = 0
        let background = BackgroundConversion(scheduler: scheduler, onExpired: { expired += 1 })
        background.update(a, appActive: true, lastSucceeded: false)
        scheduler.handles[0].onExpire?()
        XCTAssertEqual(expired, 1)
        XCTAssertEqual(scheduler.handles[0].completed, false)
        background.update(a, appActive: false, lastSucceeded: false)
        XCTAssertEqual(scheduler.starts.count, 1, "not from the background")
        background.update(a, appActive: true, lastSucceeded: false)
        XCTAssertEqual(scheduler.starts.count, 2)
    }

    func testARefusedStartIsTriedAgainNextTime() {
        let scheduler = FakeScheduler()
        scheduler.refuses = true
        let background = BackgroundConversion(scheduler: scheduler, onExpired: {})
        background.update(a, appActive: true, lastSucceeded: false)
        scheduler.refuses = false
        background.update(a2, appActive: true, lastSucceeded: false)
        XCTAssertEqual(scheduler.starts.count, 1)
    }
}
```

- [ ] **Step 2: Run, expect FAIL to compile.**

- [ ] **Step 3: Implement** `BackgroundConversion.swift`

```swift
import BackgroundTasks
import Foundation

@MainActor
protocol BackgroundTaskHandle: AnyObject {
    var progress: Progress { get }
    var onExpire: (() -> Void)? { get set }
    func show(title: String, subtitle: String)
    func complete(success: Bool)
}

@MainActor
protocol BackgroundScheduling {
    func start(id: String, title: String, subtitle: String, run: @escaping (BackgroundTaskHandle) -> Void) throws
}

/// One iOS background task for as long as books are waiting or being made. It can
/// only be started while she is in the app; iOS shows its title and progress.
@MainActor
final class BackgroundConversion {
    static let prefix = "com.marcomruz.audiobookify.convert."
    private let scheduler: BackgroundScheduling
    private let onExpired: () -> Void
    private var task: BackgroundTaskHandle?
    private var starting = false

    init(scheduler: BackgroundScheduling, onExpired: @escaping () -> Void) {
        self.scheduler = scheduler
        self.onExpired = onExpired
    }

    func update(_ status: BackgroundStatus?, appActive: Bool, lastSucceeded: Bool) {
        guard let status else {
            task?.complete(success: lastSucceeded)
            task = nil
            return
        }
        if task == nil, !starting, appActive { start(status) }
        task?.show(title: status.title, subtitle: status.subtitle)
        task?.progress.totalUnitCount = BackgroundStatus.total
        task?.progress.completedUnitCount = status.completed
    }

    private func start(_ status: BackgroundStatus) {
        starting = true
        defer { starting = false }
        try? scheduler.start(id: Self.prefix + UUID().uuidString, title: status.title, subtitle: status.subtitle) { [weak self] handle in
            self?.task = handle
            handle.onExpire = { [weak self, weak handle] in
                self?.task = nil
                handle?.complete(success: false)
                self?.onExpired()
            }
        }
    }
}

/// iOS's scheduler. The launch handler runs on the main queue, because the queue it
/// reports to is main-actor.
final class SystemScheduler: BackgroundScheduling {
    func start(id: String, title: String, subtitle: String, run: @escaping (BackgroundTaskHandle) -> Void) throws {
        let registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: .main) { task in
            guard let task = task as? BGContinuedProcessingTask else { return }
            MainActor.assumeIsolated { run(SystemTask(task)) }
        }
        guard registered else { throw BGTaskScheduler.Error(.notPermitted) }
        let request = BGContinuedProcessingTaskRequest(identifier: id, title: title, subtitle: subtitle)
        request.strategy = .fail
        try BGTaskScheduler.shared.submit(request)
    }
}

@MainActor
private final class SystemTask: BackgroundTaskHandle {
    private let task: BGContinuedProcessingTask
    var onExpire: (() -> Void)?
    var progress: Progress { task.progress }

    init(_ task: BGContinuedProcessingTask) {
        self.task = task
        task.expirationHandler = { [weak self] in
            DispatchQueue.main.async { self?.onExpire?() }
        }
    }

    func show(title: String, subtitle: String) { task.updateTitle(title, subtitle: subtitle) }
    func complete(success: Bool) { task.setTaskCompleted(success: success) }
}
```

`.fail` rather than the default `.queue`: when she taps Make she expects it to start now. If iOS refuses, the book still converts in the foreground, and the next time the app is active the start is tried again.

- [ ] **Step 4: Run, expect PASS.**
- [ ] **Step 5: Mutation check.** Drop `appActive` from the start condition: `testNoTaskCanStartFromTheBackground` fails. Restore it.
- [ ] **Step 6: Commit** `feat(ios): one iOS background task carries the books being made`

---

### Task 6: Notices, permission and tap-to-play

**Files:**
- Create: `ios/Audiobookify/Sources/Background/ConversionNotices.swift`
- Modify: `ios/Audiobookify/Sources/AudiobookifyApp.swift` (app delegate adaptor, pending tap)
- Test: `ios/Audiobookify/Tests/ConversionNoticesTests.swift`

**Interfaces:**
- Consumes: Task 3 `Notice`.
- Produces:
  - `@MainActor protocol NoticeCentre { func ask() async -> Bool; func post(_ notice: Notice) }`
  - `@MainActor final class ConversionNotices { init(centre: NoticeCentre, defaults: UserDefaults); func askOnce() async; func send(_ notice: Notice) }`
  - `enum NoticeTap { static func book(folder: String, library: () -> [LibraryBook], wait: () async -> Void, attempts: Int = 20) async -> LibraryBook? }`
  - `@MainActor final class PendingTaps { func receive(_ folder: String, open: ((String) -> Void)?); func deliver(_ open: (String) -> Void) }`
  - `final class NoticeDelegate: NSObject, UNUserNotificationCenterDelegate` with `var onTap: ((String) -> Void)?`
  - `final class SystemNoticeCentre: NoticeCentre`

- [ ] **Step 1: Failing tests**

```swift
import AudiobookifyKit
import XCTest
@testable import Audiobookify

@MainActor
private final class FakeCentre: NoticeCentre {
    var asked = 0
    var posted: [Notice] = []
    func ask() async -> Bool { asked += 1; return true }
    func post(_ notice: Notice) { posted.append(notice) }
}

@MainActor
final class ConversionNoticesTests: XCTestCase {
    private func defaults() -> UserDefaults { UserDefaults(suiteName: UUID().uuidString)! }

    func testPermissionIsAskedOnlyOnce() async {
        let centre = FakeCentre()
        let notices = ConversionNotices(centre: centre, defaults: defaults())
        await notices.askOnce(); await notices.askOnce()
        XCTAssertEqual(centre.asked, 1)
    }

    func testANoticeIsPosted() {
        let centre = FakeCentre()
        ConversionNotices(centre: centre, defaults: defaults()).send(.paused(title: "M"))
        XCTAssertEqual(centre.posted, [.paused(title: "M")])
    }

    func testATapWaitsForTheBookToBeListed() async {
        let book = LibraryBook.sample(folder: URL(fileURLWithPath: "/lib/Malý princ"), files: ["01 A.m4a"])
        var listed: [LibraryBook] = []
        var waits = 0
        let found = await NoticeTap.book(folder: "Malý princ", library: { listed }, wait: { waits += 1; if waits == 3 { listed = [book] } })
        XCTAssertEqual(found?.folder, book.folder)
        XCTAssertEqual(waits, 3)
    }

    func testATapForABookThatNeverAppearsGivesUp() async {
        var waits = 0
        let found = await NoticeTap.book(folder: "X", library: { [] }, wait: { waits += 1 }, attempts: 5)
        XCTAssertNil(found)
        XCTAssertEqual(waits, 5)
    }

    func testATapBeforeTheModelIsReadyIsKept() {
        let taps = PendingTaps()
        var opened: [String] = []
        taps.receive("A", open: nil)
        taps.deliver { opened.append($0) }
        taps.receive("B") { opened.append($0) }
        XCTAssertEqual(opened, ["A", "B"])
    }
}
```

`LibraryBook.sample` exists in the test target (SwipeTests uses it). Folder names compare on the composed `lastPathComponent`, the same way the library names them.

- [ ] **Step 2: Run, expect FAIL to compile.**

- [ ] **Step 3: Implement** `ConversionNotices.swift`

```swift
import AudiobookifyKit
import Foundation
import UserNotifications

@MainActor
protocol NoticeCentre {
    func ask() async -> Bool
    func post(_ notice: Notice)
}

/// Tells her, away from the app, that a book is ready, failed, or paused.
@MainActor
final class ConversionNotices {
    private static let askedKey = "noticesAsked"
    private let centre: NoticeCentre
    private let defaults: UserDefaults

    init(centre: NoticeCentre, defaults: UserDefaults) {
        self.centre = centre
        self.defaults = defaults
    }

    /// On her first Make tap, when why is obvious; never again.
    func askOnce() async {
        guard !defaults.bool(forKey: Self.askedKey) else { return }
        defaults.set(true, forKey: Self.askedKey)
        _ = await centre.ask()
    }

    func send(_ notice: Notice) { centre.post(notice) }
}

enum NoticeTap {
    static let folderKey = "folder"

    /// iCloud may list a just-made book a moment after it is announced.
    static func book(folder: String, library: () -> [LibraryBook], wait: () async -> Void, attempts: Int = 20) async -> LibraryBook? {
        if let book = library().first(where: { $0.folder.lastPathComponent == folder }) { return book }
        guard attempts > 0 else { return nil }
        await wait()
        return await book(folder: folder, library: library, wait: wait, attempts: attempts - 1)
    }
}

/// Taps that arrive before the app is ready are played once it is.
@MainActor
final class PendingTaps {
    private var waiting: [String] = []

    func receive(_ folder: String, open: ((String) -> Void)?) {
        guard let open else { waiting.append(folder); return }
        open(folder)
    }

    func deliver(_ open: (String) -> Void) {
        let folders = waiting
        waiting = []
        folders.forEach(open)
    }
}

final class SystemNoticeCentre: NoticeCentre {
    func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func post(_ notice: Notice) {
        let content = UNMutableNotificationContent()
        content.title = notice.heading
        content.body = notice.body
        content.sound = .default
        if let folder = notice.folder { content.userInfo = [NoticeTap.folderKey: folder] }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
}

/// No banner while she is in the app; a tap on "ready" hands the book's folder on.
final class NoticeDelegate: NSObject, UNUserNotificationCenterDelegate {
    var onTap: ((String) -> Void)?

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [] }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let folder = response.notification.request.content.userInfo[NoticeTap.folderKey] as? String else { return }
        await MainActor.run { onTap?(folder) }
    }
}
```

`AudiobookifyApp.swift`:
- Add `@UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate` and `@State private var taps = PendingTaps()`.
- `AppDelegate: NSObject, UIApplicationDelegate` owns a `let notices = NoticeDelegate()`. In `application(_:didFinishLaunchingWithOptions:)` it sets `UNUserNotificationCenter.current().delegate = notices` and returns true. The delegate must be set before launch finishes, or a cold-launch tap is lost.
- In the `.task` after `model = made`: set `delegate.notices.onTap = { folder in taps.receive(folder, open: { f in Task { await made.playFromNotice(f) } }) }`, then `taps.deliver { f in Task { await made.playFromNotice(f) } }`. Before the model exists, set `delegate.notices.onTap = { taps.receive($0, open: nil) }` in `onAppear` of the `WithLaunchAnimation` content.

`AppModel.playFromNotice(_ folder: String) async` (Task 7 wires it; add it here):
```swift
    /// A tap on "ready": the book plays once the library lists it.
    func playFromNotice(_ folder: String) async {
        let book = await NoticeTap.book(folder: folder, library: { [weak self] in self?.library ?? [] },
                                        wait: { try? await Task.sleep(for: .milliseconds(500)) })
        if let book { await play(book) }
    }
```

- [ ] **Step 4: Run, expect PASS.** Then the full app unit scheme.
- [ ] **Step 5: Commit** `feat(ios): ready, failed and paused notices; a tap on ready plays the book`

---

### Task 7: Wiring, Info.plist, first-tap permission

**Files:**
- Modify: `ios/Audiobookify/project.yml` (`BGTaskSchedulerPermittedIdentifiers`), then `xcodegen generate`
- Modify: `ios/Audiobookify/Sources/AppModel.swift`
- Modify: `ios/Audiobookify/Sources/Views/RootView.swift` (scene phase → `model.isActive`)
- Test: `ios/Audiobookify/Tests/AppModelBackgroundTests.swift`

**Interfaces:**
- Consumes: Tasks 1, 3, 5 and 6.
- Produces: `AppModel.init(..., scheduler: BackgroundScheduling = SystemScheduler(), noticeCentre: NoticeCentre = SystemNoticeCentre(), ...)`, `var isActive: Bool` (set by RootView), `func becameActive()`.

- [ ] **Step 1: Failing tests** (reuse `FakeScheduler`/`FakeCentre`: move both from Tasks 5 and 6 into `ios/Audiobookify/Tests/BackgroundFakes.swift` as internal classes, without `private`).

```swift
import AudiobookifyKit
import XCTest
@testable import Audiobookify

@MainActor
final class AppModelBackgroundTests: XCTestCase {
    let markdown = AppModelBookTests.fixtures.appendingPathComponent("ukazka.md")

    private func model() -> (AppModel, FakeScheduler, FakeCentre, Recorder) {
        let installer = FakeInstaller(); installer.installed = ["sk", "en"]
        let recorder = Recorder(); recorder.holds = true
        let scheduler = FakeScheduler(), centre = FakeCentre()
        let model = AppModel(paths: .temporary(), installer: installer, run: recorder.run,
                             scheduler: scheduler, noticeCentre: centre, defaults: UserDefaults(suiteName: UUID().uuidString)!)
        model.isActive = true
        return (model, scheduler, centre, recorder)
    }

    func testMakingAsksOnceAndStartsTheBackgroundTask() async {
        let (model, scheduler, centre, _) = model()
        await model.open(markdown); await model.make()
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(centre.asked, 1)
        XCTAssertEqual(scheduler.starts.count, 1)
        XCTAssertTrue(scheduler.starts[0].hasPrefix("Making “"))
    }

    func testAwayFromTheAppAFinishedBookIsAnnounced() async {
        let (model, _, centre, recorder) = model()
        await model.open(markdown); await model.make()
        model.isActive = false
        await recorder.finishAll()
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(centre.posted.count, 1)
        if case .ready = centre.posted.first {} else { XCTFail("a ready notice") }
    }

    func testExpiryPausesTheBookAndSaysSo() async {
        let (model, scheduler, centre, _) = model()
        await model.open(markdown); await model.make()
        for _ in 0..<20 { await Task.yield() }
        model.isActive = false
        scheduler.handles[0].onExpire?()
        for _ in 0..<20 { await Task.yield() }
        XCTAssertTrue(model.queue.isPaused)
        XCTAssertEqual(model.queue.waiting.count, 1)
        if case .paused = centre.posted.last {} else { XCTFail("a paused notice") }
        model.isActive = true
        model.becameActive()
        for _ in 0..<20 { await Task.yield() }
        XCTAssertFalse(model.queue.isPaused)
        XCTAssertEqual(scheduler.starts.count, 2)
    }
}
```

- [ ] **Step 2: Run, expect FAIL to compile.**

- [ ] **Step 3: Implement**

`project.yml`, under `info: properties:` next to `UIBackgroundModes`:
```yaml
        # One continued task per batch of books; the suffix is a UUID.
        BGTaskSchedulerPermittedIdentifiers: [com.marcomruz.audiobookify.convert.*]
```

`AppModel`:
- The new init parameters `scheduler`, `noticeCentre`; `defaults` already exists.
- `var isActive = false`
- `private var lastSucceeded = false`
- `@ObservationIgnored private var background: BackgroundConversion!` and `private let notices: ConversionNotices`. Build them in `init` after `queue`:
  ```swift
  notices = ConversionNotices(centre: noticeCentre, defaults: defaults)
  background = BackgroundConversion(scheduler: scheduler, onExpired: { [weak self] in self?.queue.pause() })
  queue.onChange = { [weak self] in self?.backgroundChanged() }
  queue.onPaused = { [weak self] job in self?.notices.send(.paused(title: job.title)) }
  ```
  Extend the `queue.onEnded` from Task 4 so it also does:
  ```swift
  lastSucceeded = { if case .done = state { return true }; return false }()
  if let notice = NoticePlan.notice(after: state, title: request.book.title, appActive: isActive) { notices.send(notice) }
  ```
- `private func backgroundChanged()`:
  ```swift
  let status = BackgroundProgress.status(making: queue.current?.title, fraction: queue.fraction,
                                         nextTitle: queue.waiting.first?.title,
                                         waitingAfter: max(queue.waiting.count - (queue.current == nil ? 1 : 0), 0))
  background.update(status, appActive: isActive, lastSucceeded: lastSucceeded)
  ```
- `func becameActive() { if queue.isPaused { queue.resume() }; backgroundChanged() }`
- `make()`: before `PendingJobs.keep`, call `await notices.askOnce()`.

`RootView`: in `.onChange(of: phase)`, set `model.isActive = now == .active` first. For `.active`, also call `model.becameActive()`. Add `initial: true` to that `onChange`, so a cold launch counts as active.

The paused notice fires from `onPaused`, which only happens on expiry, when the app is by definition in the background. No `isActive` check is needed.

- [ ] **Step 4: Run, expect PASS.** Then the full app unit scheme and the UI scheme on the simulator, and kit `swift test`.
- [ ] **Step 5: Mutation check.** In `becameActive`, drop `queue.resume()`: `testExpiryPausesTheBookAndSaysSo` fails. Restore it.
- [ ] **Step 6: Commit** `feat(ios): books keep being made in the background, with iOS's progress and notices`

---

### Task 8: On the iPhone

**Files:**
- Create: `docs/superpowers/specs/2026-09-30-ios-background-results.md`
- Modify: `CLAUDE.md` (a "Facts that are easy to get wrong" entry, only for what the device proves)

- [ ] **Step 1:** Install on Marco's iPhone: `xcodebuild build -project ios/Audiobookify/Audiobookify.xcodeproj -scheme "Audiobookify iPhone" -destination 'platform=iOS,id=00008140-0014681102BB801C' -derivedDataPath ios/Audiobookify/build-device -allowProvisioningUpdates`, then `xcrun devicectl device install app --device 00008140-0014681102BB801C ios/Audiobookify/build-device/Build/Products/Debug-iphoneos/Audiobookify.app`.
- [ ] **Step 2:** Ask Marco to run the four checks from the spec's "On the iPhone" list, and record each result in the results file:
  - progress on the Lock Screen;
  - the ready tap plays the book;
  - stop from the system UI gives the paused notice, and the book resumes on open;
  - a long English book in the background: whether iOS expired it, and memory.
- [ ] **Step 3:** If `submit` fails with "not permitted" on the device, add `processing` to `UIBackgroundModes`, regenerate, reinstall, and record it in the ledger and in CLAUDE.md.
- [ ] **Step 4: Commit** `docs: background conversion checked on the iPhone`

## Deviations from the spec

- The spec's simulator UI test (make a book, background the app, bring it back) is replaced by `AppModelBackgroundTests` plus the device checks. The UI tests have no way to make a book: that needs the Files picker. And `BGContinuedProcessingTask` needs a real device to show anything.
