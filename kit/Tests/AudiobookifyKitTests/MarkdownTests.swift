import XCTest
@testable import AudiobookifyKit

final class MarkdownTests: XCTestCase {
    func testFrontMatterSplitsAsPythonSplitsIt() {
        for (i, c) in Parity.cases("split_front_matter").enumerated() {
            let got = Markdown.splitFrontMatter(c.args[0].string!)
            let want = c.out!.array!
            XCTAssertEqual(got.metadata, want[0].object!.mapValues { $0.string! }, "case \(i)")
            XCTAssertEqual(got.body, want[1].string, "case \(i)")
        }
    }

    func testChapterLevelMatchesPython() {
        for (i, c) in Parity.cases("chapter_level").enumerated() {
            XCTAssertEqual(Markdown.chapterLevel(html: c.args[0].object!["html"]!.string!), c.out?.int, "case \(i)")
        }
    }

    func testWholeMarkdownBooksReadAsPythonReadsThem() throws {
        for name in ["slovak-notes-md", "ukazka-md"] {
            let fixture = Parity.book(name)
            let book = try Markdown.read(VoiceReference.root.appendingPathComponent(fixture.source))
            XCTAssertEqual(book.title, fixture.title, name)
            XCTAssertEqual(book.language, fixture.language, name)
            XCTAssertEqual(book.chapters.map(\.title), fixture.chapters.map(\.title), name)
            XCTAssertEqual(book.chapters.map(\.text), fixture.chapters.map(\.text), name)
        }
    }
}

final class MarkdownBookTests: XCTestCase {
    /// Every Markdown file the Python suite reads, read again in Swift.
    func testEveryRecordedMarkdownFileReadsAsPythonReadsIt() throws {
        for (i, c) in Parity.cases("extract_markdown").enumerated() {
            let file = c.args[0].object!
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(file["name"]!.string!)
            try Data(base64Encoded: file["file_base64"]!.string!)!.write(to: url)

            if c.raises != nil {
                XCTAssertThrowsError(try Markdown.read(url), "case \(i)")
                continue
            }
            let want = c.out!.object!
            let book = try Markdown.read(url)
            XCTAssertEqual(book.title, want["title"]?.string, "case \(i) title")
            XCTAssertEqual(book.author, want["author"]?.string, "case \(i) author")
            XCTAssertEqual(book.language, want["language"]?.string, "case \(i) language")
            XCTAssertEqual(book.chapters, Parity.chapters(want["chapters"]), "case \(i) chapters")
        }
    }
}
