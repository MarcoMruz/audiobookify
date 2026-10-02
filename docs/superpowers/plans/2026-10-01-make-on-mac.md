# Make It on the Mac Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** When her Mac app is open, a book she makes on the iPhone is made by the Mac through iCloud, and the phone takes it back if the Mac goes away.

**Architecture:** The hand-over rules live in the kit as pure, tested code: the request files, the presence rule, the status rule, the Mac's claim rule and the request-folder index. The iPhone's `AppModel` hands books over in `make()` and follows them through a request watcher. The Mac's new `PhoneRequests` claims requests, sends them to the sidecar under the request id, and keeps `claim.json` fresh. The sidecar learns to take a job id and use it as the manifest id, so the phone recognises the finished book.

**Tech Stack:** Swift 6 / SwiftUI (iPhone, Mac), AudiobookifyKit (SwiftPM), `NSMetadataQuery`, `NSFileCoordinator`, `NSUbiquitousKeyValueStore`, Python sidecar (pytest), XcodeGen.

**Spec:** `docs/superpowers/specs/2026-09-30-make-on-mac-design.md`

## Global Constraints

- iCloud container `iCloud.com.marcomruz.audiobookify`; key-value store shared by bundle id, team `TBW9DM524F`.
- Presence key `macSeen`, written every 60 s; the Mac counts as there under 3 minutes old.
- Hand-over folder `Audiobookify/.requests/<id>/` in the library: the book, `request.json` (written last), `claim.json` (every 30 s), `failed.json`.
- `request.json` fields: `id`, `file`, `chapters`, `language`, `speed`, `singleFile`, `requestedAt`. `claim.json`: `updatedAt`, `fraction`. `failed.json`: `message`, `suggestion`.
- Take-back: no claim 3 minutes after `requestedAt`, or a claim not updated for 3 minutes.
- All writes use `NSFileCoordinator`; names composed (`ComposedNames`).
- The finished book's manifest `id` is the request `id`.
- Wording (no jargon, added to `Wording.all`): "Being made on your Mac", "From iPhone". Failure wording is the converter's own.
- The phone runs no background task for a book being made on the Mac.
- No direct Wi‑Fi link, no "send to Mac" button, no Mac → phone hand-over.
- Repo rules (CLAUDE.md): after editing a `project.yml`, run `xcodegen generate` there and commit the project; the iPhone test target does not link the kit; iPhone tests use `-destination 'platform=iOS Simulator,name=iPhone 17e'`.
- Code style (AGENTS.md): functional iteration over loops, immutable values, comments only for a non-obvious why.

## Review Focus

1. **Phone app ended by iOS while the Mac makes the book.** On relaunch the job must follow the Mac again, not make the book a second time. Pinned in Task 5 (`testARelaunchFollowsTheMacAgain`).
2. **Mac app restarted mid-book.** Its old `claim.json` is still there, but it is not running the job. It must claim and make the book again, not ignore it. Pinned in Task 1 (`testARequestClaimedByAnEarlierRunIsClaimedAgain`).
3. **She stops the phone's book on the Mac's job board.** The phone must show it as stopped there, not take it back and make it. Pinned in Task 7 (`stopping a phone's book on the Mac writes failed.json`) and Task 6 (`testAFailureFromTheMacEndsTheJob`).
4. **The Mac deletes the folder before the book reaches the phone's listing.** iCloud delivers the two in any order. The phone must wait for the book, not take it back at once. Pinned in Task 1 (`testAGoneFolderWaitsForTheBook`).
5. **The Mac is there but the phone has no voice for the book's language.** It must hand over without downloading the voice. Pinned in Task 5 (`testHandingOverNeedsNoVoiceOnThePhone`).

---

## File Structure

| File | Responsibility |
|---|---|
| `kit/Sources/AudiobookifyKit/HandOff/HandOff.swift` (new) | Request, claim and failure records; folder paths; coordinated write/read/remove; `send`; presence rule; ids |
| `kit/Sources/AudiobookifyKit/HandOff/HandOffStatus.swift` (new) | Pure status rule (phone) and claim rule (Mac) |
| `kit/Sources/AudiobookifyKit/HandOff/RequestWatcher.swift` (new) | `RequestFolder`, the pure index from iCloud items, `RequestWatching`, `CloudRequestWatcher`, `FolderRequestWatcher` |
| `kit/Sources/AudiobookifyKit/Conversion/ConversionQueue.swift` | `.onMac` state and its transitions |
| `kit/Sources/AudiobookifyKit/Wording/Wording.swift` | New strings |
| `kit/Tests/AudiobookifyKitTests/HandOffTests.swift` (new) | Tests for the three new kit files |
| `kit/Tests/AudiobookifyKitTests/ConversionQueueTests.swift` | `.onMac` tests |
| `cli/audiobookify/jobs.py`, `sidecar.py`, `library.py` | Optional job id from the request, used as the manifest id |
| `cli/tests/test_jobs.py`, `test_sidecar.py`, `test_library.py` | Tests for it |
| `ios/Audiobookify/Sources/Background/PendingJobs.swift` | `handOffID` kept with her choices |
| `ios/Audiobookify/Sources/AppModel.swift` | Hand over in `make()`, follow, take back, stop, restore |
| `ios/Audiobookify/Sources/Views/ShelvesView.swift`, `Views/JobRow.swift` | Row for a book on the Mac; Stop through the model |
| `ios/Audiobookify/Tests/AppModelHandOffTests.swift` (new) | Phone hand-over tests |
| `app/Audiobookify/Services/MacPresence.swift` (new) | `macSeen` every 60 s |
| `app/Audiobookify/Models/PhoneRequests.swift` (new) | Claim, submit, refresh claims, done/failed/cancel |
| `app/Audiobookify/Services/Sidecar.swift` | `convert(... id:)`, optional chapters |
| `app/Audiobookify/Models/ConversionModel.swift` | Wires presence and phone requests; routes job events |
| `app/Audiobookify/Views/JobRow.swift`, `Views/LibrarySidebar.swift` | "From iPhone" |
| `app/project.yml` | New files in the `AudiobookifyChecks` target |
| `app/Tests/main.swift` | Mac checks |
| `docs/superpowers/specs/2026-10-01-make-on-mac-results.md` (new) | Two-device manual results |

## Setup (before Task 1)

```bash
cd ~/development/tts-app
git checkout -b feat/make-on-mac --no-track main
```

---

### Task 1: Kit — hand-over records, presence, status and claim rules

**Files:**
- Create: `kit/Sources/AudiobookifyKit/HandOff/HandOff.swift`
- Create: `kit/Sources/AudiobookifyKit/HandOff/HandOffStatus.swift`
- Modify: `kit/Sources/AudiobookifyKit/Wording/Wording.swift`
- Test: `kit/Tests/AudiobookifyKitTests/HandOffTests.swift`

**Interfaces:**
- Produces:
  - `struct HandOffRequest: Codable, Equatable, Sendable { id: String; file: String; chapters: [Int]?; language: String?; speed: String; singleFile: Bool; requestedAt: Double }`
  - `struct HandOffClaim: Codable, Equatable, Sendable { updatedAt: Double; fraction: Double? }`
  - `struct HandOffFailure: Codable, Equatable, Sendable { message: String; suggestion: String }`
  - `enum HandOff` with: `folderName = ".requests"`, `requestFile`, `claimFile`, `failedFile`, `presenceKey = "macSeen"`, `patience: TimeInterval = 180`, `folder(in:) -> URL`, `folder(for:in:) -> URL`, `send(_:book:into:) throws -> URL`, `write(_:named:in:) throws`, `read(_:named:in:) -> T?`, `remove(_:)`, `isMacThere(seen:now:) -> Bool`
  - `struct HandOffSnapshot: Equatable { request: HandOffRequest?; claim: HandOffClaim?; failure: HandOffFailure? }` with `static let gone`
  - `enum HandOffStatus: Equatable { case sent, making(fraction: Double?), finishing, done, failed(message: String, suggestion: String), takeBack }`
  - `HandOff.status(_:bookListed:lastHeard:now:) -> HandOffStatus`
  - `HandOff.lastHeard(_ previous: Date, _ snapshot: HandOffSnapshot) -> Date`
  - `enum MacTake { static func toClaim(_ folders: [String: RequestFolderFacts], taken: Set<String>) -> [String]; static func gone(_ taken: Set<String>, present: Set<String>) -> Set<String> }`, with `struct RequestFolderFacts: Equatable { hasRequest: Bool; hasFailure: Bool }`
  - `Wording.beingMadeOnMac`, `Wording.onMac(fraction:)`, `Wording.fromIPhone`, `Wording.stoppedOnMac`, `Wording.stoppedOnMacSuggestion`

- [ ] **Step 1: Write the failing tests**

