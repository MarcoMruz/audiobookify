import XCTest
@testable import Audiobookify

/// iOS ends a background task whose progress stands still for about 30 s, and in the
/// background one chunk of speech can take that long.
final class ProgressNudgeTests: XCTestCase {
    func testBetweenReportsTheBarMovesAtTheRateSoFar() {
        var nudge = ProgressNudge()
        nudge.report(1_000, at: 0)
        nudge.report(1_300, at: 30)
        XCTAssertEqual(nudge.shown(at: 45), 1_450, "10 units a second, 15 seconds on")
    }

    func testItNeverRunsFarAheadOfTheLastReport() {
        var nudge = ProgressNudge()
        nudge.report(1_000, at: 0)
        nudge.report(1_300, at: 30)
        XCTAssertEqual(nudge.shown(at: 600), 1_900, "at most two steps past the last report")
    }

    func testItNeverGoesBack() {
        var nudge = ProgressNudge()
        nudge.report(1_000, at: 0)
        nudge.report(1_300, at: 30)
        _ = nudge.shown(at: 50)
        nudge.report(1_400, at: 55)
        XCTAssertGreaterThanOrEqual(nudge.shown(at: 55), 1_500, "what was shown stays")
    }

    func testWithOneReportItShowsThatReport() {
        var nudge = ProgressNudge()
        nudge.report(1_000, at: 0)
        XCTAssertEqual(nudge.shown(at: 20), 1_000)
    }

    func testANewBookStartsAgainFromItsOwnReports() {
        var nudge = ProgressNudge()
        nudge.report(900_000, at: 0)
        nudge.report(950_000, at: 30)
        nudge.report(0, at: 40)
        XCTAssertEqual(nudge.shown(at: 45), 0)
    }
}
