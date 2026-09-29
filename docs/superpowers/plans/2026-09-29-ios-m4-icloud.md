# iOS Milestone 4: iCloud, implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One library, and one set of favourites, listened-to marks and "where I stopped", on her iPhone and her Mac through iCloud:
- a book made on either device appears on the other without any action;
- the Mac's existing books move into iCloud once.

**Architecture:**
- **The kit owns the rules; both apps use it.** Listening moves from the Mac into the kit: `ListeningRecord` gains the resume position, and `ListeningStore` covers both devices. So do the iCloud pieces:
  - where the library is (the container's `Documents`, or on the device when iCloud is off);
  - publishing a finished book into it through `NSFileCoordinator`, with composed (NFC) names;
  - the live list from `NSMetadataQuery`;
  - download state, and the one-time Mac migration.
- **The Mac app links the kit.** Its project moves to XcodeGen like the iPhone app. It deletes its own copies of `PlaybackQueue`, `LibraryFormat`, `ListeningRecord`, `ListeningStore` and `ListeningKey`.
- **The Python converter is unchanged.** On the Mac it writes into a local staging folder. The app publishes the finished folder into the library as the iPhone does, and lists the library through the kit instead of the sidecar's `library` command.
- **What only iCloud can prove is checked on the devices.** Every rule has a unit test with the file system and a fake cloud. Live sync between her iPhone and her Mac is Task 10's checklist, run by Marco.

**Tech Stack:**
- Swift 6 (language mode 5), Foundation iCloud APIs:
  - `FileManager.url(forUbiquityContainerIdentifier:)`;
  - `NSMetadataQuery`, `NSFileCoordinator`;
  - `startDownloadingUbiquitousItem`, `evictUbiquitousItem`;
  - `NSUbiquitousKeyValueStore`.
- XcodeGen for both apps; team `TBW9DM524F` ("Marco Mruz", individual) with automatic signing; container `iCloud.com.marcomruz.audiobookify`.

**Spec:** `docs/superpowers/specs/2026-09-28-ios-port-design.md`, Milestone 4 and "Library and sync". Milestone 3 results: `docs/superpowers/specs/2026-09-29-ios-m3-results.md`.

## Global Constraints

- **Container** `iCloud.com.marcomruz.audiobookify`, shared by both apps. The library is its `Documents` folder, shown in Files and Finder as *Audiobookify* (`NSUbiquitousContainers`, public, name "Audiobookify"). The folder and manifest format are unchanged.
- **Writes through `NSFileCoordinator`.** Each book folder is written once, by the device that made it, into a local working folder first, then moved in whole.
- **Names are composed (NFC) on disk**, whichever device writes them (Milestone 3 finding: Foundation writes decomposed names).
- **Marks and position** are kept in `NSUbiquitousKeyValueStore`, keyed with `ListeningKey` (manifest id, or the folder name as a fallback). They merge field by field, later wins. Position is one more field (`file`, `seconds`, `at`), merged by the same rule. The device's own copy is the one read, so everything works offline.
- **Without iCloud** (signed out, or iCloud Drive off), both apps keep the library on the device and say so once:
  - iPhone: "iCloud Drive is off, so your audiobooks are kept on this iPhone only."
  - Mac: "iCloud Drive is off, so your audiobooks are kept on this Mac only."
- **Mac migration** happens once, with iCloud available: every book folder in `~/Music/Audiobookify` moves into the container, never overwriting. Then one sentence: "Your audiobooks are now in iCloud Drive, in the Audiobookify folder."
- **iPhone download states:**
  - a book not downloaded shows *In iCloud*;
  - Play downloads it with a progress bar;
  - a long-press offers *Keep on this iPhone* and *Remove download*. Removing a download frees space and never deletes the book.
- **Signing:** team `TBW9DM524F`, automatic, for both apps. Mac builds are signed "Apple Development: Marco Mruz", and her Mac is registered on the team (Task 10). No push, no publish, no App Store.
- **No jargon, plain errors, Mac wording.** Every new string goes in `Wording` and passes the no-jargon test.
- **Commits** on `feat/ios-m4-icloud`, created with `git checkout -b feat/ios-m4-icloud --no-track main`. Nothing is pushed.

## Review Focus

1. **A book that is only partly downloaded,** or whose manifest arrived before its audio. It must be listed with its manifest's title, and show *In iCloud* until every audio file is local. It must never show a chapter count of 0, or vanish. → Task 4 `testABookWithAudioStillInICloudIsListedAsInICloud`.
2. **The same title made on both devices at nearly the same time.** Each publish must land as its own folder ("Povesti" and "Povesti (2)"), and marks must stay apart because the ids differ. → Task 3 `testTwoBooksOfTheSameTitleNeverShareAFolder`.
3. **Migration interrupted half-way** (the Mac quits after moving some books). The next launch must finish the rest, never duplicate a moved book, and say the sentence once. → Task 3 `testAnInterruptedMoveFinishesNextTime`.
4. **Marks changed on both devices while one was offline.** A favourite set on the iPhone and a chapter heard on the Mac must both survive. The later place wins, and a stale place never rewinds her. → Task 1 `testBothDevicesChangesSurvive` and `testAnOlderPlaceNeverRewindsHer`.
5. **iCloud signed out or full.** The app must keep working locally, say so once, and never lose a book it made. A publish into a full iCloud must still leave the book on the device, as a plain error or a local copy. → Task 3 `testWithoutICloudTheLibraryIsOnTheDevice` and Task 5 `testTheICloudOffNoticeIsShownOnce`.

---

### Task 1: Listening in the kit (marks and position, one store for both devices)

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Listening/ListeningRecord.swift`, `kit/Sources/AudiobookifyKit/Listening/ListeningStore.swift`
- Modify: `kit/Sources/AudiobookifyKit/Listening/ResumePosition.swift` (remove `PositionStore`/`DefaultsPositionStore`; `ListeningStore` takes their place)
- Test: `kit/Tests/AudiobookifyKitTests/ListeningTests.swift`

**Interfaces:**
- Consumes: `ListeningKey`, `ResumePosition` (M3), `LibraryBook` (M3).
- Produces:
  - `public protocol ListenableBook { var stableID: String { get }; var folderName: String { get }; var chapterFiles: [String] { get } }`, with `extension LibraryBook: ListenableBook`.
  - `public struct ListeningRecord: Codable, Equatable, Sendable`: the Mac's record, plus `position: ResumePosition?`, `func placing(_ position: ResumePosition?) -> ListeningRecord` and `func merged(with:)`. Position merges later-wins; a cleared place is a `ResumePosition` tombstone (see Step 3).
  - `public protocol ListeningShelf: AnyObject { func data(forKey:) -> Data?; func set(_:forKey:); var keys: [String] { get } }`
  - `public final class MemoryShelf: ListeningShelf`, `public final class DefaultsShelf: ListeningShelf` (prefix `listening.`, as the Mac's `LocalShelf`), and `public final class CloudShelf: ListeningShelf`, the Mac's, with `watch(_:)`.
  - `@MainActor @Observable public final class ListeningStore`, with:
    - `init(local:cloud:now:)`;
    - `isFavourite(_:)`, `isFinished(_:)`, `isFinished(chapter:of:)`;
    - `setFavourite(_:for:)`, `setFinished(_:for:)`, `setFinished(_:chapter:of:)`;
    - `finished(chapter:of:)`, `cloudChanged(keys:)`;
    - `position(for:) -> ResumePosition?` and `setPosition(_:for:)`.
  - Kit `ListeningKey.book(_ book: ListenableBook)`.

- [ ] **Step 1: Branch**

```bash
cd /Users/marcomruz/development/tts-app && git checkout -b feat/ios-m4-icloud --no-track main
```

- [ ] **Step 2: Write the failing tests.** Port the Mac's cases from `app/Tests/main.swift:669-800` ("favourites and finished", "remembered on this Mac, shared through iCloud"), then add the position cases.

```swift
import XCTest
@testable import AudiobookifyKit

private struct Book: ListenableBook {
    var stableID = "66bd1f71168c42228e69bcd83c259edc"
    var folderName = "Povesti"
    var chapterFiles = ["01.m4a", "02.m4a"]
}

final class ListeningTests: XCTestCase {
    let povesti = Book()

    func testMarksAsTheMacKeepsThem() {
        var record = ListeningRecord()
        XCTAssertFalse(record.isFavourite)
        XCTAssertFalse(record.isFinished(povesti))
        record = record.finishing(chapter: "01.m4a", at: 10)
        XCTAssertTrue(record.isFinished(chapter: "01.m4a"))
        XCTAssertFalse(record.isFinished(povesti))
        record = record.finishing(chapter: "02.m4a", at: 11)
        XCTAssertTrue(record.isFinished(povesti))
        XCTAssertFalse(record.unfinishing(chapter: "02.m4a", at: 12).isFinished(povesti))
        let whole = ListeningRecord().finishingBook(povesti, at: 20)
        XCTAssertTrue(whole.isFinished(povesti))
        XCTAssertFalse(whole.unfinishingBook(povesti, at: 21).isFinished(chapter: "01.m4a"))
        XCTAssertFalse(ListeningRecord().isFinished(Book(chapterFiles: [])))
    }

    func testBothDevicesChangesSurvive() {
        let mac = ListeningRecord().finishing(chapter: "02.m4a", at: 100)
        let phone = ListeningRecord().favouriting(true, at: 200)
        for merged in [mac.merged(with: phone), phone.merged(with: mac)] {
            XCTAssertTrue(merged.isFavourite); XCTAssertTrue(merged.isFinished(chapter: "02.m4a"))
        }
        let older = ListeningRecord().favouriting(true, at: 100), newer = ListeningRecord().favouriting(false, at: 200)
        XCTAssertFalse(older.merged(with: newer).isFavourite); XCTAssertFalse(newer.merged(with: older).isFavourite)
        let tieA = ListeningRecord().favouriting(true, at: 50), tieB = ListeningRecord().favouriting(false, at: 50)
        XCTAssertEqual(tieA.merged(with: tieB), tieB.merged(with: tieA))
    }

    func testAnOlderPlaceNeverRewindsHer() {
        let here = ListeningRecord().placing(ResumePosition(file: "02.m4a", seconds: 300, at: 200))
        let stale = ListeningRecord().placing(ResumePosition(file: "01.m4a", seconds: 10, at: 100))
        XCTAssertEqual(here.merged(with: stale).position?.seconds, 300)
        XCTAssertEqual(stale.merged(with: here).position?.seconds, 300)
    }

    func testFinishingTheBookOnOneDeviceClearsThePlaceOnBoth() {
        let placed = ListeningRecord().placing(ResumePosition(file: "02.m4a", seconds: 300, at: 200))
        let cleared = placed.placing(nil, at: 250)
        XCTAssertNil(cleared.position)
        XCTAssertNil(placed.merged(with: cleared).position)
        XCTAssertNil(cleared.merged(with: placed).position)
    }

    func testOldRecordsWithoutAPlaceStillRead() {
        let mac = #"{"favourite":{"isOn":true,"at":5},"chapters":{"01.mp3":{"isOn":true,"at":6}}}"#
        let record = ListeningRecord.decode(Data(mac.utf8))
        XCTAssertEqual(record?.isFavourite, true)
        XCTAssertNil(record?.position)
        XCTAssertNil(ListeningRecord.decode(Data("{nonsense".utf8)))
    }

    @MainActor
    func testTheStoreKeepsHereAndMirrorsToICloud() {
        var clock = 1000.0
        let local = MemoryShelf(), cloud = MemoryShelf()
        let store = ListeningStore(local: local, cloud: cloud, now: { clock })
        store.setFavourite(true, for: povesti)
        let key = ListeningKey.book(povesti)
        XCTAssertNotNil(local.data(forKey: key)); XCTAssertEqual(cloud.data(forKey: key), local.data(forKey: key))
        store.setPosition(ResumePosition(file: "02.m4a", seconds: 42, at: clock), for: povesti)
        XCTAssertEqual(ListeningStore(local: local, cloud: MemoryShelf(), now: { clock }).position(for: povesti)?.seconds, 42)
        clock += 10
        cloud.set(ListeningRecord().favouriting(false, at: clock + 50).encoded(), forKey: key)
        store.cloudChanged(keys: [key])
        XCTAssertFalse(store.isFavourite(povesti))
        XCTAssertEqual(store.position(for: povesti)?.seconds, 42, "the other device's change did not wipe the place")
    }

    @MainActor
    func testReachingTheEndMarksTheChapterOnce() {
        let cloud = MemoryShelf()
        let store = ListeningStore(local: MemoryShelf(), cloud: cloud, now: { 1 })
        store.finished(chapter: "01.m4a", of: povesti)
        let first = cloud.data(forKey: ListeningKey.book(povesti))
        store.finished(chapter: "01.m4a", of: povesti)
        XCTAssertEqual(cloud.data(forKey: ListeningKey.book(povesti)), first)
        XCTAssertTrue(store.isFinished(chapter: "01.m4a", of: povesti))
    }

    func testTheKitKeyIsTheMacKey() {
        XCTAssertEqual(ListeningKey.book(povesti), "book:32fcd9de1b9f09ebf699e21f9c7bff83")
        XCTAssertEqual(ListeningKey.book(Book(stableID: "", folderName: "Povesti (2)")), "book:7cbb774d31e3fb951997a474378d0ed7")
    }
}
```

- [ ] **Step 3: Run them to verify they fail**, then implement.

Run: `cd kit && swift test --filter ListeningTests 2>&1 | grep -E "error:" | head -2`
Expected: `cannot find type 'ListenableBook' in scope`.

Implement:

- **`ListeningRecord.swift`.** Copy `app/Audiobookify/Models/ListeningRecord.swift`:
  - make the type and every method `public`;
  - replace `SidecarEvent.Library.Book` with `ListenableBook` (`book.chapterFiles` where the Mac read `book.chapters.map(\.file)`);
  - move `ListeningKey` out, because the kit already has it.
- **The place.** Add a stored place that can be cleared on another device:

```swift
    /// Where she stopped, and when it was said. `nil` in `place` with a time is a
    /// cleared place (the book was finished), which must win against an older place.
    private(set) var place: Mark? = nil        // isOn: has a position; at: when
    private(set) var placeValue: ResumePosition? = nil

    public var position: ResumePosition? { place?.isOn == true ? placeValue : nil }

    public func placing(_ position: ResumePosition?) -> ListeningRecord { placing(position, at: position?.at ?? 0) }

    public func placing(_ position: ResumePosition?, at time: Double) -> ListeningRecord {
        var copy = self
        copy.place = Mark(isOn: position != nil, at: time)
        copy.placeValue = position
        return copy
    }
```

  In `merged(with:)`, pick the later `place` with the existing `Mark.merged` rule, and take `placeValue` from the side whose `place` won:
  `let winner = place.merged(with: other.place); copy.place = winner; copy.placeValue = (winner == other.place) ? other.placeValue : placeValue`, with nil `place` treated as `Mark(isOn: false, at: 0)`.
  `Codable` must decode records without the new keys, which the Mac already wrote. Use `decodeIfPresent` in a custom `init(from:)`.
- **`ListeningStore.swift`.** Copy `app/Audiobookify/Services/ListeningStore.swift`:
  - make it `public`;
  - use `ListenableBook`;
  - rename `LocalShelf` → `DefaultsShelf` and add `MemoryShelf`, a dictionary, for tests and previews;
  - add `position(for:)` and `setPosition(_:for:)`. `setPosition(nil, …)` stores a cleared place at `now()`.
- **The kit's key.** Add `public static func book(_ book: ListenableBook) -> String` to the kit's `ListeningKey`, and `extension LibraryBook: ListenableBook { public var folderName: String { folder.lastPathComponent.precomposedStringWithCanonicalMapping }; public var chapterFiles: [String] { chapters.map(\.file) } }`.
- **Positions.** In `ResumePosition.swift`, delete `PositionStore` and `DefaultsPositionStore`, and make `ListeningStore` conform to a slimmer `PositionKeeping` protocol that the player uses:

```swift
@MainActor public protocol PositionKeeping: AnyObject {
    func position(for book: LibraryBook) -> ResumePosition?
    func setPosition(_ position: ResumePosition?, for book: LibraryBook)
}
extension ListeningStore: PositionKeeping {}
```

  Update the iPhone app: `PhonePlayer(positions: PositionKeeping)`, with `MemoryPositions` in its tests becoming a `PositionKeeping` fake. `AppModel` creates `ListeningStore(local: DefaultsShelf(), cloud: CloudShelf())` and passes it to the player. `ResumePositionTests.testPlacesAreKeptPerBook` moves to `ListeningTests` as `testTheStoreKeepsHereAndMirrorsToICloud`; delete the old one.

- [ ] **Step 4: Run the tests to verify they pass**

Run: `cd kit && swift test --filter 'ListeningTests|ResumePositionTests' 2>&1 | grep -E "Executed|error:" | tail -1`, and the iPhone tests (`xcodebuild test …`, as in Milestone 3).
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add kit ios/Audiobookify
git commit -m "feat(kit): listening marks and where she stopped, one store for both devices"
```

---

### Task 2: Composed names on disk

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Library/ComposedNames.swift`
- Modify: `kit/Sources/AudiobookifyKit/Conversion/Converter.swift` (write each file under a plain temporary name, then give it its composed name), `kit/Sources/AudiobookifyKit/Library/Manifest.swift` (`Publisher.publish` names the folder composed)
- Test: `kit/Tests/AudiobookifyKitTests/ComposedNamesTests.swift`

**Interfaces:**
- Produces:
  - `public enum ComposedNames { static func move(_ source: URL, to directory: URL, named name: String) throws -> URL; static func namesOnDisk(in directory: URL) -> [String] }`. It uses `rename(2)` with the NFC bytes of `name`; `namesOnDisk` is `readdir`, for tests and the listing.

- [ ] **Step 1: Write the failing tests**

```swift
import XCTest
@testable import AudiobookifyKit

final class ComposedNamesTests: XCTestCase {
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func testANameIsWrittenComposed() throws {
        let dir = try folder()
        let source = dir.appendingPathComponent("tmp-1")
        try Data().write(to: source)
        let moved = try ComposedNames.move(source, to: dir, named: "02 So\u{13E} nad zlato.m4a")
        let names = ComposedNames.namesOnDisk(in: dir)
        XCTAssertEqual(names.map { Array($0.unicodeScalars) }, [Array("02 So\u{13E} nad zlato.m4a".unicodeScalars)])
        XCTAssertTrue(FileManager.default.fileExists(atPath: moved.path))
    }

    func testADecomposedNameIsComposedToo() throws {
        let dir = try folder()
        let source = dir.appendingPathComponent("tmp-2")
        try Data().write(to: source)
        _ = try ComposedNames.move(source, to: dir, named: "Sol\u{30C}.m4a")
        XCTAssertEqual(ComposedNames.namesOnDisk(in: dir).first.map { Array($0.unicodeScalars) }, Array("So\u{13E}.m4a".unicodeScalars))
    }

    func testAConvertedBookHasComposedNames() async throws {
        let library = try folder()
        final class Quiet: Narrator { let sampleRate = 22050; func say(_ t: String, lengthScale: Float) async throws -> [Float] { [Float](repeating: 0.1, count: 2205) } }
        let book = Book(title: "Soľ nad zlato", author: "A", chapters: [Chapter(title: "Úvod", text: "Veta.")], language: "sk")
        let result = try await Converter(library: library, narrator: { _ in Quiet() })
            .convert(ConversionRequest(book: book, chapters: nil, language: nil, speed: .normal, singleFile: false), progress: { _ in })
        XCTAssertEqual(ComposedNames.namesOnDisk(in: library).map { Array($0.unicodeScalars) }, [Array("Soľ nad zlato".unicodeScalars)])
        XCTAssertTrue(ComposedNames.namesOnDisk(in: result.folder).contains { Array($0.unicodeScalars) == Array("01 Úvod.m4a".unicodeScalars) })
    }
}
```

- [ ] **Step 2: Run them to verify they fail**, then implement.

Run: `cd kit && swift test --filter ComposedNamesTests 2>&1 | grep -E "error:" | head -2`
Expected: `cannot find 'ComposedNames' in scope`.

```swift
import Darwin
import Foundation

/// File names written as the Mac writes them. Foundation decomposes accented
/// names on the way to disk ("ľ" becomes "l" + caron); the POSIX calls do not.
public enum ComposedNames {
    public static func move(_ source: URL, to directory: URL, named name: String) throws -> URL {
        let composed = name.precomposedStringWithCanonicalMapping
        let target = directory.path + "/" + composed
        guard rename(source.path, target) == 0 else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: target,
                                                           NSUnderlyingErrorKey: POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)])
        }
        return directory.appendingPathComponent(composed)
    }

    public static func namesOnDisk(in directory: URL) -> [String] {
        guard let dir = opendir(directory.path) else { return [] }
        defer { closedir(dir) }
        var names: [String] = []
        // readdir is a cursor; a loop is the only way through it.
        while let entry = readdir(dir) {
            let name = withUnsafeBytes(of: entry.pointee.d_name) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
            if name != "." && name != ".." { names.append(name) }
        }
        return names.sorted()
    }
}
```

In `Converter`:
- `writeChapter` writes to `folder.appendingPathComponent(".tmp-\(index).m4a")` and then calls `ComposedNames.move(..., to: folder, named: LibraryNames.chapterFileName(...))`;
- `writeJoined` does the same with `.tmp-joined.m4a`.

`Publisher.publish` does the following:
1. creates the library;
2. computes `LibraryNames.uniqueFolder(in:name:)`;
3. calls `ComposedNames.move(built, to: library, named: target.lastPathComponent)`.

`rename` fails across volumes (`EXDEV`). Task 3 makes cross-volume publishing go through a coordinated copy, so here `publish` keeps `FileManager.moveItem` as the fallback when `rename` fails with `EXDEV`. It then renames the moved folder to its composed name in place.

- [ ] **Step 3: Run the tests to verify they pass**

Run: `cd kit && swift test --filter 'ComposedNamesTests|ConverterTests|ManifestTests|ConverterPlacesTests' 2>&1 | grep -E "Executed|error:" | tail -1`
Expected: all pass.

- [ ] **Step 4: Commit**

```bash
git add kit
git commit -m "feat(kit): accented names written composed, as the Mac writes them"
```

---

### Task 3: Where the library is, publishing into iCloud, and the Mac's move

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Library/LibraryLocation.swift`, `kit/Sources/AudiobookifyKit/Library/LibraryMigration.swift`
- Modify: `kit/Sources/AudiobookifyKit/Library/Manifest.swift` (`Publisher.publish` coordinated)
- Test: `kit/Tests/AudiobookifyKitTests/LibraryLocationTests.swift`