```swift
// kit/Tests/AudiobookifyKitTests/HandOffTests.swift
import XCTest
@testable import AudiobookifyKit

final class HandOffTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000_000)
    private func temp() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    private func request(at time: Double = 1_000_000) -> HandOffRequest {
        HandOffRequest(id: "abc", file: "kniha.epub", chapters: [0, 2], language: "sk", speed: "normal",
                       singleFile: false, requestedAt: time)
    }

    // Presence
    func testTheMacSeenUnderThreeMinutesAgoIsThere() {
        XCTAssertTrue(HandOff.isMacThere(seen: now.timeIntervalSince1970 - 179, now: now))
        XCTAssertFalse(HandOff.isMacThere(seen: now.timeIntervalSince1970 - 181, now: now))
        XCTAssertFalse(HandOff.isMacThere(seen: nil, now: now))
    }

    // Records
    func testRequestAndClaimRoundTrip() throws {
        let folder = try temp()
        try HandOff.write(request(), named: HandOff.requestFile, in: folder)
        try HandOff.write(HandOffClaim(updatedAt: 5, fraction: 0.4), named: HandOff.claimFile, in: folder)
        XCTAssertEqual(HandOff.read(HandOffRequest.self, named: HandOff.requestFile, in: folder), request())
        XCTAssertEqual(HandOff.read(HandOffClaim.self, named: HandOff.claimFile, in: folder), HandOffClaim(updatedAt: 5, fraction: 0.4))
    }

    func testARequestMissingAFieldIsIgnored() throws {
        let folder = try temp()
        try Data(#"{"id":"abc","file":"kniha.epub"}"#.utf8).write(to: folder.appendingPathComponent(HandOff.requestFile))
        XCTAssertNil(HandOff.read(HandOffRequest.self, named: HandOff.requestFile, in: folder))
    }

    func testWritingIntoAFolderThatIsGoneFails() throws {
        let gone = try temp().appendingPathComponent("gone")
        XCTAssertThrowsError(try HandOff.write(HandOffClaim(updatedAt: 1, fraction: nil), named: HandOff.claimFile, in: gone))
    }

    func testSendingCopiesTheBookThenWritesTheRequest() throws {
        let library = try temp(), here = try temp()
        let book = here.appendingPathComponent("Ľúbostná kniha.md")
        try Data("# Kniha".utf8).write(to: book)
        var sent = request(); sent = HandOffRequest(id: "abc", file: book.lastPathComponent, chapters: nil, language: nil,
                                                    speed: "normal", singleFile: true, requestedAt: 1)
        let folder = try HandOff.send(sent, book: book, into: library)
        XCTAssertEqual(folder, HandOff.folder(for: "abc", in: library))
        XCTAssertEqual(Set(ComposedNames.namesOnDisk(in: folder)),
                       [book.lastPathComponent.precomposedStringWithCanonicalMapping, HandOff.requestFile])
        XCTAssertEqual(HandOff.read(HandOffRequest.self, named: HandOff.requestFile, in: folder), sent)
        XCTAssertTrue(FileManager.default.fileExists(atPath: book.path), "the phone keeps its own copy")
    }

    func testRemovingAFolderThatIsGoneIsQuiet() throws {
        HandOff.remove(try temp().appendingPathComponent("gone"))
    }

    // Status (phone)
    private func status(_ snapshot: HandOffSnapshot, listed: Bool = false, lastHeard: Double = 1_000_000,
                        at time: Double) -> HandOffStatus {
        HandOff.status(snapshot, bookListed: listed, lastHeard: Date(timeIntervalSince1970: lastHeard),
                       now: Date(timeIntervalSince1970: time))
    }

    func testUnclaimedForThreeMinutesIsTakenBack() {
        let sent = HandOffSnapshot(request: request(), claim: nil, failure: nil)
        XCTAssertEqual(status(sent, at: 1_000_179), .sent)
        XCTAssertEqual(status(sent, at: 1_000_180), .takeBack)
    }

    func testAFreshClaimShowsItsFraction() {
        let claimed = HandOffSnapshot(request: request(), claim: HandOffClaim(updatedAt: 1_000_500, fraction: 0.4), failure: nil)
        XCTAssertEqual(status(claimed, at: 1_000_600), .making(fraction: 0.4))
    }

    func testAClaimStaleForThreeMinutesIsTakenBack() {
        let claimed = HandOffSnapshot(request: request(), claim: HandOffClaim(updatedAt: 1_000_500, fraction: 0.4), failure: nil)
        XCTAssertEqual(status(claimed, at: 1_000_680), .takeBack)
    }

    func testAFailureEndsIt() {
        let failed = HandOffSnapshot(request: request(), claim: nil, failure: HandOffFailure(message: "m", suggestion: "s"))
        XCTAssertEqual(status(failed, at: 1_000_001), .failed(message: "m", suggestion: "s"))
    }

    func testTheBookListedIsDoneWhateverTheFolderSays() {
        let failed = HandOffSnapshot(request: request(), claim: nil, failure: HandOffFailure(message: "m", suggestion: "s"))
        XCTAssertEqual(status(failed, listed: true, at: 1_000_001), .done)
        XCTAssertEqual(status(.gone, listed: true, at: 1_000_001), .done)
    }

    func testAGoneFolderWaitsForTheBook() {
        XCTAssertEqual(status(.gone, lastHeard: 1_000_500, at: 1_000_600), .finishing)
        XCTAssertEqual(status(.gone, lastHeard: 1_000_500, at: 1_000_680), .takeBack)
    }

    func testLastHeardMovesWithAFresherClaim() {
        let previous = Date(timeIntervalSince1970: 100)
        let claimed = HandOffSnapshot(request: request(), claim: HandOffClaim(updatedAt: 200, fraction: nil), failure: nil)
        XCTAssertEqual(HandOff.lastHeard(previous, claimed), Date(timeIntervalSince1970: 200))
        XCTAssertEqual(HandOff.lastHeard(Date(timeIntervalSince1970: 300), claimed), Date(timeIntervalSince1970: 300))
        XCTAssertEqual(HandOff.lastHeard(previous, .gone), previous)
    }

    // Claim rule (Mac)
    func testOnlyCompleteUnfailedRequestsNotTakenAreClaimed() {
        let folders: [String: RequestFolderFacts] = [
            "new": .init(hasRequest: true, hasFailure: false),
            "halfSynced": .init(hasRequest: false, hasFailure: false),
            "failed": .init(hasRequest: true, hasFailure: true),
            "mine": .init(hasRequest: true, hasFailure: false),
        ]
        XCTAssertEqual(MacTake.toClaim(folders, taken: ["mine"]), ["new"])
    }

    func testARequestClaimedByAnEarlierRunIsClaimedAgain() {
        // A claim.json left by a Mac app that quit is not this run's claim.
        XCTAssertEqual(MacTake.toClaim(["old": .init(hasRequest: true, hasFailure: false)], taken: []), ["old"])
    }

    func testAFolderGoneWhileTakenIsCancelled() {
        XCTAssertEqual(MacTake.gone(["a", "b"], present: ["b", "c"]), ["a"])
    }

    // Wording
    func testOnMacWording() {
        XCTAssertEqual(Wording.onMac(fraction: nil), "Being made on your Mac")
        XCTAssertEqual(Wording.onMac(fraction: 0.4), "Being made on your Mac · 40 %")
        XCTAssertTrue(Wording.all.contains(Wording.fromIPhone))
    }
}
```

- [ ] **Step 2: Run the tests to verify they fail**

Run: `cd kit && swift test --filter HandOffTests`
Expected: build fails with "cannot find 'HandOff' in scope".

- [ ] **Step 3: Write `HandOff.swift`**

```swift
import Foundation

/// What the phone asks the Mac to make (spec: make-on-mac § 2).
public struct HandOffRequest: Codable, Equatable, Sendable {
    public let id: String
    public let file: String
    public let chapters: [Int]?
    public let language: String?
    public let speed: String
    public let singleFile: Bool
    public let requestedAt: Double

    public init(id: String, file: String, chapters: [Int]?, language: String?, speed: String, singleFile: Bool,
                requestedAt: Double) {
        (self.id, self.file, self.chapters, self.language) = (id, file, chapters, language)
        (self.speed, self.singleFile, self.requestedAt) = (speed, singleFile, requestedAt)
    }
}

public struct HandOffClaim: Codable, Equatable, Sendable {
    public let updatedAt: Double
    public let fraction: Double?
    public init(updatedAt: Double, fraction: Double?) { (self.updatedAt, self.fraction) = (updatedAt, fraction) }
}

public struct HandOffFailure: Codable, Equatable, Sendable {
    public let message: String
    public let suggestion: String
    public init(message: String, suggestion: String) { (self.message, self.suggestion) = (message, suggestion) }
}

/// The phone's books made on the Mac, through a folder in the shared library.
public enum HandOff {
    /// A dot-folder with no manifest, so the library listings skip it.
    public static let folderName = ".requests"
    public static let requestFile = "request.json"
    public static let claimFile = "claim.json"
    public static let failedFile = "failed.json"
    public static let presenceKey = "macSeen"
    /// How long the phone waits for the Mac: to be seen, to claim, or to report again.
    public static let patience: TimeInterval = 180

    public static func folder(in library: URL) -> URL { library.appendingPathComponent(folderName, isDirectory: true) }

    public static func folder(for id: String, in library: URL) -> URL {
        folder(in: library).appendingPathComponent(id, isDirectory: true)
    }

    public static func isMacThere(seen: Double?, now: Date) -> Bool {
        guard let seen else { return false }
        return now.timeIntervalSince1970 - seen < patience
    }

    /// The book first, `request.json` last, so the Mac never sees a request without its book.
    @discardableResult
    public static func send(_ request: HandOffRequest, book: URL, into library: URL) throws -> URL {
        let target = folder(for: request.id, in: library)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try coordinatedWrite(at: target.appendingPathComponent(request.file.precomposedStringWithCanonicalMapping)) { url in
            let staged = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.copyItem(at: book, to: staged)
            _ = try ComposedNames.move(staged, to: url.deletingLastPathComponent(), named: url.lastPathComponent)
        }
        try write(request, named: requestFile, in: target)
        return target
    }

    /// Fails when the folder is gone: a claim must never bring back a request the phone took back.
    public static func write<T: Encodable>(_ value: T, named name: String, in folder: URL) throws {
        guard FileManager.default.fileExists(atPath: folder.path) else { throw CocoaError(.fileNoSuchFile) }
        let data = try JSONEncoder().encode(value)
        try coordinatedWrite(at: folder.appendingPathComponent(name)) { try data.write(to: $0, options: .atomic) }
    }

    public static func read<T: Decodable>(_ type: T.Type, named name: String, in folder: URL) -> T? {
        var coordination: NSError?
        var data: Data?
        NSFileCoordinator().coordinate(readingItemAt: folder.appendingPathComponent(name), options: [], error: &coordination) {
            data = try? Data(contentsOf: $0)
        }
        return data.flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    public static func remove(_ folder: URL) {
        var coordination: NSError?
        NSFileCoordinator().coordinate(writingItemAt: folder, options: .forDeleting, error: &coordination) {
            try? FileManager.default.removeItem(at: $0)
        }
    }

    private static func coordinatedWrite(at url: URL, _ body: (URL) throws -> Void) throws {
        var coordination: NSError?
        var outcome: Result<Void, Error> = .success(())
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordination) { target in
            outcome = Result { try body(target) }
        }
        if let coordination { throw coordination }
        try outcome.get()
    }
}
```

- [ ] **Step 4: Write `HandOffStatus.swift`**

