import XCTest
@testable import AudiobookifyKit

final class LibraryNamesTests: XCTestCase {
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
}