**Interfaces:**
- Produces:
  - `public enum LibraryLocation: Equatable, Sendable { case cloud(URL), onDevice(URL); var folder: URL; var isCloud: Bool; static let containerID = "iCloud.com.marcomruz.audiobookify"; static func resolve(onDevice: URL, container: () -> URL?) -> LibraryLocation }`. `container` returns the ubiquity container's root; the library is its `Documents`.
  - `Publisher.publish(_:into:name:)`, now wrapping the move in `NSFileCoordinator().coordinate(writingItemAt: target, options: .forReplacing)`.
  - `public enum LibraryMigration { static func move(from old: URL, into library: URL) throws -> [URL] }`. It moves every visible folder holding audio, never overwriting, and leaves hidden folders, loose files and folders without audio where they are. It returns the new folders.

- [ ] **Step 1: Write the failing tests**

```swift
import XCTest
@testable import AudiobookifyKit

final class LibraryLocationTests: XCTestCase {
    private func temp() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }
    private func book(_ title: String, in parent: URL, id: String = Manifest.newID()) throws -> URL {
        let folder = parent.appendingPathComponent(title)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appendingPathComponent("01 A.mp3"))
        try Manifest.make(title: title, author: "A", language: "sk", kind: "chapters", chapters: [("A", 1)], id: id).write(into: folder)
        return folder
    }

    func testWithICloudTheLibraryIsTheContainersDocuments() {
        let container = temp()
        let location = LibraryLocation.resolve(onDevice: temp(), container: { container })
        XCTAssertEqual(location, .cloud(container.appendingPathComponent("Documents")))
        XCTAssertTrue(location.isCloud)
    }

    func testWithoutICloudTheLibraryIsOnTheDevice() {
        let here = temp()
        XCTAssertEqual(LibraryLocation.resolve(onDevice: here, container: { nil }), .onDevice(here))
    }

    func testTwoBooksOfTheSameTitleNeverShareAFolder() throws {
        let library = temp(), staging = temp()
        let a = try Publisher.publish(try book("Povesti", in: staging.appendingPathComponent("a")), into: library, name: "Povesti")
        let b = try Publisher.publish(try book("Povesti", in: staging.appendingPathComponent("b")), into: library, name: "Povesti")
        XCTAssertEqual([a.lastPathComponent, b.lastPathComponent], ["Povesti", "Povesti (2)"])
    }

    func testTheMacsBooksMoveInOnceWithoutOverwriting() throws {
        let old = temp(), library = temp()
        _ = try book("Povesti", in: old); _ = try book("Alica", in: old)
        _ = try book("Povesti", in: library)
        try FileManager.default.createDirectory(at: old.appendingPathComponent(".Kniha-1-working"), withIntermediateDirectories: true)
        try Data().write(to: old.appendingPathComponent("notes.txt"))
        let moved = try LibraryMigration.move(from: old, into: library)
        XCTAssertEqual(Set(moved.map(\.lastPathComponent)), ["Alica", "Povesti (2)"])
        XCTAssertEqual(Set(LibraryListing.list(library).map(\.title)), ["Povesti", "Alica"])
        XCTAssertEqual(LibraryListing.list(library).count, 3)
        XCTAssertTrue(FileManager.default.fileExists(atPath: old.appendingPathComponent("notes.txt").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: old.appendingPathComponent(".Kniha-1-working").path))
    }

    func testAnInterruptedMoveFinishesNextTime() throws {
        let old = temp(), library = temp()
        _ = try book("Povesti", in: old); _ = try book("Alica", in: old)
        // As if the Mac quit after the first book:
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: old.appendingPathComponent("Alica"), to: library.appendingPathComponent("Alica"))
        let moved = try LibraryMigration.move(from: old, into: library)
        XCTAssertEqual(moved.map(\.lastPathComponent), ["Povesti"])
        XCTAssertEqual(LibraryListing.list(library).count, 2)
        XCTAssertEqual(try LibraryMigration.move(from: old, into: library), [])
    }

    func testNothingToMoveIsNotAnError() throws {
        XCTAssertEqual(try LibraryMigration.move(from: temp(), into: temp()), [])
    }
}
```