```swift
import Foundation

/// What the phone has read of one request folder; all nil once the folder is gone.
public struct HandOffSnapshot: Equatable, Sendable {
    public var request: HandOffRequest?
    public var claim: HandOffClaim?
    public var failure: HandOffFailure?
    public static let gone = HandOffSnapshot(request: nil, claim: nil, failure: nil)

    public init(request: HandOffRequest?, claim: HandOffClaim?, failure: HandOffFailure?) {
        (self.request, self.claim, self.failure) = (request, claim, failure)
    }
}

public enum HandOffStatus: Equatable, Sendable {
    /// Not claimed yet.
    case sent
    case making(fraction: Double?)
    /// The Mac removed the folder; the finished book has not reached this phone's listing yet.
    case finishing
    case done
    case failed(message: String, suggestion: String)
    /// The Mac is gone: the phone makes the book itself.
    case takeBack
}

extension HandOff {
    /// `lastHeard` is when the phone sent the request or last saw a fresh claim.
    public static func status(_ snapshot: HandOffSnapshot, bookListed: Bool, lastHeard: Date, now: Date) -> HandOffStatus {
        if bookListed { return .done }
        if let failure = snapshot.failure { return .failed(message: failure.message, suggestion: failure.suggestion) }
        let waited = { (since: Double) in now.timeIntervalSince1970 - since >= patience }
        if let claim = snapshot.claim { return waited(claim.updatedAt) ? .takeBack : .making(fraction: claim.fraction) }
        if let request = snapshot.request { return waited(request.requestedAt) ? .takeBack : .sent }
        return waited(lastHeard.timeIntervalSince1970) ? .takeBack : .finishing
    }

    public static func lastHeard(_ previous: Date, _ snapshot: HandOffSnapshot) -> Date {
        max(previous, snapshot.claim.map { Date(timeIntervalSince1970: $0.updatedAt) } ?? previous)
    }
}

/// What the Mac needs to know about a request folder to decide whether to take it.
public struct RequestFolderFacts: Equatable, Sendable {
    public let hasRequest: Bool
    public let hasFailure: Bool
    public init(hasRequest: Bool, hasFailure: Bool) { (self.hasRequest, self.hasFailure) = (hasRequest, hasFailure) }
}

/// The Mac's side: which requests to take, and which it took that are gone.
public enum MacTake {
    /// An old claim.json from an earlier run does not count: only `taken`, this run's, does.
    public static func toClaim(_ folders: [String: RequestFolderFacts], taken: Set<String>) -> [String] {
        folders.filter { $0.value.hasRequest && !$0.value.hasFailure && !taken.contains($0.key) }.keys.sorted()
    }

    public static func gone(_ taken: Set<String>, present: Set<String>) -> Set<String> { taken.subtracting(present) }
}
```

- [ ] **Step 5: Add the wording**

In `kit/Sources/AudiobookifyKit/Wording/Wording.swift`, after the "Shelves" block:

```swift
    // Made on the Mac
    public static let beingMadeOnMac = "Being made on your Mac"
    public static func onMac(fraction: Double?) -> String {
        fraction.map { "\(beingMadeOnMac) · \(Int((min(max($0, 0), 1) * 100).rounded(.down))) %" } ?? beingMadeOnMac
    }
    public static let fromIPhone = "From iPhone"
    public static let stoppedOnMac = "Stopped on your Mac."
    public static let stoppedOnMacSuggestion = "To make it, open the book again."
```

and append `beingMadeOnMac, fromIPhone, stoppedOnMac, stoppedOnMacSuggestion` to `Wording.all`.

- [ ] **Step 6: Run the tests to verify they pass**

Run: `cd kit && swift test --filter "HandOffTests|WordingTests"`
Expected: PASS (WordingTests covers the no-jargon rule over `Wording.all`).

- [ ] **Step 7: Commit**

```bash
git add kit/Sources/AudiobookifyKit/HandOff kit/Sources/AudiobookifyKit/Wording/Wording.swift kit/Tests/AudiobookifyKitTests/HandOffTests.swift
git commit -m "feat(kit): the phone's request to the Mac, its claim, and when to take it back"
```

---

### Task 2: Kit — a queued job that is being made on the Mac

**Files:**
- Modify: `kit/Sources/AudiobookifyKit/Conversion/ConversionQueue.swift`
- Test: `kit/Tests/AudiobookifyKitTests/ConversionQueueTests.swift`

**Interfaces:**
- Consumes: `Wording.onMac(fraction:)` (Task 1)
- Produces on `ConversionQueue`:
  - `State.onMac(Double?)`
  - `func addOnMac(_ request: ConversionRequest) -> UUID`
  - `func macProgress(_ id: UUID, fraction: Double?)`
  - `func macFinished(_ id: UUID, folder: URL)` → state `.done(folder)`, calls `onEnded`
  - `func macFailed(_ id: UUID, message: String, suggestion: String)` → `.failed`, calls `onEnded`
  - `func takeBack(_ id: UUID)` → `.waiting` at the front of the waiting line, then starts it
  - `stop(_:)` on an `.onMac` job → `.stopped`, calls `onEnded`
  - `making` includes `.onMac` jobs; `current`, `isConverting` and `waiting` do not

- [ ] **Step 1: Write the failing tests** (append inside `ConversionQueueTests`)

```swift
    func testABookOnTheMacIsNotMadeHere() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        let id = queue.addOnMac(request("Na Macu"))
        await settle()
        XCTAssertEqual(gate.started, [])
        XCTAssertEqual(queue.jobs.first?.state, .onMac(nil))
        XCTAssertFalse(queue.isConverting)
        XCTAssertEqual(queue.making.map(\.id), [id])
        XCTAssertEqual(queue.status(of: queue.jobs[0]), "Being made on your Mac")
    }

    func testTheMacsProgressShows() {
        let queue = ConversionQueue(run: Gate().run)
        let id = queue.addOnMac(request("Na Macu"))
        queue.macProgress(id, fraction: 0.4)
        XCTAssertEqual(queue.status(of: queue.jobs[0]), "Being made on your Mac · 40 %")
    }

    func testFinishedOnTheMacEndsTheJob() {
        let queue = ConversionQueue(run: Gate().run)
        var ended: [ConversionQueue.State] = []
        queue.onEnded = { _, state in ended.append(state) }
        let id = queue.addOnMac(request("Na Macu"))
        queue.macFinished(id, folder: URL(fileURLWithPath: "/lib/Na Macu"))
        XCTAssertEqual(ended, [.done(URL(fileURLWithPath: "/lib/Na Macu"))])
        queue.macFinished(id, folder: URL(fileURLWithPath: "/lib/Na Macu"))
        XCTAssertEqual(ended.count, 1, "a second report changes nothing")
    }

    func testFailedOnTheMacEndsTheJob() {
        let queue = ConversionQueue(run: Gate().run)
        var ended: [ConversionQueue.State] = []
        queue.onEnded = { _, state in ended.append(state) }
        let id = queue.addOnMac(request("Na Macu"))
        queue.macFailed(id, message: "m", suggestion: "s")
        XCTAssertEqual(ended, [.failed(message: "m", suggestion: "s")])
    }

    func testTakenBackItIsMadeHereFirst() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        queue.add(request("Prvá"))
        queue.add(request("Druhá"))
        let id = queue.addOnMac(request("Na Macu"))
        await settle()
        queue.takeBack(id)
        gate.finish("Prvá")
        await settle()
        XCTAssertEqual(gate.started, ["Prvá", "Na Macu"])
    }

    func testStoppingABookOnTheMacEndsIt() {
        let queue = ConversionQueue(run: Gate().run)
        var ended: [ConversionQueue.State] = []
        queue.onEnded = { _, state in ended.append(state) }
        let id = queue.addOnMac(request("Na Macu"))
        queue.stop(id)
        XCTAssertEqual(ended, [.stopped])
        XCTAssertEqual(queue.jobs.first?.state, .stopped)
    }
```

- [ ] **Step 2: Run to verify they fail**

Run: `cd kit && swift test --filter ConversionQueueTests`
Expected: build fails: "type 'ConversionQueue.State' has no member 'onMac'".

- [ ] **Step 3: Implement**

In `ConversionQueue.swift`:

```swift
    public enum State: Equatable {
        case waiting, converting(ConversionProgress?), onMac(Double?), done(URL),
             failed(message: String, suggestion: String), stopped
    }
```

Add after `add(_:)`:

```swift
    /// A book her Mac is making: listed and stoppable, never run here unless taken back.
    @discardableResult
    public func addOnMac(_ request: ConversionRequest) -> UUID {
        let id = UUID()
        requests[id] = request
        jobs.append(Job(id: id, title: request.book.title, state: .onMac(nil)))
        onChange?()
        return id
    }

    public func macProgress(_ id: UUID, fraction: Double?) {
        guard isOnMac(id) else { return }
        update(id, .onMac(fraction))
    }

    public func macFinished(_ id: UUID, folder: URL) { endOnMac(id, .done(folder)) }

    public func macFailed(_ id: UUID, message: String, suggestion: String) {
        endOnMac(id, .failed(message: message, suggestion: suggestion))
    }

    /// The Mac went away: made here, ahead of the books already waiting.
    public func takeBack(_ id: UUID) {
        guard isOnMac(id), let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        let job = Job(id: id, title: jobs[index].title, state: .waiting)
        let rest = jobs.filter { $0.id != id }
        let front = rest.firstIndex { $0.state == .waiting } ?? rest.endIndex
        jobs = Array(rest[..<front]) + [job] + Array(rest[front...])
        onChange?()
        startNext()
    }

    private func isOnMac(_ id: UUID) -> Bool {
        guard case .onMac = jobs.first(where: { $0.id == id })?.state else { return false }
        return true
    }

    private func endOnMac(_ id: UUID, _ state: State) {
        guard isOnMac(id), let request = requests[id] else { return }
        update(id, state)
        onEnded?(request, state)
        requests[id] = nil
        onChange?()
    }
```

Change `stop(_:)`:

```swift
    public func stop(_ id: UUID) {
        if id == runningID { task?.cancel(); return }
        if isOnMac(id) { endOnMac(id, .stopped); return }
        guard let index = jobs.firstIndex(where: { $0.id == id }), jobs[index].state == .waiting else { return }
        jobs[index].state = .stopped
        if let request = requests[id] { onEnded?(request, .stopped) }
        requests[id] = nil
        onChange?()
    }
```

Change `making`, `status(of:)` and `isFinished`:

```swift
    public var making: [Job] {
        jobs.filter {
            switch $0.state { case .converting, .onMac: return true; default: return false }
        }
    }
```

```swift
        case .onMac(let fraction): return Wording.onMac(fraction: fraction)
```

```swift
        case .waiting, .converting, .onMac: return false
```

- [ ] **Step 4: Run to verify they pass**

