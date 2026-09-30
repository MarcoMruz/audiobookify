import AudiobookifyKit
import XCTest
@testable import Audiobookify

final class BackgroundPlanTests: XCTestCase {
    func testTheRunningBookIsNamedWithItsProgress() {
        XCTAssertEqual(BackgroundProgress.status(making: "Malý princ", fraction: 0.5, nextTitle: nil, waitingAfter: 2),
                       BackgroundStatus(title: "Making “Malý princ”", subtitle: "2 more waiting", completed: 500_000,
                                        paused: "Paused making “Malý princ”."))
    }

    func testABookNotYetReportingStartsAtNothing() {
        XCTAssertEqual(BackgroundProgress.status(making: "A", fraction: nil, nextTitle: nil, waitingAfter: 0)?.completed, 0)
    }

    func testBetweenBooksTheNextOneIsNamed() {
        XCTAssertEqual(BackgroundProgress.status(making: nil, fraction: nil, nextTitle: "B", waitingAfter: 1),
                       BackgroundStatus(title: "Making “B”", subtitle: "1 more waiting", completed: 0, paused: "Paused making “B”."))
    }

    func testNothingLeftEndsTheTask() {
        XCTAssertNil(BackgroundProgress.status(making: nil, fraction: nil, nextTitle: nil, waitingAfter: 0))
    }

    func testProgressStaysInRange() {
        XCTAssertEqual(BackgroundProgress.status(making: "A", fraction: 1.3, nextTitle: nil, waitingAfter: 0)?.completed, 1_000_000)
        XCTAssertEqual(BackgroundProgress.status(making: "A", fraction: -1, nextTitle: nil, waitingAfter: 0)?.completed, 0)
    }

    func testAFinishedBookIsAnnouncedOnlyWhenSheIsAway() {
        let done = ConversionQueue.State.done(URL(fileURLWithPath: "/lib/Malý princ"))
        XCTAssertEqual(NoticePlan.notice(after: done, title: "Malý princ", appActive: false),
                       .ready(title: "Malý princ", folder: "Malý princ"))
        XCTAssertNil(NoticePlan.notice(after: done, title: "Malý princ", appActive: true))
    }

    func testAFailureCarriesTheConvertersWords() {
        let failed = ConversionQueue.State.failed(message: "This book has no text.", suggestion: "Try another.")
        XCTAssertEqual(NoticePlan.notice(after: failed, title: "X", appActive: false),
                       .failed(title: "X", message: "This book has no text.", suggestion: "Try another."))
        XCTAssertNil(NoticePlan.notice(after: failed, title: "X", appActive: true))
    }

    func testAStopIsNeverAnnounced() {
        XCTAssertNil(NoticePlan.notice(after: .stopped, title: "X", appActive: false))
    }

    func testNoticeWords() {
        let ready = Notice.ready(title: "M", folder: "M")
        XCTAssertEqual([ready.heading, ready.body], ["“M” is ready.", "Tap to listen."])
        let paused = Notice.paused(title: "M")
        XCTAssertEqual([paused.heading, paused.body], ["Paused making “M”.", "Open Audiobookify to carry on."])
        XCTAssertEqual(Notice.failed(title: "M", message: "No text.", suggestion: "Try another.").heading, "Couldn't make “M”.")
    }

    func testEveryReportMovesTheBar() {
        // iOS ends a task whose progress stands still; a long book moves 0.07 % a report.
        let before = BackgroundProgress.status(making: "A", fraction: 0.0696, nextTitle: nil, waitingAfter: 0)?.completed
        let after = BackgroundProgress.status(making: "A", fraction: 0.0704, nextTitle: nil, waitingAfter: 0)?.completed
        XCTAssertNotEqual(before, after)
        XCTAssertNotEqual(BackgroundProgress.status(making: "A", fraction: 0.06960, nextTitle: nil, waitingAfter: 0)?.completed,
                          BackgroundProgress.status(making: "A", fraction: 0.06961, nextTitle: nil, waitingAfter: 0)?.completed)
    }
}