- [ ] **Step 2: Run them to verify they fail**, then implement.

Run: `cd kit && swift test --filter LibraryLocationTests 2>&1 | grep -E "error:" | head -2`
Expected: `cannot find 'LibraryLocation' in scope`.

```swift
import Foundation

/// Where the audiobooks are: iCloud Drive's Audiobookify folder, or this device.
public enum LibraryLocation: Equatable, Sendable {
    case cloud(URL), onDevice(URL)

    public static let containerID = "iCloud.com.marcomruz.audiobookify"

    public var folder: URL {
        switch self { case .cloud(let url), .onDevice(let url): return url }
    }

    public var isCloud: Bool { if case .cloud = self { return true }; return false }

    /// `container` is `FileManager.default.url(forUbiquityContainerIdentifier:)`, which
    /// may take a moment and must not run on the main thread in the apps.
    public static func resolve(onDevice: URL, container: () -> URL?) -> LibraryLocation {
        container().map { .cloud($0.appendingPathComponent("Documents")) } ?? .onDevice(onDevice)
    }
}
```

`LibraryMigration.swift`:

```swift
import Foundation

/// The Mac's books, moved into iCloud Drive once. Each folder is moved whole
/// and never over another book; what is not a book stays where it was.
public enum LibraryMigration {
    public static func move(from old: URL, into library: URL) throws -> [URL] {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: old.path) else { return [] }
        let books = names.filter { !$0.hasPrefix(".") }.sorted()
            .map { old.appendingPathComponent($0) }
            .filter { LibraryListing.read($0) != nil }
        return try books.map { try Publisher.publish($0, into: library, name: $0.lastPathComponent) }
    }
}
```

