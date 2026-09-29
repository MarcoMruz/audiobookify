import PDFKit
import XCTest
@testable import AudiobookifyKit

final class PDFTests: XCTestCase {
    func testScannedDetectionMatchesPython() {
        for (i, c) in Parity.cases("analyse_pages").enumerated() {
            let got = PDF.analysePages(c.args[0].strings!, threshold: c.kwargs["threshold"]?.int ?? 100)
            let want = c.out!.object!
            XCTAssertEqual(got.isScanned, want["is_scanned"]?.bool, "case \(i)")
            XCTAssertEqual(got.totalCharacters, want["total_characters"]?.int, "case \(i)")
        }
    }

    /// Given the same page texts pypdf produced, the book rules must build
    /// exactly the chapters Python built.
    func testFromPypdfsPagesTheChaptersMatchPython() throws {
        let fixture = Parity.book("slovak-classic-pdf")
        let url = VoiceReference.root.appendingPathComponent(fixture.source)
        let outline = PDF.outline(of: try XCTUnwrap(PDFDocument(url: url)))
        let book = try PDF.book(fromPages: try XCTUnwrap(fixture.pages), outline: outline,
                                metadata: (fixture.title, fixture.author, nil))
        XCTAssertEqual(book.chapters.map(\.title), fixture.chapters.map(\.title))
        XCTAssertEqual(book.chapters.map(\.text), fixture.chapters.map(\.text))
    }

    /// The two extractors lay a page out differently -- pypdf puts the folio
    /// after the running header, PDFKit at the foot, and pypdf writes "V ."
    /// where the page has "V." -- so the words are compared as a set, with
    /// that space before punctuation closed up. Missing or extra words still fail.
    func testPDFKitFindsTheSameWordsAsPypdf() throws {
        let fixture = Parity.book("slovak-classic-pdf")
        let document = try XCTUnwrap(PDFDocument(url: VoiceReference.root.appendingPathComponent(fixture.source)))
        let closeUp = try NSRegularExpression(pattern: "\\s+([.,;:!?])")
        func words(_ text: String) -> [String] {
            closeUp.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "$1")
                .split(whereSeparator: \.isWhitespace).map(String.init).sorted()
        }
        for (index, pypdf) in (fixture.pages ?? []).enumerated() {
            XCTAssertEqual(words(document.page(at: index)?.string ?? ""), words(pypdf), "page \(index + 1)")
        }
    }

    func testTheWholeClassicPDFReadsToTheSameChapters() throws {
        let fixture = Parity.book("slovak-classic-pdf")
        let book = try PDF.read(VoiceReference.root.appendingPathComponent(fixture.source))
        XCTAssertEqual(book.chapters.map(\.title), fixture.chapters.map(\.title))
        XCTAssertEqual(book.language, fixture.language)
    }
}
