import XCTest
@testable import AudiobookifyKit

final class GenreTests: XCTestCase {
    func testTheShelfIsNamedAsPythonNamesIt() {
        let cases = Parity.cases("genre_from_subjects")
        XCTAssertGreaterThanOrEqual(cases.count, 5)
        for (i, c) in cases.enumerated() {
            XCTAssertEqual(Genre.fromSubjects(c.args[0].strings ?? []), c.out?.string, "case \(i)")
        }
    }
}