`Publisher.publish` gains coordination:

```swift
    public static func publish(_ built: URL, into library: URL, name: String) throws -> URL {
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        let target = LibraryNames.uniqueFolder(in: library, name: name)
        var failure: Error?
        var landed = target
        NSFileCoordinator().coordinate(writingItemAt: built, options: .forMoving,
                                       writingItemAt: target, options: .forReplacing, error: nil) { from, to in
            do { landed = try Self.move(from, to: to) } catch { failure = error }
        }
        if let failure { throw failure }
        return landed
    }
```

`Self.move` is Task 2's composed rename, with `moveItem` as the cross-volume fallback. A coordinator error (the `error:` out-parameter, as an `NSErrorPointer`) is thrown as well.

- [ ] **Step 3: Run the tests to verify they pass**

Run: `cd kit && swift test --filter 'LibraryLocationTests|ComposedNamesTests|ManifestTests|ConverterTests' 2>&1 | grep -E "Executed|error:" | tail -1`
Expected: all pass.

- [ ] **Step 4: Commit**

```bash
git add kit
git commit -m "feat(kit): the library in iCloud Drive, coordinated publishing, and the Mac's move"
```

---

### Task 4: The live list from iCloud, with download states

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Library/LibraryWatcher.swift`, `kit/Sources/AudiobookifyKit/Library/CloudIndex.swift`
- Modify: `kit/Sources/AudiobookifyKit/Library/LibraryListing.swift` (split `read` into file access plus a pure `book(folder:audio:manifest:created:)`)
- Test: `kit/Tests/AudiobookifyKitTests/CloudIndexTests.swift`

**Why:** on the iPhone, a file not yet downloaded exists only as a hidden `.name.icloud` placeholder. A directory listing does not see a book whose audio is still in iCloud. The list therefore comes from `NSMetadataQuery`, which reports real names and states. Only the manifests are fetched, since they are small.

**Interfaces:**
- Produces:
  - `public enum DownloadState: Equatable, Sendable { case here, inCloud, downloading(Double) }`
  - `public struct CloudItem: Equatable, Sendable { let url: URL; let isDownloaded: Bool; let isDownloading: Bool; let percent: Double }`, the parts of an `NSMetadataItem` the list needs.
  - `public enum CloudIndex { static func books(from items: [CloudItem], in library: URL, manifest: (URL) -> [String: Any]) -> [(book: LibraryBook, state: DownloadState)]; static func manifestsToFetch(_ items: [CloudItem]) -> [URL] }`. It is pure: it groups items by their book folder and hands audio names to `LibraryListing.book(...)`.
  - `@MainActor public protocol LibraryWatching: AnyObject { var books: [LibraryBook] { get }; func state(of book: LibraryBook) -> DownloadState; var onChange: (() -> Void)? { get set }; func start(); func refresh() }`
  - `public final class FolderWatcher: LibraryWatching` for the device library. It uses a `DispatchSource` on the folder and lists everything as `.here`.
  - `public final class CloudWatcher: LibraryWatching`. It uses `NSMetadataQuery` in `NSMetadataQueryUbiquitousDocumentsScope`, collecting `NSMetadataItemURLKey`, `NSMetadataUbiquitousItemDownloadingStatusKey`, `NSMetadataUbiquitousItemIsDownloadingKey` and `NSMetadataUbiquitousItemPercentDownloadedKey`. It also downloads the manifests.
  - `public enum CloudFiles { static func download(_ book: LibraryBook) throws; static func removeDownload(_ book: LibraryBook) throws }`, wrapping `startDownloadingUbiquitousItem` and `evictUbiquitousItem` for every audio file.

- [ ] **Step 1: Write the failing tests**

```swift
import XCTest
@testable import AudiobookifyKit

final class CloudIndexTests: XCTestCase {
    let library = URL(fileURLWithPath: "/tmp/Cloud/Documents")
    private func item(_ path: String, here: Bool = true, downloading: Bool = false, percent: Double = 0) -> CloudItem {
        CloudItem(url: library.appendingPathComponent(path), isDownloaded: here, isDownloading: downloading, percent: percent)
    }
    private let manifest: (URL) -> [String: Any] = { folder in
        ["id": "abc", "title": folder.lastPathComponent == "Povesti" ? "Povesti" : "Iná", "author": "A", "kind": "chapters",
         "chapters": [["title": "Úvod", "seconds": 60.0], ["title": "Soľ", "seconds": 90.0]], "total_seconds": 150.0,
         "created": "2026-09-29T07:00:00+00:00"]
    }

    func testABookWithAudioStillInICloudIsListedAsInICloud() {
        let items = [item("Povesti/audiobook.json"), item("Povesti/01 Úvod.m4a", here: false), item("Povesti/02 Soľ.m4a", here: false)]
        let listed = CloudIndex.books(from: items, in: library, manifest: manifest)
        XCTAssertEqual(listed.map(\.book.title), ["Povesti"])
        XCTAssertEqual(listed[0].book.chapters.map(\.title), ["Úvod", "Soľ"])
        XCTAssertEqual(listed[0].state, .inCloud)
    }

