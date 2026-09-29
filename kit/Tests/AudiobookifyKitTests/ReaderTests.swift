import XCTest
@testable import AudiobookifyKit

final class ReaderTests: XCTestCase {
    func testAFileOfTheWrongKindSaysSo() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("notes.docx")
        try Data("x".utf8).write(to: file)
        XCTAssertThrowsError(try Reader.read(file)) { XCTAssertEqual($0 as? ReadingError, .unsupportedFile) }
        XCTAssertEqual(ReadingError.unsupportedFile.message, "This kind of file can't be turned into an audiobook.")
        XCTAssertEqual(ReadingError.unsupportedFile.suggestion, "Use a file ending in .epub, .pdf or .md.")
    }

    func testARequestCanCarryTheCopyItWasReadFrom() {
        let copy = URL(fileURLWithPath: "/tmp/Inbox/x/Kniha.epub")
        let request = ConversionRequest(book: Book(title: "K", author: "A", chapters: []), chapters: nil, language: nil,
                                        speed: .normal, singleFile: false, source: copy)
        XCTAssertEqual(request.source, copy)
        XCTAssertNil(ConversionRequest(book: request.book, chapters: nil, language: nil, speed: .normal, singleFile: false).source)
    }
}