Run: `cd kit && swift test --filter ConversionQueueTests`
Expected: PASS, the existing queue tests included.

- [ ] **Step 5: Commit**

```bash
git add kit/Sources/AudiobookifyKit/Conversion/ConversionQueue.swift kit/Tests/AudiobookifyKitTests/ConversionQueueTests.swift
git commit -m "feat(kit): a queued book can be made on the Mac, and taken back"
```

---

### Task 3: Kit — watching the request folders

**Files:**
- Create: `kit/Sources/AudiobookifyKit/HandOff/RequestWatcher.swift`
- Test: `kit/Tests/AudiobookifyKitTests/HandOffTests.swift` (append)

**Interfaces:**
- Consumes: `CloudItem` (`Library/CloudIndex.swift`), `HandOff`, `HandOffSnapshot`, `RequestFolderFacts` (Task 1)
- Produces:
  - `struct RequestFolder: Equatable, Sendable { id: String; url: URL; downloaded: Set<String>; present: Set<String> }`, with `var facts: RequestFolderFacts` and `func snapshot() -> HandOffSnapshot` (reads only files already downloaded)
  - `enum RequestIndex { static func folders(from: [CloudItem], in library: URL) -> [String: RequestFolder]; static func toFetch(_: [CloudItem], in library: URL, books: Bool) -> [URL] }`
  - `@MainActor protocol RequestWatching: AnyObject { var folders: [String: RequestFolder] { get }; var onChange: (() -> Void)? { get set }; func start(); func refresh() }`
  - `CloudRequestWatcher(library: URL, fetchBooks: Bool)`, `FolderRequestWatcher(library: URL)`

- [ ] **Step 1: Write the failing tests** (append to `HandOffTests`)

```swift
    private let library = URL(fileURLWithPath: "/c/Documents")
    private func item(_ path: String, downloaded: Bool = true) -> CloudItem {
        CloudItem(url: library.appendingPathComponent(path), isDownloaded: downloaded, isDownloading: false, percent: 0)
    }

    func testRequestFoldersAreFoundAndBooksAreNot() {
        let folders = RequestIndex.folders(from: [
            item(".requests/abc/request.json"), item(".requests/abc/kniha.epub", downloaded: false),
            item("Kniha/audiobook.json"), item(".requests/abc"),
        ], in: library)
        XCTAssertEqual(Array(folders.keys), ["abc"])
        XCTAssertEqual(folders["abc"]?.downloaded, ["request.json"])
        XCTAssertEqual(folders["abc"]?.present, ["request.json", "kniha.epub"])
        XCTAssertEqual(folders["abc"]?.facts, RequestFolderFacts(hasRequest: true, hasFailure: false))
    }

    func testARequestStillInICloudIsNotYetARequest() {
        let folders = RequestIndex.folders(from: [item(".requests/abc/request.json", downloaded: false)], in: library)
        XCTAssertEqual(folders["abc"]?.facts.hasRequest, false)
    }

    func testTheRecordsAreFetchedAndTheBookOnlyOnTheMac() {
        let items = [item(".requests/abc/request.json", downloaded: false), item(".requests/abc/kniha.epub", downloaded: false),
                     item(".requests/abc/claim.json")]
        XCTAssertEqual(RequestIndex.toFetch(items, in: library, books: false).map(\.lastPathComponent), ["request.json"])
        XCTAssertEqual(Set(RequestIndex.toFetch(items, in: library, books: true).map(\.lastPathComponent)),
                       ["request.json", "kniha.epub"])
    }

    @MainActor
    func testAFolderWatcherReadsTheRecords() throws {
        let library = try temp()
        let folder = HandOff.folder(for: "abc", in: library)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try HandOff.write(request(), named: HandOff.requestFile, in: folder)
        try HandOff.write(HandOffClaim(updatedAt: 7, fraction: 0.5), named: HandOff.claimFile, in: folder)
        let watcher = FolderRequestWatcher(library: library)
        watcher.refresh()
        XCTAssertEqual(watcher.folders["abc"]?.snapshot(),
                       HandOffSnapshot(request: request(), claim: HandOffClaim(updatedAt: 7, fraction: 0.5), failure: nil))
    }
```

- [ ] **Step 2: Run to verify they fail**

Run: `cd kit && swift test --filter HandOffTests`
Expected: build fails: "cannot find 'RequestIndex' in scope".

- [ ] **Step 3: Implement `RequestWatcher.swift`**

```swift
import Foundation

/// One `.requests/<id>/` folder: the names iCloud lists, and those already on this device.
public struct RequestFolder: Equatable, Sendable {
    public let id: String
    public let url: URL
    public let downloaded: Set<String>
    public let present: Set<String>

    public init(id: String, url: URL, downloaded: Set<String>, present: Set<String>) {
        (self.id, self.url, self.downloaded, self.present) = (id, url, downloaded, present)
    }

    public var facts: RequestFolderFacts {
        RequestFolderFacts(hasRequest: downloaded.contains(HandOff.requestFile), hasFailure: downloaded.contains(HandOff.failedFile))
    }

    public func snapshot() -> HandOffSnapshot {
        func read<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
            downloaded.contains(name) ? HandOff.read(type, named: name, in: url) : nil
        }
        return HandOffSnapshot(request: read(HandOffRequest.self, HandOff.requestFile),
                               claim: read(HandOffClaim.self, HandOff.claimFile),
                               failure: read(HandOffFailure.self, HandOff.failedFile))
    }
}

public enum RequestIndex {
    public static func folders(from items: [CloudItem], in library: URL) -> [String: RequestFolder] {
        let placed = items.compactMap { item in place(of: item, in: library).map { (id: $0.id, name: $0.name, item: item) } }
        return Dictionary(grouping: placed, by: \.id).mapValues { entries in
            let id = entries[0].id
            return RequestFolder(id: id, url: HandOff.folder(for: id, in: library),
                                 downloaded: Set(entries.filter(\.item.isDownloaded).map(\.name)),
                                 present: Set(entries.map(\.name)))
        }
    }

    /// The records are tiny and always fetched; the book only by the Mac, which makes it.
    public static func toFetch(_ items: [CloudItem], in library: URL, books: Bool) -> [URL] {
        let records: Set<String> = [HandOff.requestFile, HandOff.claimFile, HandOff.failedFile]
        return items.filter { item in
            guard !item.isDownloaded, let place = place(of: item, in: library) else { return false }
            return records.contains(place.name) || books
        }.map(\.url)
    }

    /// `.requests/<id>/<name>` directly under the library; anything else is not a request file.
    private static func place(of item: CloudItem, in library: URL) -> (id: String, name: String)? {
        let parts = comparable(item.url), base = comparable(library)
        guard parts.count == base.count + 3, Array(parts.prefix(base.count)) == base,
              parts[base.count] == HandOff.folderName else { return nil }
        return (parts[base.count + 1], parts[base.count + 2].precomposedStringWithCanonicalMapping)
    }

    /// As CloudIndex: iCloud may report a path with or without /private.
    private static func comparable(_ url: URL) -> [String] {
        let parts = url.standardizedFileURL.pathComponents
        return parts.count > 1 && parts[1] == "private" ? [parts[0]] + parts.dropFirst(2) : parts
    }
}

@MainActor
public protocol RequestWatching: AnyObject {
    var folders: [String: RequestFolder] { get }
    var onChange: (() -> Void)? { get set }
    func start()
    func refresh()
}

/// The request folders as iCloud's index lists them.
@MainActor
public final class CloudRequestWatcher: RequestWatching {
    public private(set) var folders: [String: RequestFolder] = [:]
    public var onChange: (() -> Void)?
    private let library: URL
    private let fetchBooks: Bool
    private let query = NSMetadataQuery()
    private var observers: [NSObjectProtocol] = []

    public init(library: URL, fetchBooks: Bool) { (self.library, self.fetchBooks) = (library, fetchBooks) }

    public func start() {
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        query.predicate = NSPredicate(format: "%K CONTAINS %@", NSMetadataItemPathKey, "/\(HandOff.folderName)/")
        observers = [NSNotification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate].map { name in
            NotificationCenter.default.addObserver(forName: name, object: query, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
        query.start()
    }

    public func refresh() {
        query.disableUpdates()
        let items = (query.results as? [NSMetadataItem] ?? []).compactMap(CloudWatcher.item)
        query.enableUpdates()
        RequestIndex.toFetch(items, in: library, books: fetchBooks)
            .forEach { try? FileManager.default.startDownloadingUbiquitousItem(at: $0) }
        folders = RequestIndex.folders(from: items, in: library)
        onChange?()
    }
}

/// Request folders on a plain disk: every file is here. For tests and a library off iCloud.
@MainActor
public final class FolderRequestWatcher: RequestWatching {
    public private(set) var folders: [String: RequestFolder] = [:]
    public var onChange: (() -> Void)?
    private let library: URL

    public init(library: URL) { self.library = library }

    public func start() { refresh() }

    public func refresh() {
        let root = HandOff.folder(in: library)
        let ids = ComposedNames.namesOnDisk(in: root)
        folders = Dictionary(uniqueKeysWithValues: ids.map { id in
            let url = HandOff.folder(for: id, in: library)
            let names = Set(ComposedNames.namesOnDisk(in: url))
            return (id, RequestFolder(id: id, url: url, downloaded: names, present: names))
        })
        onChange?()
    }
}
```

In `kit/Sources/AudiobookifyKit/Library/LibraryWatcher.swift`, make `CloudWatcher.item` reusable: change `private static func item(_ item: NSMetadataItem) -> CloudItem?` to `static func item(_ item: NSMetadataItem) -> CloudItem?` (internal).

- [ ] **Step 4: Run to verify they pass**

Run: `cd kit && swift test --filter HandOffTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add kit/Sources/AudiobookifyKit/HandOff/RequestWatcher.swift kit/Sources/AudiobookifyKit/Library/LibraryWatcher.swift kit/Tests/AudiobookifyKitTests/HandOffTests.swift
git commit -m "feat(kit): the request folders watched in iCloud and on disk"
```

---

### Task 4: Sidecar — a job made under the request's id

**Files:**
- Modify: `cli/audiobookify/jobs.py` (`Job`, `JobBoard.add`)
- Modify: `cli/audiobookify/sidecar.py` (`_convert`, `_run_job`, `_write_outputs`)
- Modify: `cli/audiobookify/library.py` (`write_manifest`)
- Modify: `app/Audiobookify/Services/Sidecar.swift` (`convert`)
- Test: `cli/tests/test_jobs.py`, `cli/tests/test_library.py`, `cli/tests/test_sidecar.py`

