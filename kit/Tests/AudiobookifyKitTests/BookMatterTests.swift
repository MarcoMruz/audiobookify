import XCTest
@testable import AudiobookifyKit

final class BookMatterTests: XCTestCase {
    func testContentsPagesAreRecognisedAsPythonRecognisesThem() {
        for (i, c) in Parity.cases("is_contents_page").enumerated() {
            let unnumbered = c.kwargs["allow_unnumbered"]?.bool ?? (c.args.count > 1 ? c.args[1].bool! : false)
            XCTAssertEqual(BookMatter.isContentsPage(c.args[0].string!, allowUnnumbered: unnumbered),
                           c.out?.bool, "case \(i)")
        }
    }

    func testBookMatterIsFoundAsPythonFindsIt() {
        for (i, c) in Parity.cases("book_matter").enumerated() {
            XCTAssertEqual(BookMatter.matter(c.args[0].strings!), c.out?.array?.compactMap(\.bool), "case \(i)")
        }
    }
}
