import XCTest
@testable import AudiobookifyKit

final class PlaybackRateTests: XCTestCase {
    func testTheSpeedChipGoesRoundItsSteps() {
        XCTAssertEqual(PlaybackRate.next(after: 1), 1.25)
        XCTAssertEqual(PlaybackRate.next(after: 1.25), 1.5)
        XCTAssertEqual(PlaybackRate.next(after: 1.5), 0.75)
        XCTAssertEqual(PlaybackRate.next(after: 0.75), 1)
        XCTAssertEqual(PlaybackRate.next(after: 1.1), 1, "an odd rate starts the round again")
        XCTAssertEqual(PlaybackRate.label(1), "1×")
        XCTAssertEqual(PlaybackRate.label(1.25), "1.25×")
        XCTAssertEqual(PlaybackRate.label(0.75), "0.75×")
    }

    func testAMenuListsTheSpeedsSlowestFirst() {
        XCTAssertEqual(PlaybackRate.slowestFirst, [0.75, 1, 1.25, 1.5])
    }

    func testASkipStaysInsideTheChapter() {
        XCTAssertEqual(Skip.target(elapsed: 40, by: -15, length: 600), 25)
        XCTAssertEqual(Skip.target(elapsed: 5, by: -15, length: 600), 0)
        XCTAssertEqual(Skip.target(elapsed: 590, by: 15, length: 600), 600)
        XCTAssertEqual(Skip.target(elapsed: 40, by: 15, length: 0), 55, "length not known yet: the skip still happens")
    }
}