    func testABookBeingFetchedShowsHowFar() {
        let items = [item("Povesti/audiobook.json"), item("Povesti/01 Úvod.m4a", here: true),
                     item("Povesti/02 Soľ.m4a", here: false, downloading: true, percent: 40)]
        XCTAssertEqual(CloudIndex.books(from: items, in: library, manifest: manifest)[0].state, .downloading(0.7))
    }

    func testAllAudioHereIsHere() {
        let items = [item("Povesti/audiobook.json"), item("Povesti/01 Úvod.m4a"), item("Povesti/02 Soľ.m4a")]
        XCTAssertEqual(CloudIndex.books(from: items, in: library, manifest: manifest)[0].state, .here)
    }

    func testFoldersWithoutAudioAndHiddenFoldersAreNotBooks() {
        let items = [item("Notes/readme.txt"), item(".Povesti-1-working/01 A.m4a"), item("Povesti/Inbox.txt")]
        XCTAssertEqual(CloudIndex.books(from: items, in: library, manifest: manifest).count, 0)
    }

    func testManifestsNotYetHereAreFetchedFirst() {
        let items = [item("Povesti/audiobook.json", here: false), item("Povesti/01 Úvod.m4a", here: false), item("Iná/audiobook.json")]
        XCTAssertEqual(CloudIndex.manifestsToFetch(items).map { $0.deletingLastPathComponent().lastPathComponent }, ["Povesti"])
    }

    func testABookWhoseManifestHasNotArrivedIsStillListed() {
        let items = [item("Povesti/audiobook.json", here: false), item("Povesti/01 Úvod.m4a", here: false)]
        let listed = CloudIndex.books(from: items, in: library, manifest: { _ in [:] })
        XCTAssertEqual(listed.map(\.book.title), ["Povesti"])
        XCTAssertEqual(listed[0].book.chapters.map(\.file), ["01 Úvod.m4a"])
    }

    func testNamesAreComposedAndOrderedAsTheMacOrdersThem() {
        let items = [item("Povesti/audiobook.json"), item("Povesti/02 So\u{6C}\u{30C}.m4a"), item("Povesti/01 Úvod.m4a")]
        let files = CloudIndex.books(from: items, in: library, manifest: manifest)[0].book.chapters.map(\.file)
        XCTAssertEqual(files.map { Array($0.unicodeScalars) }, ["01 Úvod.m4a", "02 So\u{13E}.m4a"].map { Array($0.unicodeScalars) })
    }
}
```

- [ ] **Step 2: Run them to verify they fail**, then implement.

Run: `cd kit && swift test --filter CloudIndexTests 2>&1 | grep -E "error:" | head -2`
Expected: `cannot find type 'CloudItem' in scope`.

- **`LibraryListing`.** Split `read(_:)` into the file access and `static func book(folder: URL, audio: [String], manifest: [String: Any], created fallback: String) -> LibraryBook?`. `audio` is already composed and sorted. It returns nil when `audio` is empty. `read` calls it; the parity tests from M3 keep passing unchanged.
- **`CloudIndex.books`.**
  1. Group the items by the first path component under `library`, skipping names that start with `.`.
  2. Audio names are the items whose extension is in `LibraryListing.audioSuffixes`, composed.
  3. Call `LibraryListing.book(folder:audio:manifest:created:)` with `manifest(folder)`, and `created` falling back to `""`.
  4. The state: all audio downloaded → `.here`; any downloading → `.downloading(mean of per-file fractions, where a downloaded file counts 1 and a downloading one percent/100)`; otherwise `.inCloud`.
  5. Sort newest first by `created`.
- **`manifestsToFetch`.** The manifests not yet downloaded.
- **`FolderWatcher`.**
  - Lists with `LibraryListing.list(folder)`.
  - Opens a `DispatchSource.makeFileSystemObjectSource(fileDescriptor: open(folder.path, O_EVTONLY), eventMask: .write, queue: .main)` and calls `refresh()` on events.
  - `state` is always `.here`.
- **`CloudWatcher`.**
  - Sets `query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]` and `predicate = NSPredicate(format: "%K LIKE '*'", NSMetadataItemFSNameKey)`.
  - On `.NSMetadataQueryDidFinishGathering` and `.NSMetadataQueryDidUpdate`: disable updates, map `query.results` to `CloudItem`s, enable updates.
  - Calls `FileManager.default.startDownloadingUbiquitousItem(at:)` for each of `manifestsToFetch`.
  - Rebuilds the list with `CloudIndex.books(... manifest: { LibraryListing.readManifest($0) })`, where `readManifest` is made internal-visible, and calls `onChange`.
  - It is run by the apps; there is no unit test for the query itself (Task 10 checks it on the devices).
- **`CloudFiles`.**
  - `download` calls `startDownloadingUbiquitousItem` for every `book.url(of:)`.
  - `removeDownload` calls `evictUbiquitousItem` for each audio file; the manifest stays so the book stays listed.
  - Errors are thrown as they come, and the apps turn them into plain problems.

- [ ] **Step 3: Run the tests to verify they pass**

Run: `cd kit && swift test --filter 'CloudIndexTests|LibraryListingTests' 2>&1 | grep -E "Executed|error:" | tail -1`
Expected: all pass (7 + 5).

- [ ] **Step 4: Commit**

```bash
git add kit
git commit -m "feat(kit): the library listed live from iCloud, with what is downloaded and what is not"
```

---

### Task 5: The iPhone uses iCloud: library, list, downloads, synced marks

**Files:**
- Modify: `ios/Audiobookify/project.yml` (team, entitlements, `NSUbiquitousContainers`), `Sources/AppModel.swift`, `Sources/AppPaths.swift`, `Sources/Views/LibraryView.swift`, `Sources/Views/BookView.swift`, `Sources/Player/PhonePlayer.swift`
- Create: `ios/Audiobookify/Sources/Audiobookify.entitlements`
- Modify: `kit/Sources/AudiobookifyKit/Wording/Wording.swift` (new strings)
- Test: `ios/Audiobookify/Tests/AppModelCloudTests.swift`, and `kit/Tests/AudiobookifyKitTests/WordingTests.swift` (new strings in the no-jargon list)

**Interfaces:**
- Consumes: Tasks 1–4.
- Produces:
  - `AppModel.init(paths:installer:run:location:watcher:listening:)`. The last three default to the real ones: `LibraryLocation.resolve` off the main thread at launch, `CloudWatcher`/`FolderWatcher`, and `ListeningStore(local: DefaultsShelf(), cloud: CloudShelf())`.
  - `AppModel.library` from the watcher; `AppModel.state(of:) -> DownloadState`; `AppModel.play(_ book:)`, which downloads first when needed; `AppModel.keepOnPhone(_:)`, `AppModel.removeDownload(_:)`; `AppModel.notice: String?`, shown once.
  - `Wording`:
    - `inICloud` = "In iCloud", `downloading` = "Downloading";
    - `keepOnPhone` = "Keep on this iPhone", `removeDownload` = "Remove download";
    - `iCloudOffPhone` = "iCloud Drive is off, so your audiobooks are kept on this iPhone only.";
    - `iCloudOffMac` = "iCloud Drive is off, so your audiobooks are kept on this Mac only.";
    - `movedToICloud` = "Your audiobooks are now in iCloud Drive, in the Audiobookify folder.";
    - `downloadFailed` as a `PlainError`: message "This audiobook couldn't be downloaded from iCloud.", suggestion "Check the internet connection, then try again."

- [ ] **Step 1: Configure the project**

In `project.yml`, for the `Audiobookify` target:

```yaml
    entitlements:
      path: Sources/Audiobookify.entitlements
      properties:
        com.apple.developer.icloud-container-identifiers: [iCloud.com.marcomruz.audiobookify]
        com.apple.developer.icloud-services: [CloudDocuments]
        com.apple.developer.ubiquity-container-identifiers: [iCloud.com.marcomruz.audiobookify]
        com.apple.developer.ubiquity-kvstore-identifier: $(TeamIdentifierPrefix)com.marcomruz.audiobookify
```

Under `info.properties`:

```yaml
        NSUbiquitousContainers:
          iCloud.com.marcomruz.audiobookify:
            NSUbiquitousContainerIsDocumentScopePublic: true
            NSUbiquitousContainerName: Audiobookify
            NSUbiquitousContainerSupportedFolderLevels: Any
