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
        // A book still being written: it has audio, but is not finished.
        try Data().write(to: old.appendingPathComponent(".Kniha-1-working/01 A.mp3"))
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
