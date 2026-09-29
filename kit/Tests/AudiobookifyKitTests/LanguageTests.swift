import XCTest
@testable import AudiobookifyKit

final class LanguageTests: XCTestCase {
    func testCodesMatchPython() {
        for (i, c) in Parity.cases("normalise_code").enumerated() {
            XCTAssertEqual(Language.normaliseCode(c.args.first?.string), c.out?.string, "case \(i)")
        }
    }

    func testDetectionMatchesPython() {
        for (i, c) in Parity.cases("detect_language").enumerated() {
            XCTAssertEqual(Language.detect(c.args[0].string!), c.out?.string, "case \(i)")
        }
    }

    func testResolutionMatchesPython() {
        for (i, c) in Parity.cases("resolve_language").enumerated() {
            let declared = c.args[0].string
            let sample = c.args.count > 1 ? c.args[1].string ?? "" : c.kwargs["sample"]?.string ?? ""
            let override = c.kwargs["override"]?.string ?? (c.args.count > 2 ? c.args[2].string : nil)
            XCTAssertEqual(Language.resolve(declared: declared, sample: sample, override: override),
                           c.out?.string, "case \(i)")
        }
    }

    func testEveryWholeBookIsDetectedAsPythonDid() {
        for name in ["slovak-epub", "alice-epub", "slovak-notes-md", "ukazka-md", "slovak-classic-pdf"] {
            let book = Parity.book(name)
            let sample = book.chapters.prefix(3).map { String($0.text.prefix(2000)) }.joined(separator: "\n")
            XCTAssertEqual(Language.detect(sample), book.language, name)
        }
    }
}