```

Under `settings`, add `DEVELOPMENT_TEAM: TBW9DM524F`.

The key-value store identifier is the same on the Mac, because both apps share the bundle id `com.marcomruz.audiobookify`. That is what makes the marks shared.

Run: `cd ios/Audiobookify && xcodegen generate && xcodebuild -project Audiobookify.xcodeproj -scheme Audiobookify -destination 'generic/platform=iOS' -allowProvisioningUpdates build 2>&1 | grep -E "error:|BUILD (SUCCEEDED|FAILED)" | tail -3`
Expected: `** BUILD SUCCEEDED **`. This registers the app id and the container on the team through automatic signing. Record in the ledger that the account now has them.

- [ ] **Step 2: Write the failing tests**

```swift
import AudiobookifyKit
import XCTest
@testable import Audiobookify

@MainActor
final class FakeWatcher: LibraryWatching {
    var books: [LibraryBook] = []
    var states: [String: DownloadState] = [:]
    var onChange: (() -> Void)?
    var started = false
    func state(of book: LibraryBook) -> DownloadState { states[book.id] ?? .here }
    func start() { started = true }
    func refresh() { onChange?() }
}

@MainActor
final class AppModelCloudTests: XCTestCase {
    private func model(location: LibraryLocation, watcher: FakeWatcher = FakeWatcher(), defaults: UserDefaults = UserDefaults(suiteName: UUID().uuidString)!) -> AppModel {
        AppModel(paths: .temporary(), installer: FakeInstaller(), location: location, watcher: watcher,
                 listening: ListeningStore(local: MemoryShelf(), cloud: MemoryShelf()), defaults: defaults)
    }

    func testBooksAreMadeIntoTheICloudLibrary() {
        let cloud = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        XCTAssertEqual(model(location: .cloud(cloud)).libraryFolder, cloud)
    }

    func testTheICloudOffNoticeIsShownOnce() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let here = FileManager.default.temporaryDirectory
        XCTAssertEqual(model(location: .onDevice(here), defaults: defaults).notice, Wording.iCloudOffPhone)
        XCTAssertNil(model(location: .onDevice(here), defaults: defaults).notice)
        XCTAssertNil(model(location: .cloud(here), defaults: UserDefaults(suiteName: UUID().uuidString)!).notice)
    }

    func testTheListFollowsICloud() {
        let watcher = FakeWatcher()
        let m = model(location: .cloud(FileManager.default.temporaryDirectory), watcher: watcher)
        XCTAssertTrue(watcher.started)
        watcher.books = [LibraryBook.sample()]
        watcher.refresh()
        XCTAssertEqual(m.library.map(\.title), ["Povesti"])
    }

    func testABookInICloudIsFetchedBeforeItPlays() async {
        let watcher = FakeWatcher()
        let book = LibraryBook.sample()
        watcher.books = [book]; watcher.states[book.id] = .inCloud
        let m = model(location: .cloud(FileManager.default.temporaryDirectory), watcher: watcher)
        var asked: [String] = []
        m.download = { asked.append($0.id) }
        await m.play(book)
        XCTAssertEqual(asked, [book.id])
        XCTAssertNil(m.player.bookID, "nothing plays until the audio is here")
    }

    func testRemovingADownloadNeverDeletesTheBook() {
        let watcher = FakeWatcher()
        let book = LibraryBook.sample()
        watcher.books = [book]
        let m = model(location: .cloud(FileManager.default.temporaryDirectory), watcher: watcher)
        var evicted: [String] = []
        m.evict = { evicted.append($0.id) }
        m.removeDownload(book)
        XCTAssertEqual(evicted, [book.id])
        XCTAssertEqual(m.library.map(\.id), [book.id])
    }
}
```

`AppModel` gains injectable `download`/`evict` closures, defaulting to `CloudFiles.download`/`removeDownload`, and a `defaults: UserDefaults = .standard` parameter for the notice. `libraryFolder` is `location.folder`.

- [ ] **Step 3: Run them to verify they fail, then implement**

- **`AppModel`.**
  - The converter's `library:` becomes `location.folder`; `workingRoot` stays local (`paths.working`).
  - The watcher's `onChange` sets `library = watcher.books`, and `start()` runs in `init`.
  - `refreshLibrary()` calls `watcher.refresh()`.
  - The notice: when `location` is `.onDevice` and `defaults.bool(forKey: "notice.iCloudOff")` is false, set `notice = Wording.iCloudOffPhone` and the flag.
  - `play(_:)`: if `watcher.state(of:)` is not `.here`, call `download(book)` and return. The row shows the progress, and she taps Play again once it is here. Otherwise call `player.continueListening(book)`.
  - `keepOnPhone` is `download`. iOS has no public "keep downloaded" switch, so the system may still remove the download when storage runs short. Ledger this.
  - Download errors become `problem = Problem(CloudProblem.downloadFailed)`.
- **The launch location.** In `AudiobookifyApp`, resolve the location with `LibraryLocation.resolve(onDevice: paths.library, container: { FileManager.default.url(forUbiquityContainerIdentifier: LibraryLocation.containerID) })`. It runs before creating the model, off the main thread, in `Task.detached`, while the launch animation plays.
- **Views.**
  - `LibraryView` rows show `Wording.inICloud` for `.inCloud`, and a `ProgressView(value:)` with `Wording.downloading` for `.downloading`.
  - A `.contextMenu` on each row offers `Wording.keepOnPhone` and `Wording.removeDownload`.
  - `BookView`'s Play/Continue calls `model.play(book)`.
  - The notice shows as a single `.alert` with `Wording.allRight`.
- **Player.** `PhonePlayer` uses `PositionKeeping` (Task 1).

- [ ] **Step 4: Run the tests to verify they pass**

Run: the iPhone `xcodebuild test …` (simulator; the tests inject fakes, so no iCloud account is needed), and `cd kit && swift test --filter WordingTests`.
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add ios/Audiobookify kit
git commit -m "feat(ios): the library in iCloud Drive, books fetched when she plays them, marks shared"
```

---

### Task 6: Favourites and listened-to on the iPhone, and sending a book

