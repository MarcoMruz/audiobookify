import XCTest
@testable import AudiobookifyKit

final class PipelineTests: XCTestCase {
    func testEverySampleBookIsSpokenWordForWordAsTheMacSpeaksIt() throws {
        for name in ["slovak-epub", "alice-epub", "slovak-notes-md", "ukazka-md", "slovak-classic-pdf"] {
            let fixture = Parity.book(name)
            let book = try Reader.read(VoiceReference.root.appendingPathComponent(fixture.source))
            let spoken = book.chapters.flatMap { Pipeline.chunks(for: $0, language: book.language).map(\.spoken) }
            let expected = fixture.chapters.flatMap { $0.chunks.map(\.spoken) }
            if name.hasSuffix("pdf") {
                let words = { (s: [String]) in s.joined(separator: " ").split(whereSeparator: \.isWhitespace) }
                XCTAssertEqual(words(spoken), words(expected), name)
            } else {
                XCTAssertEqual(spoken, expected, name)
            }
        }
    }

    func testABookWithNothingToReadIsAPlainError() throws {
        let md = FileManager.default.temporaryDirectory.appendingPathComponent("only-code.md")
        try "```\nprint(1)\n```\n".write(to: md, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try Reader.read(md)) { XCTAssertEqual($0 as? ReadingError, .noTextFound) }
    }

    func testAnUnsupportedFileIsAPlainError() throws {
        let other = FileManager.default.temporaryDirectory.appendingPathComponent("notes.docx")
        try Data("x".utf8).write(to: other)
        XCTAssertThrowsError(try Reader.read(other)) { XCTAssertEqual($0 as? ReadingError, .unsupportedFile) }
    }
}
