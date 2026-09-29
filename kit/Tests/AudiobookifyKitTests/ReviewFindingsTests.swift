import XCTest
import ZIPFoundation
@testable import AudiobookifyKit

/// Inputs the final review found losing text or diverging from Python.
final class ReviewFindingsTests: XCTestCase {
    private let paragraph = String(repeating: "Toto je dlhý odsek obyčajnej prózy, ktorý prejde všetkými filtrami. ", count: 3)

    private func markdown(_ text: String) throws -> Book {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathExtension("md")
        try Data(text.utf8).write(to: url)
        return try Markdown.read(url)
    }

    private func epub(_ chapters: [Data], damage: Int? = nil) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".epub")
        let archive = try Archive(url: url, accessMode: .create)
        func add(_ path: String, _ data: Data) throws {
            try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(data.count),
                                 compressionMethod: .deflate) { position, size in
                data.subdata(in: Int(position)..<Int(position) + size)
            }
        }
        try add("META-INF/container.xml", Data("""
        <?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
        <rootfiles><rootfile full-path="OEBPS/content.opf"/></rootfiles></container>
        """.utf8))
        let items = chapters.indices.map { "<item id=\"c\($0)\" href=\"c\($0).xhtml\" media-type=\"application/xhtml+xml\"/>" }
        let spine = chapters.indices.map { "<itemref idref=\"c\($0)\"/>" }
        try add("OEBPS/content.opf", Data("""
        <?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0">
        <metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>T</dc:title><dc:language>sk</dc:language></metadata>
        <manifest>\(items.joined())</manifest><spine>\(spine.joined())</spine></package>
        """.utf8))
        for (index, body) in chapters.enumerated() { try add("OEBPS/c\(index).xhtml", body) }
        if let damage {
            var bytes = try Data(contentsOf: url)
            let marker = bytes.range(of: Data("OEBPS/c\(damage).xhtml".utf8))!.upperBound
            for offset in (marker + 8)..<(marker + 48) { bytes[offset] ^= 0xFF }
            try bytes.write(to: url)
        }
        return url
    }

    private func page(_ body: String) -> Data {
        Data("<?xml version=\"1.0\" encoding=\"utf-8\"?><html><body>\(body)</body></html>".utf8)
    }

    // Critical 1
    func testAStrayClosingDivInMarkdownDoesNotDropTheRestOfTheBook() throws {
        let book = try markdown("# A\n\n\(paragraph)\n\n</div>\n\n# B\n\n\(paragraph)\n")
        XCTAssertEqual(book.chapters.last?.title, "B")
    }

    // Important 2
    func testANulByteDoesNotCutOffTheRestOfAMarkdownFile() throws {
        let book = try markdown("# One\n\nPred nulou \u{0}a po nej \(paragraph)\n\n# Two\n\n\(paragraph)\n")
        XCTAssertEqual(book.chapters.map(\.title), ["One", "Two"])
        XCTAssertTrue(book.chapters[0].text.contains("a po nej"))
    }

    // Important 3
    func testAUTF16DocumentIsRead() {
        var raw = Data([0xFF, 0xFE])
        raw.append("<html><body><p>Prvý odsek, ľudia a vôľa.</p></body></html>".data(using: .utf16LittleEndian)!)
        XCTAssertEqual(HTMLText.documentText(raw).text, "Prvý odsek, ľudia a vôľa.")
    }

    // Important 4
    func testADamagedChapterIsAPlainErrorNotASilentGap() throws {
        let url = try epub([page("<p>\(paragraph)</p>"), page("<p>\(paragraph) druhý</p>")], damage: 1)
        XCTAssertThrowsError(try EPUB.read(url)) { XCTAssertEqual($0 as? ReadingError, .unreadableFile) }
    }

    // Important 5
    func testDecomposedTextReadsAsItsComposedForm() throws {
        let nfd = "# Prvá\n\nĽudia v dedine, atď. Vôľa bola veľká. \(paragraph)\n\n# Druhá\n\n\(paragraph)\n"
            .decomposedStringWithCanonicalMapping
        let book = try markdown(nfd)
        XCTAssertEqual(Array(book.chapters[0].title.unicodeScalars), Array("Prvá".unicodeScalars))
        XCTAssertEqual(Array(book.chapters[0].text.unicodeScalars),
                       Array(book.chapters[0].text.precomposedStringWithCanonicalMapping.unicodeScalars))
        let html = HTMLText.documentText(Data("<html><body><p>Ľudia, atď.</p></body></html>"
            .decomposedStringWithCanonicalMapping.utf8)).text
        XCTAssertEqual(Array(html.unicodeScalars), Array("Ľudia, atď.".unicodeScalars))
    }

    // Important 6
    func testOneHugeParagraphWithNoSentenceEndChunksQuickly() {
        let wall = String(repeating: "slovo bez konca vety ", count: 28_000)
        let started = Date()
        _ = Chunking.chunkText(wall, language: "sk")
        XCTAssertLessThan(Date().timeIntervalSince(started), 2)
    }

    func testThousandsOfInitialsChunkQuickly() {
        let initials = String(repeating: "A. ", count: 5_000) + "Koniec."
        let started = Date()
        _ = Chunking.splitSentences(initials, language: "sk")
        XCTAssertLessThan(Date().timeIntervalSince(started), 1)
    }

    // Important 7
    func testTextNestedVeryDeepIsReadToTheEnd() {
        let body = (0..<400).map { "<font size=2>Riadok \($0).<br>" }.joined()
        XCTAssertTrue(HTMLText.documentText(Data("<html><body>\(body)</body></html>".utf8)).text.contains("Riadok 399."))
    }

    // Important 8
    func testAnEPUBWhoseEverySectionIsFurnitureIsAPlainError() throws {
        let url = try epub([page("<p>© 2026 Vydavateľstvo. Všetky práva vyhradené.</p><p>ISBN 978-80-000-0000-0</p>")])
        XCTAssertThrowsError(try EPUB.read(url)) { XCTAssertEqual($0 as? ReadingError, .noTextFound) }
    }

    func testAnEmptyChapterFileIsSkipped() throws {
        let url = try epub([Data(), page("<p>\(String(repeating: paragraph, count: 3))</p>")])
        XCTAssertEqual(try EPUB.read(url).chapters.count, 1)
    }

    func testAnHTMLCommentBetweenMarkdownChaptersIsSkipped() throws {
        let book = try markdown("# One\n\n\(paragraph)\n\n<!-- poznámka -->\n\n# Two\n\n\(paragraph)\n")
        XCTAssertEqual(book.chapters.map(\.title), ["One", "Two"])
    }
}
