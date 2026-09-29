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