**Interfaces:**
- Produces:
  - Request `{"command": "convert", ..., "id": "<32 hex>"}`: the job's id is that id, and the finished book's manifest `id` is that id.
  - `JobBoard.add(job_id: str | None = None, **fields) -> Job`: a known id returns the existing job, nothing added.
  - `write_manifest(..., book_id: str | None = None)`
  - Swift: `Sidecar.convert(url:outputDirectory:speed:singleFile:language:chapters: [Int]?, id: String? = nil)`; `chapters == nil` leaves the key out (whole book).

- [ ] **Step 1: Write the failing tests**

```python
# cli/tests/test_jobs.py (append)
def test_a_job_can_carry_the_id_it_was_asked_for():
    board = JobBoard(on_change=lambda job: None)
    job = board.add(job_id="abc123", source="/b.epub", output_dir="/out")
    assert job.id == "abc123"


def test_asking_twice_for_one_id_adds_one_job():
    board = JobBoard(on_change=lambda job: None)
    first = board.add(job_id="abc123", source="/b.epub", output_dir="/out")
    second = board.add(job_id="abc123", source="/b.epub", output_dir="/out")
    assert second is first
    assert len(board.all()) == 1
```

Before writing these, check the board's listing method name in `jobs.py` (`all()`, `snapshot()` or similar) and use it.

```python
# cli/tests/test_library.py (append)
def test_a_manifest_takes_the_id_it_is_given(tmp_path):
    path = write_manifest(tmp_path, title="T", author="A", language="sk", kind="chapters",
                          chapters=[], total_seconds=0, book_id="abc123")
    assert json.loads(path.read_text(encoding="utf-8"))["id"] == "abc123"


def test_a_manifest_without_an_id_gets_a_new_one(tmp_path):
    path = write_manifest(tmp_path, title="T", author="A", language="sk", kind="chapters",
                          chapters=[], total_seconds=0)
    assert len(json.loads(path.read_text(encoding="utf-8"))["id"]) == 32
```

In `cli/tests/test_sidecar.py`, find the existing end-to-end convert test (it drives `Sidecar` with a fake speaker and reads the finished folder). Copy it as `test_a_book_asked_for_by_id_is_made_under_that_id`: add `"id": "abc123"` to the convert request, then assert the announced job's `id == "abc123"` and that the written `audiobook.json` has `"id": "abc123"`.

- [ ] **Step 2: Run to verify they fail**

Run: `cd cli && .venv/bin/python -m pytest tests/test_jobs.py tests/test_library.py tests/test_sidecar.py -q`
Expected: FAIL with "unexpected keyword argument 'job_id'" / "'book_id'".

- [ ] **Step 3: Implement**

`jobs.py`, `JobBoard.add`:

```python
    def add(self, job_id: str | None = None, **fields) -> Job:
        with self._lock:
            # The Mac sends a phone's book under the phone's id; asked twice, it is one book.
            if job_id and job_id in self._jobs:
                return self._jobs[job_id]
            job = Job(id=job_id or f"job-{next(self._ids)}", **fields)
            self._jobs[job.id] = job
            self._order.append(job.id)
            self._cancels[job.id] = threading.Event()
            moved = self._renumber()
        self._announce(job, moved)
        return job
```

Add to `Job`: `book_id: str | None = None`. Leave it out of the job's announced dict, as `source` and `output_dir` are left out.

`sidecar.py`, `_convert`: pass `job_id=request.get("id") or None` and `book_id=request.get("id") or None` to `self._board.add(...)`. In `_run_job`, pass `book_id=job.book_id` to `_write_outputs`. `_write_outputs` takes `book_id: str | None = None` and passes it to `write_manifest`.

`library.py`:

```python
def write_manifest(folder: Path, *, title: str, author: str, language: str,
                   kind: str, chapters: list[dict], total_seconds: float,
                   genre: str | None = None, book_id: str | None = None) -> Path:
    ...
        "id": book_id or uuid.uuid4().hex,
```

`Sidecar.swift`:

```swift
    func convert(url: URL, outputDirectory: URL, speed: String,
                 singleFile: Bool, language: String, chapters: [Int]?, id: String? = nil) throws {
        var request: [String: Any] = [
            "command": "convert",
            "input": url.path,
            "output_dir": outputDirectory.path,
            "speed": speed,
            "single_file": singleFile,
            "language": language,
        ]
        if let chapters { request["chapters"] = chapters }
        if let id { request["id"] = id }
        try send(request)
    }
```

- [ ] **Step 4: Run to verify they pass**

Run: `cd cli && .venv/bin/python -m pytest tests -q` and `cd app && ./run-tests.sh`
Expected: all pass; `ALL PASSED`.

- [ ] **Step 5: Commit**

```bash
git add cli/audiobookify cli/tests app/Audiobookify/Services/Sidecar.swift
git commit -m "feat(sidecar): a book made under the id it was asked for"
```

---

### Task 5: iPhone — hand the book to the Mac

**Files:**
- Modify: `ios/Audiobookify/Sources/Background/PendingJobs.swift`
- Modify: `ios/Audiobookify/Sources/AppModel.swift`
- Create: `ios/Audiobookify/Tests/AppModelHandOffTests.swift`
- Test: `ios/Audiobookify/Tests/PendingJobsTests.swift`

**Interfaces:**
- Consumes: `HandOff`, `HandOffRequest`, `RequestWatching`, `FolderRequestWatcher`, `CloudRequestWatcher` (Tasks 1, 3), `ConversionQueue.addOnMac` (Task 2)
- Produces:
  - `PendingJob.handOffID: String?` (absent in old `job.json` files)
  - `PendingJobs.keep(_:in:handOffID:)`, `PendingJobs.forgetHandOff(source:)`
  - `AppModel.init(..., macSeen: (() -> Double?)? = nil, requests: RequestWatching? = nil, now: @escaping () -> Date = Date.init)`
  - `AppModel.handOffs: [UUID: Following]` (internal, read by tests), `struct Following { let id: String; var lastHeard: Date }`
  - `AppModel.followMac()` (filled in by Task 6; an empty body is enough here)

- [ ] **Step 1: Write the failing tests**

```swift
// ios/Audiobookify/Tests/AppModelHandOffTests.swift
import AudiobookifyKit
import XCTest
@testable import Audiobookify

@MainActor
final class AppModelHandOffTests: XCTestCase {
    let markdown = AppModelBookTests.fixtures.appendingPathComponent("ukazka.md")
    let start = Date(timeIntervalSince1970: 1_000_000)
    var clock = Date(timeIntervalSince1970: 1_000_000)

    struct Setup { let model: AppModel; let recorder: Recorder; let library: URL; let requests: FolderRequestWatcher
                   let watcher: FakeWatcher; let paths: AppPaths; let installer: FakeInstaller }

    func setUp(macSeen: Double? = 1_000_000 - 30, cloud: Bool = true, installed: Set<String> = ["sk", "en"],
               paths: AppPaths = .temporary()) -> Setup {
        let library = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        let installer = FakeInstaller(); installer.installed = installed
        let recorder = Recorder(), watcher = FakeWatcher(), requests = FolderRequestWatcher(library: library)
        let model = AppModel(paths: paths, installer: installer, run: recorder.run,
                             location: cloud ? .cloud(library) : .onDevice(library), watcher: watcher,
                             listening: ListeningStore(local: MemoryShelf(), cloud: MemoryShelf()),
                             defaults: UserDefaults(suiteName: UUID().uuidString)!,
                             macSeen: { macSeen }, requests: requests, now: { [unowned self] in self.clock })
        return Setup(model: model, recorder: recorder, library: library, requests: requests, watcher: watcher,
                     paths: paths, installer: installer)
    }

    func make(_ s: Setup) async {
        await s.model.open(markdown)
        await s.model.make()
        await settle()
    }

    func testWithTheMacThereTheBookIsHandedOver() async throws {
        let s = setUp()
        await make(s)
        XCTAssertEqual(s.recorder.requests.count, 0, "not made on the phone")
        let following = try XCTUnwrap(s.model.handOffs.values.first)
        let folder = HandOff.folder(for: following.id, in: s.library)
        let request = try XCTUnwrap(HandOff.read(HandOffRequest.self, named: HandOff.requestFile, in: folder))
        XCTAssertEqual(request.file, "ukazka.md")
        XCTAssertEqual(request.requestedAt, start.timeIntervalSince1970)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("ukazka.md").path))
        XCTAssertEqual(s.model.queue.jobs.first?.state, .onMac(nil))
        XCTAssertNil(s.model.draft)
    }

    func testWithTheMacAwayItIsMadeHere() async {
        let s = setUp(macSeen: 1_000_000 - 200)
        await make(s)
        XCTAssertEqual(s.recorder.requests.count, 1)
        XCTAssertTrue(s.model.handOffs.isEmpty)
    }

    func testWithoutICloudItIsMadeHere() async {
        let s = setUp(cloud: false)
        await make(s)
        XCTAssertEqual(s.recorder.requests.count, 1)
    }

    func testHandingOverNeedsNoVoiceOnThePhone() async {
        let s = setUp(installed: ["sk"])
        await s.model.open(markdown)
        s.model.draft?.language = "en"
        await s.model.make()
        await settle()
        XCTAssertEqual(s.installer.installs, [])
        XCTAssertEqual(s.model.handOffs.count, 1)
    }

    func testTheHandOffIsKeptForARelaunch() async throws {
        let s = setUp()
        await make(s)
        let id = try XCTUnwrap(s.model.handOffs.values.first?.id)
        XCTAssertEqual(PendingJobs.restore(from: s.paths.queue).first?.job.handOffID, id)
    }

    func testARelaunchFollowsTheMacAgain() async throws {
        let first = setUp()
        await make(first)
        let id = try XCTUnwrap(first.model.handOffs.values.first?.id)
        let again = setUp(paths: first.paths)
        await again.model.restored()
        await settle()
        XCTAssertEqual(again.recorder.requests.count, 0, "not made a second time")
        XCTAssertEqual(again.model.handOffs.values.first?.id, id)
        XCTAssertEqual(again.model.queue.jobs.first?.state, .onMac(nil))
    }
}
```