**Files:**
- Modify: `ios/Audiobookify/Sources/Views/LibraryView.swift`, `Sources/Views/BookView.swift`, `Sources/Player/PhonePlayer.swift` (chapter end reported), `Sources/AppModel.swift`
- Modify: `kit/Sources/AudiobookifyKit/Wording/Wording.swift` (the Mac's `ChapterActions` strings), `kit/Sources/AudiobookifyKit/Playback/Phrasing.swift` (`withFinished` returns)
- Test: `ios/Audiobookify/Tests/ListeningScreenTests.swift`, `kit/Tests/AudiobookifyKitTests/PhrasingTests.swift`

**Interfaces:**
- Consumes: `ListeningStore` (Task 1).
- Produces:
  - `Wording.favourites`, `addFavourite`, `removeFavourite`, `listenedTo`, `markListened`, `markNotListened`, `markChapterListened`, `markChapterNotListened` and `send` = "Send". The texts are exactly the Mac's `ChapterActions`.
  - `Phrasing.withFinished(_:isFinished:)` (the Mac's).
  - `PhonePlayer.onChapterFinished: ((LibraryBook, String) -> Void)?`
  - `LibraryScreen.sections(books:isFavourite:) -> (favourites: [LibraryBook], others: [LibraryBook])`, pure.

- [ ] **Step 1: Write the failing tests**

```swift
import AudiobookifyKit
import XCTest
@testable import Audiobookify

@MainActor
final class ListeningScreenTests: XCTestCase {
    func testFavouritesComeFirstAndOnlyOnce() {
        let a = LibraryBook.sample(folder: URL(fileURLWithPath: "/tmp/A")), b = LibraryBook.sample(folder: URL(fileURLWithPath: "/tmp/B"))
        let s = LibraryScreen.sections(books: [a, b], isFavourite: { $0.folder == b.folder })
        XCTAssertEqual(s.favourites.map(\.folder), [b.folder]); XCTAssertEqual(s.others.map(\.folder), [a.folder])
    }

    func testHearingAChapterToTheEndMarksIt() {
        let store = ListeningStore(local: MemoryShelf(), cloud: MemoryShelf())
        let model = AppModel(paths: .temporary(), installer: FakeInstaller(), location: .onDevice(FileManager.default.temporaryDirectory),
                             watcher: FakeWatcher(), listening: store, defaults: UserDefaults(suiteName: UUID().uuidString)!)
        let book = LibraryBook.sample()
        model.player.onChapterFinished?(book, "01 Úvod.m4a")
        XCTAssertTrue(store.isFinished(chapter: "01 Úvod.m4a", of: book))
    }
}
```

In `PhrasingTests`, add the Mac's two `withFinished` checks: `"Listened to · 12 minutes"` for a finished row, and `"12 minutes"` otherwise.

- [ ] **Step 2: Run them to verify they fail, then implement**

- **`AppModel.init`** sets `player.onChapterFinished = { [listening] book, file in listening.finished(chapter: file, of: book) }`.
- **`PhonePlayer.itemEnded`** calls `onChapterFinished?(book, file.lastPathComponent)` before moving on, as the Mac's player does. For a joined file, it marks every chapter of the book at the end of the file, because the Mac marks per file.
- **`LibraryView`.**
  - Sections: Favourites first (only when not empty), then My audiobooks.
  - Each row's detail is `Phrasing.withFinished(summary, isFinished: store.isFinished(book))`.
  - The context menu adds favourite on/off.
- **`BookView`.** A row under the main buttons: favourite (a heart with its label); listened to; send (`ShareLink(items: book.chapters.map(book.url(of:)))`, disabled unless the book is `.here`); and remove download (only in iCloud). Chapter rows show "Listened to" and swipe to mark or unmark.

- [ ] **Step 3: Run the tests to verify they pass, and check the screens**

Run: the iPhone tests and `cd kit && swift test --filter 'PhrasingTests|WordingTests'`.
Expected: all pass. Render `LibraryView` and `BookView` with `ScreenSnapshots` (add both), read the images, and check them against the Don't-Make-Me-Think gate from Milestone 3. The one prominent action stays Play/Continue; the secondary row must not compete with it.

- [ ] **Step 4: Commit**

```bash
git add ios/Audiobookify kit
git commit -m "feat(ios): favourites, listened-to marks and sending a book, shared with the Mac"
```

---

### Task 7: The Mac app on XcodeGen, using the kit

**Files:**
- Create: `app/project.yml`
- Delete: `app/Audiobookify.xcodeproj` from git (generated from now on; add `app/*.xcodeproj/` to `.gitignore`)
- Delete: `app/Audiobookify/Models/PlaybackQueue.swift`, `LibraryFormat.swift`, `ListeningRecord.swift`; `app/Audiobookify/Services/ListeningStore.swift`
- Modify: every Mac file that used them (import `AudiobookifyKit`; `LibraryFormat` → `Phrasing`; `ChapterActions` strings stay as the Mac's `enum` but point at `Wording`); `app/Audiobookify/Models/SidecarEvent.swift` (`extension SidecarEvent.Library.Book: ListenableBook`)
- Modify: `app/run-tests.sh` (builds the checks through `xcodebuild`), `app/Tests/main.swift` (checks now covered by the kit tests are removed, with a comment naming the kit test file)

**Interfaces:**
- Consumes: the kit's `PlaybackQueue`, `PlaybackError`, `Phrasing`, `ListeningRecord`, `ListeningStore`, `DefaultsShelf`, `CloudShelf`, `ListeningKey`.

- [ ] **Step 1: Write `app/project.yml`**, reproducing the current project's settings exactly (read them from `app/Audiobookify.xcodeproj/project.pbxproj`):
  - macOS 14.0; `ARCHS = arm64`; Swift 5;
  - bundle id `com.marcomruz.audiobookify`; entitlements `Audiobookify/Audiobookify.entitlements`; the asset catalog and app icon;
  - plus `DEVELOPMENT_TEAM: TBW9DM524F`, `CODE_SIGN_STYLE: Automatic` and the `AudiobookifyKit` package (`path: ../kit`).

  Add a command-line target `AudiobookifyChecks`:
  - sources `Tests/main.swift` plus the Mac model and service files that `run-tests.sh` compiles today;
  - depends on the kit;
  - `run-tests.sh` becomes `xcodegen generate` + `xcodebuild -scheme AudiobookifyChecks build` + running the binary.

  Run: `cd app && xcodegen generate && xcodebuild -project Audiobookify.xcodeproj -scheme Audiobookify -configuration Debug -derivedDataPath build -allowProvisioningUpdates build 2>&1 | grep -E "error:|BUILD" | tail -3`
  Expected: `** BUILD SUCCEEDED **`, with nothing changed yet except the project.

- [ ] **Step 2: Switch to the kit's types.** Delete the four Mac files, add `import AudiobookifyKit` where needed, and conform `SidecarEvent.Library.Book` to `ListenableBook`:

```swift
extension SidecarEvent.Library.Book: ListenableBook {
    public var folderName: String { URL(fileURLWithPath: folder).lastPathComponent.precomposedStringWithCanonicalMapping }
    public var chapterFiles: [String] { chapters.map(\.file) }
}
```

The Mac's `PlainError` struct stays for the sidecar's messages, and `PlaybackError` values show through the same `ProblemView`. `AudiobookPlayer.problem` becomes `PlaybackError?`. `ProblemView` takes `(message:suggestion:)` so both kinds fit.

- [ ] **Step 3: Run the Mac checks and the kit tests**

Run: `cd app && ./run-tests.sh | tail -2` and `cd kit && swift test 2>&1 | grep -E "Executed [0-9]+ tests" | tail -1`
Expected: `ALL PASSED` and the kit green. Then build and launch the Mac app (`open app/build/Build/Products/Debug/Audiobookify.app`), and take a screenshot to confirm the library still lists (screen recording permission permitting; otherwise note it).

- [ ] **Step 4: Commit**

```bash
git add -A app .gitignore
git commit -m "refactor(mac): the Mac app on XcodeGen, using the kit's playback rules and listening marks"
```

---

### Task 8: The Mac's library in iCloud, the move, and "where I stopped"

**Files:**
- Modify: `app/project.yml` (entitlements: the same four iCloud keys as the iPhone; `NSUbiquitousContainers` in Info), `app/Audiobookify/Audiobookify.entitlements`
- Modify: `app/Audiobookify/Models/ConversionModel.swift`:
  - `destination` becomes local staging `~/Library/Application Support/Audiobookify/Staging`;
  - the library comes from the kit watcher;
  - finished jobs are published with `Publisher.publish`;
  - the move and the notices.
- Modify: `app/Audiobookify/Services/AudiobookPlayer.swift` (place kept and restored, through `PositionKeeping` adapted to `SidecarEvent.Library.Book`), `app/Audiobookify/Views/LibraryDetailView.swift` ("Continue" when there is a place; "In iCloud" and a download before play, share or Apple Books)
- Create: `app/Audiobookify/Models/MacLibrary.swift` (turns the kit's `LibraryBook` into `SidecarEvent.Library.Book`, so the views are unchanged)
- Test: `app/Tests/main.swift` (new checks: `MacLibrary` mapping; the move said once; staging → library on done)

**Interfaces:**
- Consumes: `LibraryLocation`, `LibraryMigration`, `Publisher`, `CloudWatcher`/`FolderWatcher`, `CloudFiles`, `ListeningStore`, `Wording.movedToICloud`/`iCloudOffMac`.
- Produces:
  - `MacLibrary.book(_ book: LibraryBook) -> SidecarEvent.Library.Book`
  - `ConversionModel.location: LibraryLocation`, `ConversionModel.notice: String?`

- [ ] **Step 1: Write the failing checks** in `app/Tests/main.swift`:

```swift
print("\n=== the library in iCloud ===")
do {
    let kitBook = LibraryBook(stableID: "abc", title: "Povesti", author: "A", folder: URL(fileURLWithPath: "/x/Povesti"),
                              kind: "chapters", chapterCount: 2, totalSeconds: 120, created: "2026-09-29T07:00:00+00:00",
                              chapters: [LibraryChapter(title: "Úvod", seconds: 60, file: "01 Úvod.m4a"),
                                         LibraryChapter(title: "Soľ", seconds: 60, file: "02 Soľ.m4a")])
    let mac = MacLibrary.book(kitBook)
    check("a kit book is the same book on the Mac", ListeningKey.book(mac) == ListeningKey.book(kitBook))
    check("with its chapters and files", mac.chapters.map(\.file) == ["01 Úvod.m4a", "02 Soľ.m4a"])
    check("and its folder", mac.folder == "/x/Povesti")

    let old = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let cloud = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let defaults = UserDefaults(suiteName: UUID().uuidString)!
    try! FileManager.default.createDirectory(at: old.appendingPathComponent("Povesti"), withIntermediateDirectories: true)
    try! Data().write(to: old.appendingPathComponent("Povesti/01 A.mp3"))
    let first = MacLibrary.moveIn(from: old, to: .cloud(cloud), defaults: defaults)
    check("the Mac's books move into iCloud once, and it says so", first == Wording.movedToICloud)
    check("the book is there", LibraryListing.list(cloud).count == 1)
    check("and it is not said again", MacLibrary.moveIn(from: old, to: .cloud(cloud), defaults: defaults) == nil)
    check("without iCloud nothing moves and it says so once",
          MacLibrary.moveIn(from: old, to: .onDevice(old), defaults: UserDefaults(suiteName: UUID().uuidString)!) == Wording.iCloudOffMac)
}
```

`MacLibrary.moveIn(from:to:defaults:) -> String?` does the following:
- **With `.cloud`:** it runs `LibraryMigration.move`. The first time it moves anything (flag `notice.movedToICloud`), it returns the sentence. With nothing moved and the flag unset, it returns nil and sets nothing. A Mac with no books needs no sentence.
- **With `.onDevice`:** it returns `iCloudOffMac` once (flag `notice.iCloudOff`).
- **Otherwise:** nil.

- [ ] **Step 2: Run them to verify they fail, then implement**

Run: `cd app && ./run-tests.sh | tail -3`
Expected: a build failure, `cannot find 'MacLibrary' in scope`.

- **`ConversionModel.start()`.**
  1. Resolve the location off the main thread.
  2. `notice = MacLibrary.moveIn(from: ~/Music/Audiobookify, to: location, defaults: .standard)`.
  3. When `location` is `.onDevice`, it is `~/Music/Audiobookify` itself, as today.
  4. Start `CloudWatcher` or `FolderWatcher`, and set `library = watcher.books.map(MacLibrary.book)` on every change.
  5. Stop sending `requestLibrary()`.
- **Finished jobs.** `destination` becomes the staging folder. When a job reaches `.done`, its first output (the folder) is published with `Publisher.publish(folder, into: location.folder, name: folder.lastPathComponent)`, off the main thread. The job's `outputs` are rewritten to the published paths before any view uses them (the done screen, Send to my phone, Add to Apple Books). A failed publish shows "The audio couldn't be saved." with its suggestion, and the book stays in staging so nothing is lost.
- **A book still in iCloud.** Play, Send to my phone, Add to Apple Books and Show me where it is first call `CloudFiles.download` when the watcher says `.inCloud`, and show `Wording.downloading` with progress in the detail pane. Actions wait until the book is `.here`.
- **"Where I stopped".** `AudiobookPlayer` gets the iPhone player's `rememberPlace`/`continueListening`, through the store (adapter: `ListeningStore.position(for:)` with `SidecarEvent.Library.Book`, as a `ListenableBook`). `LibraryDetailView` shows `Wording.resume` ("Continue") as the main button when there is a place, and "Play from the start" under it.
- **Entitlements and Info.** Add the four iCloud keys and `NSUbiquitousContainers` in `project.yml`. Keep the existing hardened-runtime keys.

- [ ] **Step 3: Run the checks and build**

Run: `cd app && ./run-tests.sh | tail -2`, then `cd app && xcodegen generate && xcodebuild … -allowProvisioningUpdates build`, then launch.
Expected: `ALL PASSED`. The build is signed with the team and has the container. At first launch it moves `~/Music/Audiobookify` into `~/Library/Mobile Documents/iCloud~com~marcomruz~audiobookify/Documents` and shows the sentence once.

Before that first launch, back up `~/Music/Audiobookify`: `ditto ~/Music/Audiobookify ~/Music/Audiobookify-backup-2026-09-29`. The move is real, and it is Marco's data.

- [ ] **Step 4: Commit**

```bash
git add -A app kit
git commit -m "feat(mac): the library in iCloud Drive, the books moved in once, and where she stopped"
```

---

### Task 9: Signing the Mac release with the team

**Files:**
- Modify: `packaging/build-release.sh` (build with the team, not `CODE_SIGN_IDENTITY="-"`), `packaging/sign.sh` (re-sign nested code, then the app with its own entitlements and the embedded provisioning profile kept), `packaging/README.md`

- [ ] **Step 1: Make signing keep iCloud**

`sign.sh`, with `SIGN_IDENTITY` defaulting to `Apple Development: Marco Mruz (946GBK6UNG)` when it is in the keychain:
1. Extract the built app's entitlements: `codesign -d --entitlements - --xml "$APP" > "$WORK/app.entitlements"`. Xcode has already expanded `$(TeamIdentifierPrefix)` in them.
2. Sign nested code inside out, as today.
3. Sign the app last with `--entitlements "$WORK/app.entitlements" --options runtime`.
4. Leave `Contents/embedded.provisionprofile` in place.

`build-release.sh` drops `CODE_SIGN_IDENTITY="-"` and passes `DEVELOPMENT_TEAM=TBW9DM524F -allowProvisioningUpdates`.

- [ ] **Step 2: Verify**

Run: `cd packaging && ./build-release.sh 2>&1 | tail -5`, then:
- `codesign -dv --entitlements - "$APP" 2>&1 | grep -E "Authority=Apple Development|icloud-container-identifiers|ubiquity-kvstore" | head`;
- `codesign --verify --deep --strict "$APP" && echo VALID`;
- `spctl -a -vv "$APP"` (expected to say it is not notarised; it runs on registered Macs only).

Expected:
- the Apple Development authority;
- both iCloud keys with `TBW9DM524F.com.marcomruz.audiobookify`;
- `VALID`.

Launch the release app once and confirm the library lists.

- [ ] **Step 3: Commit**

```bash
git add packaging
git commit -m "build(mac): release signed with the team so iCloud works"
```

---

### Task 10: On her devices: register her Mac, check sync, write it down

**Files:**
- Create: `docs/superpowers/specs/2026-09-29-ios-m4-results.md`
- Modify: `CLAUDE.md`:
  - layout: the Mac app on XcodeGen;
  - commands: `xcodegen generate` in `app/`;
  - "Known gaps": the iCloud entry is replaced by "iCloud works on Macs registered to the team; not notarised";
  - Facts:
    - the NFD/NFC entry updated (the kit now writes composed names);
    - "a book not downloaded is invisible to a directory listing on iPhone";
    - "the key-value store is shared because both apps have the same bundle id".

- [ ] **Step 1: Run every suite**

Run: kit `swift test`, the iPhone `xcodebuild test`, `cd cli && .venv/bin/python -m pytest tests -q`, and `cd app && ./run-tests.sh`.
Expected: all pass.

- [ ] **Step 2: Hand over the checklist** (Marco runs it, and the numbers are filled in from what he reports):

1. **Register her Mac.** On her Mac, open System Information and copy the *Hardware UUID* (the *Provisioning UDID* on Apple silicon). Add it in Xcode › Settings › Accounts › Team › Manage Certificates… or at developer.apple.com › Devices. Then run `packaging/build-release.sh` so its profile includes her Mac.
2. **Sign in.** Both devices on her Apple ID, with iCloud Drive on.
3. **The move.** Install the Mac app on her Mac. Expected: the move sentence once, and the books in Finder › iCloud Drive › Audiobookify.
4. **iPhone → Mac.** Make a short book on the iPhone. Expected: it appears on the Mac within about a minute, without any action.
5. **Mac → iPhone.** Make a book on the Mac. Expected: it appears on the iPhone as *In iCloud*; Play downloads it with progress, then plays.
6. **Marks.** Favourite a book on the iPhone, and mark a chapter as listened to on the Mac. Expected: both show on both devices.
7. **Where I stopped.** Listen 2 minutes on the iPhone and pause. Open the same book on the Mac. Expected: "Continue" starts about 2 s before that place.
8. **Remove download.** Long-press, then *Remove download*. Expected: the book stays listed as *In iCloud*, and the space is freed in Settings › General › iPhone Storage.
9. **Offline.** Airplane mode on the iPhone: make a book, then turn networking back on. Expected: it appears on the Mac.

- [ ] **Step 3: Commit**

```bash
git add docs/superpowers/specs/2026-09-29-ios-m4-results.md CLAUDE.md
git commit -m "docs: iCloud commands, facts and the two-device checklist"
```
