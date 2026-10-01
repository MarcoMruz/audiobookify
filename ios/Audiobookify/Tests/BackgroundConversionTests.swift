import XCTest
@testable import Audiobookify

@MainActor
final class BackgroundConversionTests: XCTestCase {
    private let a = BackgroundStatus(title: "Making “A”", subtitle: "1 more waiting", completed: 0, paused: "Paused making “A”.")
    private let a2 = BackgroundStatus(title: "Making “A”", subtitle: "1 more waiting", completed: 400)
    private let b = BackgroundStatus(title: "Making “B”", subtitle: "", completed: 100)

    func testOneTaskForTheWholeBatch() {
        let scheduler = FakeScheduler()
        let background = BackgroundConversion(scheduler: scheduler, onExpired: {}, clock: { 0 })
        background.update(a, appActive: true, lastSucceeded: false)
        background.update(a2, appActive: true, lastSucceeded: false)
        XCTAssertEqual(scheduler.starts, ["Making “A”"])
        XCTAssertEqual(scheduler.handles[0].progress.completedUnitCount, 400)
        XCTAssertEqual(scheduler.handles[0].progress.totalUnitCount, BackgroundStatus.total)
    }

    func testTheNextBookKeepsTheSameTask() {
        let scheduler = FakeScheduler()
        // A still clock: the bar's own between-report movement is tested on its own.
        let background = BackgroundConversion(scheduler: scheduler, onExpired: {}, clock: { 0 })
        background.update(a, appActive: true, lastSucceeded: false)
        background.update(b, appActive: false, lastSucceeded: true)
        XCTAssertEqual(scheduler.starts.count, 1)
        XCTAssertEqual(scheduler.handles[0].shown.last, "Making “B”")
        XCTAssertEqual(scheduler.handles[0].progress.completedUnitCount, 100)
    }

    func testNothingLeftEndsTheTaskWithTheLastResult() {
        let scheduler = FakeScheduler()
        let background = BackgroundConversion(scheduler: scheduler, onExpired: {})
        background.update(a, appActive: true, lastSucceeded: false)
        background.update(nil, appActive: false, lastSucceeded: true)
        XCTAssertEqual(scheduler.handles[0].completed, true)
    }

    func testNoTaskCanStartFromTheBackground() {
        let scheduler = FakeScheduler()
        let background = BackgroundConversion(scheduler: scheduler, onExpired: {})
        background.update(a, appActive: false, lastSucceeded: false)
        XCTAssertEqual(scheduler.starts, [])
    }

    func testExpiryPausesAndTheNextVisitStartsAgain() {
        let scheduler = FakeScheduler()
        var expired = 0
        let background = BackgroundConversion(scheduler: scheduler, onExpired: { expired += 1 })
        background.update(a, appActive: true, lastSucceeded: false)
        scheduler.handles[0].onExpire?()
        XCTAssertEqual(expired, 1)
        XCTAssertEqual(scheduler.handles[0].completed, true, "a pause is not a failure")
        XCTAssertEqual(scheduler.handles[0].shown.last, "Paused making “A”.")
        background.update(a, appActive: false, lastSucceeded: false)
        XCTAssertEqual(scheduler.starts.count, 1, "not from the background")
        background.update(a, appActive: true, lastSucceeded: false)
        XCTAssertEqual(scheduler.starts.count, 2)
    }

    func testEveryTaskHasTheSameNameSoIOSKeepsOneEntry() {
        // Seen on the phone: a fresh name per task left a stack of "Task failed" entries for one book.
        let scheduler = FakeScheduler()
        let background = BackgroundConversion(scheduler: scheduler, onExpired: {})
        background.update(a, appActive: true, lastSucceeded: false)
        scheduler.handles[0].onExpire?()
        background.update(a, appActive: true, lastSucceeded: false)
        XCTAssertEqual(scheduler.ids.count, 2)
        XCTAssertEqual(Set(scheduler.ids).count, 1)
        XCTAssertTrue(scheduler.ids[0].hasPrefix(BackgroundConversion.prefix), "a name iOS was told to allow")
    }

    func testARefusedStartWaitsForTheNextVisit() {
        let scheduler = FakeScheduler()
        scheduler.refuses = true
        let background = BackgroundConversion(scheduler: scheduler, onExpired: {})
        background.update(a, appActive: true, lastSucceeded: false)
        scheduler.refuses = false
        background.update(a2, appActive: true, lastSucceeded: false)
        XCTAssertEqual(scheduler.starts.count, 0, "not on every progress report")
        background.retry()
        background.update(a2, appActive: true, lastSucceeded: false)
        XCTAssertEqual(scheduler.starts.count, 1)
    }

    func testExpiryCompletesTheTaskEvenWhenOnlyWeHeldIt() {
        let scheduler = FakeScheduler()
        scheduler.holdsHandles = false
        var order: [String] = []
        let background = BackgroundConversion(scheduler: scheduler, onExpired: { order.append("expired") })
        background.update(a, appActive: true, lastSucceeded: false)
        let expire = scheduler.loose[0]()?.onExpire
        expire?()
        XCTAssertEqual(scheduler.completions, [true], "iOS is told the task is over")
        XCTAssertEqual(order, ["expired"])
    }

    func testATaskOnItsWayIsNotAskedForTwice() {
        let scheduler = FakeScheduler()
        scheduler.launchesLater = true
        let background = BackgroundConversion(scheduler: scheduler, onExpired: {})
        background.update(a, appActive: true, lastSucceeded: false)
        background.update(a2, appActive: true, lastSucceeded: false)
        XCTAssertEqual(scheduler.starts.count, 1)
        scheduler.launch()
        background.update(b, appActive: true, lastSucceeded: false)
        XCTAssertEqual(scheduler.handles[0].shown.last, "Making “B”")
    }

    func testTheBarKeepsMovingBetweenReports() {
        let scheduler = FakeScheduler()
        var now = 0.0
        let background = BackgroundConversion(scheduler: scheduler, onExpired: {}, clock: { now })
        background.update(BackgroundStatus(title: "A", subtitle: "", completed: 1_000), appActive: true, lastSucceeded: false)
        now = 30
        background.update(BackgroundStatus(title: "A", subtitle: "", completed: 1_300), appActive: false, lastSucceeded: false)
        now = 40
        background.tick()
        XCTAssertEqual(scheduler.handles[0].progress.completedUnitCount, 1_400)
    }
}