`AppModelHandOffTests.swift` sits in `ios/Audiobookify/Tests`, which XcodeGen picks up by folder. `settle()` and `Recorder` already exist in the test target (`AppModelBookTests.swift`).

Append to `PendingJobsTests.swift`:

```swift
    func testAnOldJobFileHasNoHandOff() throws {
        let queue = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let folder = queue.appendingPathComponent("1-x")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("# K".utf8).write(to: folder.appendingPathComponent("k.md"))
        try Data(#"{"file":"k.md","chapters":[0],"language":"sk","speed":"normal","singleFile":false}"#.utf8)
            .write(to: folder.appendingPathComponent("job.json"))
        XCTAssertNil(PendingJobs.restore(from: queue).first?.job.handOffID)
    }
```

- [ ] **Step 2: Run to verify they fail**

Run: `cd ios/Audiobookify && xcodegen generate && xcodebuild test -project Audiobookify.xcodeproj -scheme "Audiobookify iPhone" -destination 'platform=iOS Simulator,name=iPhone 17e' -only-testing:AudiobookifyTests/AppModelHandOffTests -only-testing:AudiobookifyTests/PendingJobsTests`
Expected: build fails: "extra arguments 'macSeen', 'requests', 'now'".

- [ ] **Step 3: Implement `PendingJobs`**

```swift
struct PendingJob: Codable, Equatable {
    let file: String
    let chapters: [Int]
    let language: String
    let speed: String
    let singleFile: Bool
    /// Set while her Mac is making the book; a relaunch follows the Mac instead of making it here.
    var handOffID: String? = nil
}
```

`keep(_ draft: BookDraft, in queue: URL, handOffID: String? = nil)` passes `handOffID: handOffID` into `PendingJob`. Add:

```swift
    /// Taken back from the Mac: a relaunch makes it here.
    static func forgetHandOff(source: URL) {
        let file = source.deletingLastPathComponent().appendingPathComponent("job.json")
        guard let data = try? Data(contentsOf: file), var job = try? JSONDecoder().decode(PendingJob.self, from: data) else { return }
        job.handOffID = nil
        try? JSONEncoder().encode(job).write(to: file)
    }
```

- [ ] **Step 4: Implement the hand-over in `AppModel`**

New stored properties:

```swift
    struct Following: Equatable { let id: String; var lastHeard: Date }
    /// Books her Mac is making, by queue job.
    @ObservationIgnored private(set) var handOffs: [UUID: Following] = [:]
    @ObservationIgnored private let macSeen: () -> Double?
    @ObservationIgnored let requests: RequestWatching
    @ObservationIgnored let now: () -> Date
```

New `init` parameters: `macSeen: (() -> Double?)? = nil, requests: RequestWatching? = nil, now: @escaping () -> Date = Date.init`. Set the three stored properties next to `self.location = location`, before any closure captures `self`:

```swift
        self.now = now
        self.macSeen = macSeen ?? (location.isCloud ? {
            let seen = NSUbiquitousKeyValueStore.default.double(forKey: HandOff.presenceKey)
            return seen > 0 ? seen : nil
        } : { nil })
        self.requests = requests ?? (location.isCloud ? CloudRequestWatcher(library: location.folder, fetchBooks: false)
                                                      : FolderRequestWatcher(library: location.folder))
```

Hook it up next to `self.watcher.start()`, before the `restore` line:

```swift
        self.requests.onChange = { [weak self] in self?.followMac() }
        self.requests.start()
```

Extend the library watcher's `onChange` so a newly listed book is noticed:

```swift
        self.watcher.onChange = { [weak self] in
            self?.library = self?.watcher.books ?? []
            self?.followMac()
        }
```

In `make()`, right after `guard self.draft?.source == draft.source else { return }` and before the voice check:

```swift
        // The Mac has every voice; the phone fetches none for a book it hands over.
        if location.isCloud, HandOff.isMacThere(seen: macSeen(), now: now()) {
            handOver(draft)
            return
        }
```

Add:

```swift
    private func handOver(_ draft: BookDraft) {
        let id = Manifest.newID()
        do {
            let source = try PendingJobs.keep(draft, in: paths.queue, handOffID: id)
            let request = draft.request(source: source)
            do {
                try HandOff.send(HandOffRequest(id: id, file: source.lastPathComponent, chapters: request.chapters,
                                                language: request.language, speed: request.speed.rawValue,
                                                singleFile: request.singleFile, requestedAt: now().timeIntervalSince1970),
                                 book: source, into: location.folder)
                follow(queue.addOnMac(request), id: id)
            } catch {
                // iCloud refused the folder: made here, as if the Mac were away.
                PendingJobs.forgetHandOff(source: source)
                queue.add(request)
            }
        } catch {
            problem = Problem(error)
            return
        }
        self.draft = nil
    }

    private func follow(_ job: UUID, id: String) {
        handOffs[job] = Following(id: id, lastHeard: now())
    }

    /// Reads where each book on the Mac stands and acts on it (Task 6).
    func followMac() {}
```

In `restorePending()`, change the `forEach` body to:

```swift
            let request = ConversionRequest(book: book, chapters: job.chapters, language: job.language,
                                            speed: SpeedPreset(rawValue: job.speed) ?? .normal,
                                            singleFile: job.singleFile, source: source)
            if let id = job.handOffID { follow(queue.addOnMac(request), id: id) } else { queue.add(request) }
```

and call `followMac()` once after the `forEach`.

- [ ] **Step 5: Run to verify they pass**

Run the command from Step 2.
Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add ios/Audiobookify/Sources ios/Audiobookify/Tests ios/Audiobookify/Audiobookify.xcodeproj
git commit -m "feat(ios): a book is handed to her Mac when the Mac is there"
```

---

### Task 6: iPhone — follow the Mac, take back, stop

**Files:**
- Modify: `ios/Audiobookify/Sources/AppModel.swift`
- Modify: `ios/Audiobookify/Sources/Views/ShelvesView.swift:123`
- Modify: `ios/Audiobookify/Sources/Views/JobRow.swift`
- Modify: `kit/Sources/AudiobookifyKit/Conversion/ConversionQueue.swift` (`source(of:)`)
- Test: `ios/Audiobookify/Tests/AppModelHandOffTests.swift` (append)

**Interfaces:**
- Consumes: `HandOff.status`, `HandOff.lastHeard`, `RequestFolder.snapshot()` (Tasks 1, 3); `queue.macProgress/macFinished/macFailed/takeBack` (Task 2); `handOffs`, `follow`, `now` (Task 5)
- Produces: `AppModel.followMac()`, `AppModel.stop(_ job: UUID)`

- [ ] **Step 1: Write the failing tests** (append inside `AppModelHandOffTests`)

```swift
    private func handedOver() async throws -> (Setup, UUID, URL) {
        let s = setUp()
        await make(s)
        let (job, following) = try XCTUnwrap(s.model.handOffs.first)
        return (s, job, HandOff.folder(for: following.id, in: s.library))
    }

    private func claim(_ folder: URL, at time: Double, fraction: Double?, _ s: Setup) throws {
        try HandOff.write(HandOffClaim(updatedAt: time, fraction: fraction), named: HandOff.claimFile, in: folder)
        s.requests.refresh()
    }

    func testTheMacsClaimShowsOnTheRow() async throws {
        let (s, _, folder) = try await handedOver()
        try claim(folder, at: 1_000_030, fraction: 0.4, s)
        XCTAssertEqual(s.model.queue.jobs.first?.state, .onMac(0.4))
        XCTAssertEqual(s.model.queue.status(of: s.model.queue.jobs[0]), "Being made on your Mac · 40 %")
    }

    func testTheBookListedEndsTheJob() async throws {
        let (s, job, folder) = try await handedOver()
        let id = try XCTUnwrap(s.model.handOffs[job]?.id)
        let source = try XCTUnwrap(PendingJobs.restore(from: s.paths.queue).first?.source)
        HandOff.remove(folder)
        s.watcher.books = [LibraryBook(stableID: id, title: "Ukážka", author: "A", folder: s.library.appendingPathComponent("Ukážka"),
                                       kind: "chapters", chapterCount: 1, totalSeconds: 1, created: "", chapters: [])]
        s.watcher.refresh()
        XCTAssertEqual(s.model.queue.jobs.first?.state, .done(s.library.appendingPathComponent("Ukážka")))
        XCTAssertTrue(s.model.handOffs.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: source.path), "the phone's copy is gone")
    }

    func testAFailureFromTheMacEndsTheJob() async throws {
        let (s, _, folder) = try await handedOver()
        try HandOff.write(HandOffFailure(message: Wording.stoppedOnMac, suggestion: Wording.stoppedOnMacSuggestion),
                          named: HandOff.failedFile, in: folder)
        s.requests.refresh()
        XCTAssertEqual(s.model.queue.jobs.first?.state,
                       .failed(message: Wording.stoppedOnMac, suggestion: Wording.stoppedOnMacSuggestion))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path), "the phone clears the request")
        XCTAssertEqual(s.recorder.requests.count, 0, "never made on the phone")
    }

    func testUnclaimedForThreeMinutesTheBookIsMadeHere() async throws {
        let (s, _, folder) = try await handedOver()
        clock = start.addingTimeInterval(180)
        s.model.followMac()
        await settle()
        XCTAssertEqual(s.recorder.requests.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
        XCTAssertNil(PendingJobs.restore(from: s.paths.queue).first?.job.handOffID, "a relaunch makes it here too")
    }

    func testAClaimGoneQuietForThreeMinutesIsTakenBack() async throws {
        let (s, _, folder) = try await handedOver()
        try claim(folder, at: 1_000_060, fraction: 0.5, s)
        clock = start.addingTimeInterval(60 + 179)
        s.model.followMac()
        XCTAssertEqual(s.recorder.requests.count, 0)
        clock = start.addingTimeInterval(60 + 180)
        s.model.followMac()
        await settle()
        XCTAssertEqual(s.recorder.requests.count, 1)
    }

    func testStopRemovesTheRequest() async throws {
        let (s, job, folder) = try await handedOver()
        s.model.stop(job)
        XCTAssertEqual(s.model.queue.jobs.first?.state, .stopped)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
        XCTAssertTrue(s.model.handOffs.isEmpty)
    }
```

Check the `LibraryBook` initializer in `kit/Sources/AudiobookifyKit/Library/LibraryListing.swift:34` and match its labels if they differ from the call above.

- [ ] **Step 2: Run to verify they fail**

Run: `cd ios/Audiobookify && xcodebuild test -project Audiobookify.xcodeproj -scheme "Audiobookify iPhone" -destination 'platform=iOS Simulator,name=iPhone 17e' -only-testing:AudiobookifyTests/AppModelHandOffTests`
Expected: FAIL (`followMac` does nothing; `stop` does not exist).

- [ ] **Step 3: Implement**

Replace the empty `followMac()`:

```swift
    /// Where each book on the Mac stands, read from its request folder and the library.
    func followMac() {
        let folders = requests.folders
        handOffs.forEach { job, following in
            let folder = folders[following.id]
            let snapshot = folder?.snapshot() ?? .gone
            let heard = HandOff.lastHeard(following.lastHeard, snapshot)
            handOffs[job]?.lastHeard = heard
            let listed = library.first { $0.stableID == following.id }
            apply(HandOff.status(snapshot, bookListed: listed != nil, lastHeard: heard, now: now()),
                  to: job, id: following.id, listed: listed)
        }
    }

    private func apply(_ status: HandOffStatus, to job: UUID, id: String, listed: LibraryBook?) {
        switch status {
        case .sent, .finishing: break
        case .making(let fraction): queue.macProgress(job, fraction: fraction)
        case .done:
            handOffs[job] = nil
            if let listed { queue.macFinished(job, folder: listed.folder) }
        case .failed(let message, let suggestion):
            handOffs[job] = nil
            HandOff.remove(HandOff.folder(for: id, in: location.folder))
            queue.macFailed(job, message: message, suggestion: suggestion)
        case .takeBack:
            backgroundLog.info("taking a book back from the Mac")
            handOffs[job] = nil
            HandOff.remove(HandOff.folder(for: id, in: location.folder))
            if let source = queue.source(of: job) { PendingJobs.forgetHandOff(source: source) }
            queue.takeBack(job)
        }
    }

    /// Stop from her list: a book on the Mac is stopped there by removing its request.
    func stop(_ job: UUID) {
        if let following = handOffs.removeValue(forKey: job) {
            HandOff.remove(HandOff.folder(for: following.id, in: location.folder))
        }
        queue.stop(job)
    }
```

`followMac` changes `handOffs` while going through it. `forEach` runs over a copy of the dictionary, so this is safe.

Add to `ConversionQueue` (kit) so the phone can find a job's kept source:

```swift
    public func source(of id: UUID) -> URL? { requests[id]?.source }
```

Take-back needs time to pass even when nothing changes in iCloud. Add a follow loop. It runs while any book is on the Mac and stops when none is:

```swift
    @ObservationIgnored private var following: Task<Void, Never>?

    private func keepFollowing() {
        guard following == nil else { return }
        following = Task { [weak self] in
            while let self, !self.handOffs.isEmpty, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                self.followMac()
            }
            self?.following = nil
        }
    }
