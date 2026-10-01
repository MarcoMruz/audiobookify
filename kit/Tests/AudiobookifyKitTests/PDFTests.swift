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

    func testChaptersAreChosenFromTheBookmarksAsPythonChoosesThem() {
        func mark(_ value: JSONValue) -> PDF.Bookmark {
            let o: [String: JSONValue] = value.object ?? [:]
            let children: [PDF.Bookmark] = (o["children"]?.array ?? []).map(mark)
            let page: Int = o["page"]?.int ?? 0
            let title: String = o["title"]?.string ?? ""
            let at: Double = o["at"]?.number ?? 0
            return PDF.Bookmark(page: page, title: title, children: children, at: at)
        }
        for (i, c) in Parity.cases("chapter_starts").enumerated() {
            let pageCount = c.kwargs["page_count"]?.int ?? c.args[1].int ?? 0
            let got = PDF.chapterStarts((c.args[0].array ?? []).map(mark), pageCount: pageCount)
            let want = (c.out?.array ?? []).compactMap(\.array)
            XCTAssertEqual(got.map(\.page), want.map { $0[0].int ?? -1 }, "case \(i)")
            XCTAssertEqual(got.map(\.title), want.map { $0[1].string ?? "" }, "case \(i)")
            XCTAssertEqual(got.map(\.at), want.map { $0[2].number ?? -1 }, "case \(i)")
        }
    }

    func testChaptersAreCutWherePythonCutsThem() {
        for (i, c) in Parity.cases("_split_at").enumerated() {
            let starts = (c.args[1].array ?? []).compactMap(\.array).map { start in
                (page: start[0].int ?? 0, title: start[1].string ?? "", at: start.count > 2 ? start[2].number ?? 0 : 0)
            }
            let got = PDF.splitAt(c.args[0].strings ?? [], starts)
            let want = Parity.chapters(c.out)
            XCTAssertEqual(got.map(\.title), want.map(\.title), "case \(i)")
            XCTAssertEqual(got.map(\.text), want.map(\.text), "case \(i)")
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
