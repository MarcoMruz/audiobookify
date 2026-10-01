import XCTest
@testable import AudiobookifyKit

final class ManifestTests: XCTestCase {
    func testWritesWhatTheMacWrites() throws {
        let reference = try JSONSerialization.jsonObject(
            with: Data(contentsOf: AudioReference.folder.appendingPathComponent("reference.json"))) as! [String: Any]
        let mac = try JSONDecoder().decode(Manifest.self,
                                           from: JSONSerialization.data(withJSONObject: reference["manifest"]!))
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

    func testTheGenreIsKeptOnlyWhenTheBookHasOne() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appendingPathComponent("01 Úvod.m4a"))
        try Manifest.make(title: "T", author: "A", language: "sk", kind: "chapters", chapters: [("Úvod", 1)],
                          genre: "Fantasy").write(into: folder)
        XCTAssertEqual(LibraryListing.read(folder)?.genre, "Fantasy")
        try Manifest.make(title: "T", author: "A", language: "sk", kind: "chapters", chapters: [("Úvod", 1)]).write(into: folder)
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appendingPathComponent("audiobook.json"))) as! [String: Any]
        XCTAssertNil(json["genre"], "no genre key, as the Mac writes none")
        XCTAssertNil(LibraryListing.read(folder)?.genre)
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