```

Call `keepFollowing()` at the end of `follow(_:id:)`. Also call `followMac()` from `becameActive()`, so a phone back from the background acts at once.

`ShelvesView.swift:123`: change `model.queue.stop(job.id)` to `model.stop(job.id)`.

`JobRow.swift`: show a bar for `.onMac` as well:

```swift
                switch job.state {
                case .converting(let progress): ProgressView(value: progress?.fraction ?? 0)
                case .onMac(let fraction?): ProgressView(value: fraction)
                default: EmptyView()
                }
```

(This replaces the `if case .converting` block.)

- [ ] **Step 4: Run to verify they pass**

Run: the full iPhone suite: `cd ios/Audiobookify && xcodebuild test -project Audiobookify.xcodeproj -scheme "Audiobookify iPhone" -destination 'platform=iOS Simulator,name=iPhone 17e'` and `cd kit && swift test --filter ConversionQueueTests`
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add ios/Audiobookify kit/Sources/AudiobookifyKit/Conversion/ConversionQueue.swift
git commit -m "feat(ios): a book on the Mac is followed, taken back when the Mac goes, and stopped from the list"
```

---

### Task 7: Mac — be seen, take the phone's books, report back

**Files:**
- Create: `app/Audiobookify/Services/MacPresence.swift`
- Create: `app/Audiobookify/Models/PhoneRequests.swift`
- Modify: `app/Audiobookify/Models/ConversionModel.swift`
- Modify: `app/Audiobookify/Views/JobRow.swift`, `app/Audiobookify/Views/LibrarySidebar.swift`
- Modify: `app/project.yml` (add both new files to `AudiobookifyChecks.sources`), then `xcodegen generate`
- Test: `app/Tests/main.swift`

**Interfaces:**
- Consumes: `HandOff`, `HandOffRequest`, `HandOffClaim`, `HandOffFailure`, `MacTake`, `RequestWatching`, `FolderRequestWatcher`, `CloudRequestWatcher` (Tasks 1, 3); `Sidecar.convert(... id:)` (Task 4)
- Produces:
  - `MacPresence(store: NSUbiquitousKeyValueStore = .default).start()`
  - `PhoneRequests(library:staging:watcher:submit:cancel:now:)` with `start()`, `isFromPhone(_:) -> Bool`, `progress(_:fraction:)`, `finished(_:)`, `failed(_:message:suggestion:)`, `stoppedHere(_:)`, `renewClaims()`

- [ ] **Step 1: Write the failing checks** (append to `app/Tests/main.swift` before the final summary)

```swift
print("=== the phone's books, made on the Mac ===")

@MainActor func phoneRequestChecks() {
    let fm = FileManager.default
    let library = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let staging = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let folder = HandOff.folder(for: "abc", in: library)
    try! fm.createDirectory(at: folder, withIntermediateDirectories: true)
    try! Data("# Kniha".utf8).write(to: folder.appendingPathComponent("kniha.md"))
    let request = HandOffRequest(id: "abc", file: "kniha.md", chapters: [0], language: "sk", speed: "slower",
                                 singleFile: true, requestedAt: 1)
    try! HandOff.write(request, named: HandOff.requestFile, in: folder)

    var submitted: [(String, URL, HandOffRequest)] = []
    var cancelled: [String] = []
    let watcher = FolderRequestWatcher(library: library)
    let phone = PhoneRequests(library: library, staging: staging, watcher: watcher,
                              submit: { submitted.append(($0, $1, $2)) }, cancel: { cancelled.append($0) },
                              now: { Date(timeIntervalSince1970: 500) })
    phone.start()

    check("a request is claimed", HandOff.read(HandOffClaim.self, named: HandOff.claimFile, in: folder)?.updatedAt == 500)
    check("it is made with her choices", submitted.first?.2 == request && submitted.first?.0 == "abc")
    check("from a copy of its own", submitted.first.map { $0.1.path.hasPrefix(staging.path) } == true)
    check("its job says From iPhone", phone.isFromPhone("abc"))
    watcher.refresh()
    check("a request is made once", submitted.count == 1)

    phone.progress("abc", fraction: 0.4)
    phone.renewClaims()
    check("the claim carries how far", HandOff.read(HandOffClaim.self, named: HandOff.claimFile, in: folder)?.fraction == 0.4)

    phone.failed("abc", message: "m", suggestion: "s")
    check("a failure is written for the phone",
          HandOff.read(HandOffFailure.self, named: HandOff.failedFile, in: folder) == HandOffFailure(message: "m", suggestion: "s"))
    watcher.refresh()
    check("a failed request is not taken again", submitted.count == 1)

    // A second request, then the phone takes it back mid-book.
    let other = HandOff.folder(for: "def", in: library)
    try! fm.createDirectory(at: other, withIntermediateDirectories: true)
    try! Data("# K".utf8).write(to: other.appendingPathComponent("k.md"))
    try! HandOff.write(HandOffRequest(id: "def", file: "k.md", chapters: nil, language: nil, speed: "normal",
                                      singleFile: false, requestedAt: 1), named: HandOff.requestFile, in: other)
    watcher.refresh()
    try! fm.removeItem(at: other)
    watcher.refresh()
    check("a request the phone took back is stopped here", cancelled == ["def"])

    // Done: the folder goes.
    let done = HandOff.folder(for: "ghi", in: library)
    try! fm.createDirectory(at: done, withIntermediateDirectories: true)
    try! Data("# K".utf8).write(to: done.appendingPathComponent("k.md"))
    try! HandOff.write(HandOffRequest(id: "ghi", file: "k.md", chapters: nil, language: nil, speed: "normal",
                                      singleFile: false, requestedAt: 1), named: HandOff.requestFile, in: done)
    watcher.refresh()
    phone.finished("ghi")
    check("a finished request's folder is removed", !fm.fileExists(atPath: done.path))

    // Stopped on the Mac's job board.
    let stopped = HandOff.folder(for: "jkl", in: library)
    try! fm.createDirectory(at: stopped, withIntermediateDirectories: true)
    try! Data("# K".utf8).write(to: stopped.appendingPathComponent("k.md"))
    try! HandOff.write(HandOffRequest(id: "jkl", file: "k.md", chapters: nil, language: nil, speed: "normal",
                                      singleFile: false, requestedAt: 1), named: HandOff.requestFile, in: stopped)
    watcher.refresh()
    phone.stoppedHere("jkl")
    check("stopping a phone's book on the Mac writes failed.json",
          HandOff.read(HandOffFailure.self, named: HandOff.failedFile, in: stopped)?.message == Wording.stoppedOnMac)
}
MainActor.assumeIsolated { phoneRequestChecks() }
```

`main.swift` runs on the main thread. If `MainActor.assumeIsolated` does not compile at top level in this target, wrap the call in `DispatchQueue.main.sync` or mark the function `@MainActor` and call it from an existing `@MainActor` section. Follow what `main.swift` already does for `ConversionModel` checks.

- [ ] **Step 2: Run to verify they fail**

Add `Audiobookify/Models/PhoneRequests.swift` and `Audiobookify/Services/MacPresence.swift` to `AudiobookifyChecks.sources` in `app/project.yml`.
Run: `cd app && ./run-tests.sh`
Expected: build error "cannot find 'PhoneRequests' in scope".

- [ ] **Step 3: Implement `MacPresence.swift`**

