import XCTest
@testable import AudiobookifyKit

final class HTMLTextTests: XCTestCase {
    private func data(_ value: JSONValue) -> Data {
        if let s = value.string { return Data(s.utf8) }
        return Data(base64Encoded: value.object!["base64"]!.string!)!
    }

    func testEveryDocumentReadsAsLxmlReadsIt() {
        for (i, c) in Parity.cases("document_text").enumerated() {
            let strip = c.kwargs["strip_code"]?.bool ?? (c.args.count > 1 ? c.args[1].bool ?? false : false)
            let got = HTMLText.documentText(data(c.args[0]), stripCode: strip)
            let want = c.out!.array!
            XCTAssertEqual(got.text, want[0].string, "case \(i) text")
            XCTAssertEqual(got.heading, want[1].string, "case \(i) heading")
        }
    }

    /// lxml.html reads unclosed tags and HTML entities without complaint.
    func testSloppyHTMLReadsAsLxmlDoes() {
        let sloppy = Data("<html><body><p>First line&nbsp;here<p>Second <b>line</body>".utf8)
        XCTAssertEqual(HTMLText.documentText(sloppy).text, "First line\u{00A0}here\n\nSecond line")
    }

    func testTextAfterAStrippedTagIsKept() {
        let html = Data("<html><body><p>Before <script>x()</script>after. <nav>skip</nav>And more.</p></body></html>".utf8)
        let text = HTMLText.documentText(html).text
        XCTAssertTrue(text.contains("after.") && text.contains("And more."))
        XCTAssertFalse(text.contains("x()") || text.contains("skip"))
    }

    func testAnUndeclaredDocumentIsReadAsUTF8() {
        let html = Data("<html><body><p>Prvý odsek, ľudia a vôľa.</p></body></html>".utf8)
        XCTAssertEqual(HTMLText.documentText(html).text, "Prvý odsek, ľudia a vôľa.")
    }
}
