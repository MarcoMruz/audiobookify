import XCTest
@testable import AudiobookifyKit

final class BookTests: XCTestCase {
    func testWhitespaceMatchesPython() {
        for (i, c) in Parity.cases("normalise_whitespace").enumerated() {
            XCTAssertEqual(BookText.normaliseWhitespace(c.args[0].string!), c.out?.string, "case \(i)")
        }
    }

    func testDecomposedTextNormalisesLikePython() {
        // Python leaves NFD alone; so must Swift. String equality in Swift
        // ignores normalisation, so compare the scalars.
        let nfd = "Bo\u{0302}l\u{030C} v srdci"
        XCTAssertEqual(Array(BookText.normaliseWhitespace(nfd).unicodeScalars), Array(nfd.unicodeScalars))
    }

    func testInventedTitlesMatchPython() {
        for (i, c) in Parity.cases("localise_titles").enumerated() {
            let got = BookText.localiseTitles(Parity.chapters(c.args[0]), language: c.args[1].string!)
            XCTAssertEqual(got, Parity.chapters(c.out), "case \(i)")
        }
    }

    func testChapterSelectionMatchesPython() {
        for (i, c) in Parity.cases("select_chapters").enumerated() {
            let chosen = c.args[1].array?.compactMap(\.int)
            let got = try? BookText.selectChapters(Parity.chapters(c.args[0]), chosen: chosen)
            if c.raises != nil { XCTAssertNil(got, "case \(i) should raise") }
            else { XCTAssertEqual(got, Parity.chapters(c.out), "case \(i)") }
        }
    }
}