```swift
import AudiobookifyKit
import Foundation

/// Tells the phone the Mac is here: `macSeen` every minute while the app runs.
/// Asleep or quit, the time goes stale and the phone makes its books itself.
@MainActor
final class MacPresence {
    private let store: NSUbiquitousKeyValueStore
    private var timer: Timer?

    init(store: NSUbiquitousKeyValueStore = .default) { self.store = store }

    func start() {
        beat()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.beat() }
        }
    }

    private func beat() {
        store.set(Date().timeIntervalSince1970, forKey: HandOff.presenceKey)
        store.synchronize()
    }
}
```

- [ ] **Step 4: Implement `PhoneRequests.swift`**

```swift
import AudiobookifyKit
import Foundation

/// Books the iPhone handed over: claimed, made by the converter under the phone's id,
/// and reported back through the request folder (spec: make-on-mac § 4).
@MainActor
final class PhoneRequests {
    typealias Submit = (_ id: String, _ book: URL, _ request: HandOffRequest) -> Void

    private struct Taken { var fraction: Double?; var submitted = false }

    private let library: URL
    private let staging: URL
    private let watcher: RequestWatching
    private let submit: Submit
    private let cancel: (String) -> Void
    private let now: () -> Date
    /// Claimed by this run of the app; an older claim.json does not count.
    private var taken: [String: Taken] = [:]
    private var timer: Timer?

    init(library: URL, staging: URL, watcher: RequestWatching, submit: @escaping Submit,
         cancel: @escaping (String) -> Void, now: @escaping () -> Date = Date.init) {
        (self.library, self.staging, self.watcher) = (library, staging, watcher)
        (self.submit, self.cancel, self.now) = (submit, cancel, now)
    }

    func start() {
        watcher.onChange = { [weak self] in self?.changed() }
        watcher.start()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.renewClaims() }
        }
    }

    func isFromPhone(_ id: String) -> Bool { taken[id] != nil }

    func progress(_ id: String, fraction: Double) {
        guard taken[id] != nil else { return }
        taken[id]?.fraction = fraction
    }

    func finished(_ id: String) {
        guard taken.removeValue(forKey: id) != nil else { return }
        HandOff.remove(folder(id))
        removeCopy(id)
    }

    func failed(_ id: String, message: String, suggestion: String) {
        guard taken.removeValue(forKey: id) != nil else { return }
        try? HandOff.write(HandOffFailure(message: message, suggestion: suggestion), named: HandOff.failedFile, in: folder(id))
        removeCopy(id)
    }

    /// She stopped it on the Mac: the phone shows it stopped, and does not make it itself.
    func stoppedHere(_ id: String) {
        failed(id, message: Wording.stoppedOnMac, suggestion: Wording.stoppedOnMacSuggestion)
    }

    func renewClaims() {
        taken.forEach { id, job in writeClaim(id, fraction: job.fraction) }
    }

    private func changed() {
        let folders = watcher.folders
        MacTake.gone(Set(taken.keys), present: Set(folders.keys)).forEach { id in
            taken[id] = nil
            removeCopy(id)
            cancel(id)
        }
        MacTake.toClaim(folders.mapValues(\.facts), taken: Set(taken.keys)).forEach(claim)
        folders.values.filter { taken[$0.id]?.submitted == false }.forEach(submitIfHere)
    }

    /// Claimed before the book is here, so a slow upload does not look like a missing Mac.
    private func claim(_ id: String) {
        guard writeClaim(id, fraction: nil), FileManager.default.fileExists(atPath: folder(id).path) else { return }
        taken[id] = Taken()
    }

    private func submitIfHere(_ request: RequestFolder) {
        guard let asked = HandOff.read(HandOffRequest.self, named: HandOff.requestFile, in: request.url),
              request.downloaded.contains(asked.file.precomposedStringWithCanonicalMapping) else { return }
        do {
            // The converter reads its own copy: the phone may remove the folder at any moment.
            let copyFolder = staging.appendingPathComponent(".phone/\(request.id)", isDirectory: true)
            try FileManager.default.createDirectory(at: copyFolder, withIntermediateDirectories: true)
            let copy = copyFolder.appendingPathComponent(asked.file)
            try? FileManager.default.removeItem(at: copy)
            try FileManager.default.copyItem(at: request.url.appendingPathComponent(asked.file), to: copy)
            taken[request.id]?.submitted = true
            submit(request.id, copy, asked)
        } catch {
            failed(request.id, message: ConversionError.unexpected.message, suggestion: ConversionError.unexpected.suggestion)
        }
    }

    @discardableResult
    private func writeClaim(_ id: String, fraction: Double?) -> Bool {
        (try? HandOff.write(HandOffClaim(updatedAt: now().timeIntervalSince1970, fraction: fraction),
                            named: HandOff.claimFile, in: folder(id))) != nil
    }

    private func folder(_ id: String) -> URL { HandOff.folder(for: id, in: library) }

    private func removeCopy(_ id: String) {
        try? FileManager.default.removeItem(at: staging.appendingPathComponent(".phone/\(id)", isDirectory: true))
    }
}
```

`ConversionError.unexpected` is the kit's. If the Mac target uses a different name for that error, use the Mac's own unexpected-failure wording.

- [ ] **Step 5: Wire it into `ConversionModel`**

Properties:

```swift
    @ObservationIgnored private var presence: MacPresence?
    @ObservationIgnored private var phoneRequests: PhoneRequests?

    /// Shown under the job's title on the job board.
    func isFromPhone(_ job: ConversionJob) -> Bool { phoneRequests?.isFromPhone(job.id) ?? false }
```

At the end of `openLibrary()`:

```swift
        guard location.isCloud else { return }
        let presence = MacPresence()
        presence.start()
        self.presence = presence
        let phone = PhoneRequests(library: location.folder, staging: destination,
                                  watcher: CloudRequestWatcher(library: location.folder, fetchBooks: true),
                                  submit: { [weak self] id, book, request in self?.convertFromPhone(id: id, book: book, request: request) },
                                  cancel: { [weak self] id in self?.perform { try await $0.cancel(job: id) } })
        phone.start()
        phoneRequests = phone
```

```swift
    private func convertFromPhone(id: String, book: URL, request: HandOffRequest) {
        let destination = destination
        perform {
            try await $0.convert(url: book, outputDirectory: destination, speed: request.speed,
                                 singleFile: request.singleFile, language: request.language ?? "",
                                 chapters: request.chapters, id: id)
        }
    }
```

In `handle(_:)`, `case .job(let job):` becomes:

```swift
        case .job(let job):
            upsert(job)
            phoneRequests?.progress(job.id, fraction: job.fraction)
            switch job.state {
            case .done:
                Notifier.announceFinished(title: job.title)
                Task { await publish(job) }
            case .failed:
                phoneRequests?.failed(job.id, message: job.error?.message ?? PlainError.converterUnavailable.message,
                                      suggestion: job.error?.suggestion ?? PlainError.converterUnavailable.suggestion)
            case .cancelled:
                phoneRequests?.stoppedHere(job.id)
            default:
                break
            }
```

When the phone took a book back, `cancel` has already removed it from `taken`, so `stoppedHere` does nothing for it.

In `publish(_:)`, after `watcher?.refresh()` on success, add `phoneRequests?.finished(job.id)`.

In `convert()`, pass `chapters: chapters` (now `[Int]?`); the Mac's own books still send their sorted list.

- [ ] **Step 6: "From iPhone" on the job board**

`app/Audiobookify/Views/JobRow.swift`: add `var fromPhone = false`, and under the title row:

```swift
            if fromPhone {
                Text(Wording.fromIPhone).font(.caption2).foregroundStyle(.secondary)
            }
```

`LibrarySidebar.swift`: pass `fromPhone: model.isFromPhone(job)` to each of the three `JobRow(...)` calls.

- [ ] **Step 7: Run to verify**

Run: `cd app && xcodegen generate && ./run-tests.sh && xcodebuild -project Audiobookify.xcodeproj -scheme "Audiobookify Mac" -configuration Debug -derivedDataPath build build`
Expected: `ALL PASSED`, `** BUILD SUCCEEDED **`.

- [ ] **Step 8: Commit**

```bash
git add app
git commit -m "feat(mac): the iPhone's books made here when the Mac is on"
```

---

### Task 8: All suites, both devices, and the results

**Files:**
- Create: `docs/superpowers/specs/2026-10-01-make-on-mac-results.md`
- Modify: `CLAUDE.md`: one line under the architecture notes on the hand-over folder and presence key.

- [ ] **Step 1: Run every suite**

```bash
cd cli && .venv/bin/python -m pytest tests -q
cd ../kit && swift test
cd ../app && ./run-tests.sh
cd ../ios/Audiobookify && xcodebuild test -project Audiobookify.xcodeproj -scheme "Audiobookify iPhone" -destination 'platform=iOS Simulator,name=iPhone 17e'
```

Expected: all pass. Record the counts in the results file.

- [ ] **Step 2: Build and install both apps**

- Mac: `cd app && xcodebuild -project Audiobookify.xcodeproj -scheme "Audiobookify Mac" -configuration Release -derivedDataPath build-release build`, then open the built app. This Mac is registered on the team, so iCloud works.
- iPhone: build Release for the device and install with `xcrun devicectl device install app --device C2B0A95D-637E-57AF-A974-1122536D079A <path to .app>`. Do this the same way as earlier device installs in this repo's history (`git log --grep device`).

- [ ] **Step 3: Two-device checks (manual, both on the same iCloud account)**

1. Phone and Mac both on: make a short book on the phone. The row says "Being made on your Mac", then shows a percentage. The Mac's job board lists it with "From iPhone". The book appears on both, and its manifest `id` is the request id.
2. Mac app quit: make a book on the phone. After 3 minutes the phone makes it itself.
3. Close the Mac's lid mid-book: the phone takes it back within about 3 minutes.
4. Stop on the phone while the Mac makes it: the Mac's job stops, and nothing is added.
5. Stop on the Mac's job board: the phone shows "Stopped on your Mac." and does not make it.
6. Quit the phone app while the Mac makes the book, then reopen it: the row follows the Mac, and the book is not made twice.

Watch the phone with `uvx pymobiledevice3 syslog live --udid 00008140-0014681102BB801C | grep -i audiobookify`. Stop it after each check; it writes about 100 MB a minute.

- [ ] **Step 4: Write the results file** with the suite counts, each check's outcome (pass/fail, what was seen), and anything left open.

- [ ] **Step 5: Commit**

```bash
git add docs/superpowers/specs/2026-10-01-make-on-mac-results.md CLAUDE.md
git commit -m "docs: make-on-mac results on both devices"
```
