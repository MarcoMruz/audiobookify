import XCTest
@testable import AudiobookifyKit

final class NarrativeLineTests: XCTestCase {
    func testFurnitureIsStrippedAsPythonStripsIt() {
        for (i, c) in Parity.cases("strip_non_narrative").enumerated() {
            XCTAssertEqual(Narrative.stripNonNarrative(c.args[0].string!), c.out?.string, "case \(i)")
        }
    }

    func testRepeatedTitlesAreDroppedAsPythonDropsThem() {
        for (i, c) in Parity.cases("drop_repeated_title").enumerated() {
            XCTAssertEqual(Narrative.dropRepeatedTitle(c.args[0].string!, c.args[1].string!), c.out?.string, "case \(i)")
        }
    }

    func testRunningLinesAreDroppedAsPythonDropsThem() {
        for (i, c) in Parity.cases("drop_running_lines").enumerated() {
            XCTAssertEqual(Narrative.dropRunningLines(c.args[0].strings!), c.out?.strings, "case \(i)")
        }
    }

    func testContentsChaptersAreRecognisedAsPythonRecognisesThem() {
        for (i, c) in Parity.cases("is_contents_chapter").enumerated() {
            XCTAssertEqual(Narrative.isContentsChapter(title: c.args[0].string!, text: c.args[1].string!),
                           c.out?.bool, "case \(i)")
        }
    }

    func testChaptersAreCleanedAsPythonCleansThem() {
        for (i, c) in Parity.cases("clean_chapters").enumerated() {
            XCTAssertEqual(Narrative.cleanChapters(Parity.chapters(c.args[0])), Parity.chapters(c.out), "case \(i)")
        }
    }
}
