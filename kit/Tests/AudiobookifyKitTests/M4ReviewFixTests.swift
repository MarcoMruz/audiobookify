import XCTest
@testable import AudiobookifyKit

final class M4ReviewFixTests: XCTestCase {
    // C1: a place is saved only when listening moved it.
    func testTheSamePlaceIsNotSavedAgain() {
        let saved = ResumePosition(file: "02.m4a", seconds: 600, at: 100)
        XCTAssertFalse(ResumePolicy.shouldSave(file: "02.m4a", seconds: 600.4, since: saved))
        XCTAssertTrue(ResumePolicy.shouldSave(file: "02.m4a", seconds: 615, since: saved))
        XCTAssertTrue(ResumePolicy.shouldSave(file: "03.m4a", seconds: 600, since: saved))
        XCTAssertTrue(ResumePolicy.shouldSave(file: "02.m4a", seconds: 600, since: nil))
    }

    // I1: a place from the other device, later than this device's last, is taken first.
    func testALaterPlaceFromTheOtherDeviceIsTaken() {
        let mine = ResumePosition(file: "02.m4a", seconds: 600, at: 100)
        let theirs = ResumePosition(file: "05.m4a", seconds: 30, at: 200)
        XCTAssertEqual(ResumePolicy.newerPlace(stored: theirs, lastSaved: mine), theirs)
        XCTAssertNil(ResumePolicy.newerPlace(stored: mine, lastSaved: mine))
        XCTAssertNil(ResumePolicy.newerPlace(stored: ResumePosition(file: "01.m4a", seconds: 1, at: 50), lastSaved: mine))
        XCTAssertNil(ResumePolicy.newerPlace(stored: nil, lastSaved: mine))
    }

    let library = URL(fileURLWithPath: "/tmp/Cloud/Documents")
    private func item(_ path: String, in root: URL? = nil, here: Bool = true) -> CloudItem {
        CloudItem(url: (root ?? library).appendingPathComponent(path), isDownloaded: here, isDownloading: false, percent: 0)
    }
    private func twelveChapters(_ folder: URL) -> [String: Any] {
        ["title": "Povesti", "kind": "chapters", "created": "2026-09-29T07:00:00+00:00",
         "chapters": (1...12).map { ["title": "K\($0)", "seconds": 60.0] }]
    }

    // I2: a book whose files are still arriving is not here, and has its real chapter count.
    func testABookStillArrivingIsNotHere() {
        let items = [item("Povesti/audiobook.json")] + (1...3).map { item(String(format: "Povesti/%02d K.m4a", $0)) }
        let listed = CloudIndex.books(from: items, in: library, manifest: twelveChapters)
        XCTAssertEqual(listed.first?.book.chapterCount, 12)
        XCTAssertNotEqual(listed.first?.state, .here)
    }

    // A joined book is one file holding every chapter: all here means here.
    func testAJoinedBookThatIsHereIsHere() {
        let joined: (URL) -> [String: Any] = { _ in
            ["title": "Povesti", "kind": "single", "created": "2026-09-29T07:00:00+00:00",
             "chapters": (1...12).map { ["title": "K\($0)", "seconds": 60.0] }]
        }
        let items = [item("Povesti/audiobook.json"), item("Povesti/Povesti.m4b")]
        let listed = CloudIndex.books(from: items, in: library, manifest: joined)
        XCTAssertEqual(listed.first?.state, .here)
    }

    // I7: a manifest still in iCloud is not read (reading it would wait for the download).
    func testAManifestNotHereIsNotRead() {
        var read: [String] = []
        let items = [item("Povesti/audiobook.json", here: false), item("Povesti/01 K.m4a", here: false)]
        _ = CloudIndex.books(from: items, in: library, manifest: { read.append($0.lastPathComponent); return [:] })
        XCTAssertEqual(read, [])
    }

    // Open question: iCloud may report /private/var/… for a container at /var/… (or the reverse).
    func testPathsThroughASymlinkStillMatch() throws {
        let real = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: real.appendingPathComponent("Povesti"), withIntermediateDirectories: true)
        let viaPrivate = URL(fileURLWithPath: "/private" + real.path)
        let root = real.path.hasPrefix("/private") ? URL(fileURLWithPath: String(real.path.dropFirst("/private".count))) : viaPrivate
        let items = [item("Povesti/audiobook.json", in: root), item("Povesti/01 K.m4a", in: root)]
        XCTAssertEqual(CloudIndex.books(from: items, in: real, manifest: { _ in [:] }).count, 1)
    }

    // I4: one book that cannot move does not stop the others.
    func testOneBookThatCannotMoveDoesNotStopTheOthers() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let old = root.appendingPathComponent("old"), library = root.appendingPathComponent("lib")
        for title in ["A", "B", "C"] {
            let folder = old.appendingPathComponent(title)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data().write(to: folder.appendingPathComponent("01 A.mp3"))
        }
        // B cannot be moved: its folder may not be changed.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: old.appendingPathComponent("B").path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: old.appendingPathComponent("B").path) }
        let result = LibraryMigration.moveEach(from: old, into: library)
        XCTAssertEqual(Set(result.moved.map(\.lastPathComponent)), ["A", "C"])
        XCTAssertEqual(result.left.map(\.lastPathComponent), ["B"])
    }
}

final class MoveInTests: XCTestCase {
    private func temp() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }
    private func book(_ title: String, in parent: URL) throws -> URL {
        let folder = parent.appendingPathComponent(title)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appendingPathComponent("01 A.mp3"))
        return folder
    }
    private var defaults: UserDefaults { UserDefaults(suiteName: UUID().uuidString)! }

    func testBooksMoveInAndItIsSaidOnce() throws {
        let old = temp(), cloud = temp(), d = defaults
        _ = try book("Povesti", in: old)
        XCTAssertEqual(LibraryMigration.moveIn(from: old, to: .cloud(cloud), defaults: d, offNotice: "off"), Wording.movedToICloud)
        _ = try book("Alica", in: old)
        XCTAssertNil(LibraryMigration.moveIn(from: old, to: .cloud(cloud), defaults: d, offNotice: "off"))
        XCTAssertEqual(LibraryListing.list(cloud).count, 2)
    }

    func testBooksThatCouldNotMoveAreMentioned() throws {
        let old = temp(), cloud = temp()
        let stuck = try book("Povesti", in: old)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: stuck.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stuck.path) }
        XCTAssertEqual(LibraryMigration.moveIn(from: old, to: .cloud(cloud), defaults: defaults, offNotice: "off"), Wording.someStayedBehind)
    }

    func testWithoutICloudTheOffNoticeIsSaidOnce() {
        let d = defaults
        XCTAssertEqual(LibraryMigration.moveIn(from: temp(), to: .onDevice(temp()), defaults: d, offNotice: "off"), "off")
        XCTAssertNil(LibraryMigration.moveIn(from: temp(), to: .onDevice(temp()), defaults: d, offNotice: "off"))
    }

    func testNothingToMoveSaysNothing() {
        XCTAssertNil(LibraryMigration.moveIn(from: temp(), to: .cloud(temp()), defaults: defaults, offNotice: "off"))
    }
}
