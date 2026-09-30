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
        XCTAssertEqual(nudge.shown(at: 90), 1_900, "two steps past the last report, one minute on")
        XCTAssertLessThan(nudge.shown(at: 600), 1_900 + 12_000, "then only a creep")
    }

    func testItNeverGoesBack() {
        var nudge = ProgressNudge()
        nudge.report(1_000, at: 0)
        nudge.report(1_300, at: 30)
        _ = nudge.shown(at: 50)
        nudge.report(1_400, at: 55)
        XCTAssertGreaterThanOrEqual(nudge.shown(at: 55), 1_500, "what was shown stays")
    }

    func testANewBookStartsAgainFromItsOwnReports() {
        var nudge = ProgressNudge()
        nudge.report(900_000, at: 0)
        nudge.report(950_000, at: 30)
        nudge.report(0, at: 40)
        XCTAssertLessThan(nudge.shown(at: 45), 1_000, "from nothing, not from the last book's end")
    }

    func testAResumedBooksJumpIsNotTakenForSpeed() {
        // Seen on the phone: 0 %, then straight to the checkpoint's 19 %, pushed the bar to 58 %,
        // where it stood still until iOS ended the task.
        var nudge = ProgressNudge()
        nudge.report(0, at: 0)
        nudge.report(190_000, at: 0.3)
        XCTAssertLessThan(nudge.shown(at: 10), 190_500, "a creep, not the jump's speed")
        nudge.report(190_700, at: 5)
        XCTAssertEqual(nudge.shown(at: 10), 191_444, "moves at the speed seen since the jump")
    }

    func testASlowChunkStillMovesTheBarPastTheTwoStepCap() {
        // Seen on the phone, warm and in the background: 55 s between reports, and iOS ended
        // the task after the bar had stood still at the two-step cap for 44 s.
        var nudge = ProgressNudge()
        nudge.report(1_000, at: 0)
        nudge.report(1_300, at: 30)
        let capped = nudge.shown(at: 90)
        XCTAssertGreaterThan(nudge.shown(at: 95), capped, "still creeping five seconds later")
    }

    func testBeforeASpeedIsKnownTheBarStillCreeps() {
        var nudge = ProgressNudge()
        nudge.report(1_000, at: 0)
        XCTAssertGreaterThan(nudge.shown(at: 20), 1_000)
    }
}
