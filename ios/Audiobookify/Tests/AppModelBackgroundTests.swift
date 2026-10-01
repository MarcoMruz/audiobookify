import AudiobookifyKit
import XCTest
@testable import Audiobookify

@MainActor
final class AppModelBackgroundTests: XCTestCase {
    let markdown = AppModelBookTests.fixtures.appendingPathComponent("ukazka.md")

    private let catchUp = FakeCatchUp()

    private func model() -> (AppModel, FakeScheduler, FakeCentre, Recorder) {
        let installer = FakeInstaller(); installer.installed = ["sk", "en"]
        let recorder = Recorder(); recorder.hold = true
        let scheduler = FakeScheduler(), centre = FakeCentre()
        let model = AppModel(paths: .temporary(), installer: installer, run: recorder.run,
                             scheduler: scheduler, noticeCentre: centre, catchUp: catchUp,
                             defaults: UserDefaults(suiteName: UUID().uuidString)!)
        model.isActive = true
        return (model, scheduler, centre, recorder)
    }

    private func settle() async { for _ in 0..<30 { await Task.yield() } }

    func testMakingAsksOnceAndStartsTheBackgroundTask() async {
        let (model, scheduler, centre, _) = model()
        await model.open(markdown); await model.make(); await settle()
        XCTAssertEqual(centre.asked, 1)
        XCTAssertEqual(scheduler.starts.count, 1)
        XCTAssertTrue(scheduler.starts[0].hasPrefix("Making “"))
    }

    func testAwayFromTheAppAFinishedBookIsAnnounced() async {
        let (model, scheduler, centre, recorder) = model()
        await model.open(markdown); await model.make(); await settle()
        model.isActive = false
        recorder.release(); await settle()
        XCTAssertEqual(centre.posted.count, 1)
        if case .ready = centre.posted.first {} else { XCTFail("a ready notice") }
        XCTAssertEqual(scheduler.handles.first?.completed, true, "the task ends with the batch")
    }

    func testInTheAppNothingIsAnnounced() async {
        let (model, _, centre, recorder) = model()
        await model.open(markdown); await model.make(); await settle()
        recorder.release(); await settle()
        XCTAssertEqual(centre.posted, [])
    }

    func testExpiryPausesTheBookAndSaysSo() async {
        let (model, scheduler, centre, _) = model()
        await model.open(markdown); await model.make(); await settle()
        model.isActive = false
        scheduler.handles[0].onExpire?(); await settle()
        XCTAssertTrue(model.queue.isPaused)
        XCTAssertEqual(model.queue.waiting.count, 1)
        if case .paused = centre.posted.last {} else { XCTFail("a paused notice") }
        model.isActive = true
        model.becameActive(); await settle()
        XCTAssertFalse(model.queue.isPaused)
        XCTAssertEqual(scheduler.starts.count, 2)
        XCTAssertEqual(centre.clearedPaused, 1, "the paused notice goes once it is making again")
    }

    func testThePausedNoticeGoesOutAtOnce() async {
        let (model, scheduler, centre, _) = model()
        await model.open(markdown); await model.make(); await settle()
        model.isActive = false
        scheduler.handles[0].onExpire?()
        XCTAssertEqual(centre.posted.count, 1, "before iOS suspends the app")
        if case .paused = centre.posted.first {} else { XCTFail("a paused notice") }
        await settle()
        XCTAssertEqual(centre.posted.count, 1, "and only once")
    }

    func testExpiryWhileSheIsInTheAppCarriesOn() async {
        let (model, scheduler, centre, recorder) = model()
        await model.open(markdown); await model.make(); await settle()
        scheduler.handles[0].onExpire?(); await settle()
        XCTAssertFalse(model.queue.isPaused)
        XCTAssertEqual(recorder.requests.count, 1, "the book is not interrupted")
        XCTAssertEqual(scheduler.starts.count, 2, "a new task carries it on")
        XCTAssertEqual(centre.posted, [])
    }

    func testTappingAFailedNoticeExplainsIt() async {
        let (model, _, _, _) = model()
        await model.openFromNotice(.failed(title: "M", message: "No text.", suggestion: "Try another."))
        XCTAssertEqual(model.explanation?.message, "“M” couldn't be made")
    }

    func testTappingAPausedNoticeExplainsTheBookBeingMadeAgain() async {
        let (model, _, _, _) = model()
        await model.open(markdown); await model.make(); await settle()
        let title = model.queue.jobs[0].title
        await model.openFromNotice(.paused(title: title))
        XCTAssertEqual(model.explanation?.message, Wording.makingAgain(title))
    }

    // Away from the app, iOS can hand out time later: on the charger first, on battery too.

    private func pausedAway() async -> (AppModel, FakeScheduler, Recorder) {
        let (model, scheduler, _, recorder) = model()
        await model.open(markdown); await model.make(); await settle()
        model.isActive = false
        scheduler.handles[0].onExpire?(); await settle()
        // The pause released the run; the next run is held again, like a long book.
        recorder.hold = true
        return (model, scheduler, recorder)
    }

    func testAPausedBookAsksIOSForTimeToCarryOn() async {
        let (model, _, _) = await pausedAway()
        XCTAssertTrue(model.queue.isPaused)
        XCTAssertEqual(catchUp.asks, 1)
    }

    func testGivenTimeAPausedBookCarriesOn() async {
        let (model, _, recorder) = await pausedAway()
        model.caughtUp(FakeCatchUpTask()); await settle()
        XCTAssertFalse(model.queue.isPaused)
        XCTAssertEqual(recorder.requests.count, 2, "the book is spoken again from where it stopped")
        XCTAssertEqual(catchUp.cancels, 1, "the other request is no longer needed")
    }

    func testWhenTheTimeRunsOutItPausesAndAsksAgain() async {
        let (model, _, _) = await pausedAway()
        let task = FakeCatchUpTask()
        model.caughtUp(task); await settle()
        task.onExpire?(); await settle()
        XCTAssertTrue(model.queue.isPaused)
        XCTAssertEqual(catchUp.asks, 2)
        XCTAssertEqual(task.completed, true, "a pause, not a failure")
    }

    func testTheBookFinishingEndsTheTime() async {
        let (model, _, recorder) = await pausedAway()
        let task = FakeCatchUpTask()
        model.caughtUp(task); await settle()
        recorder.release(); await settle()
        XCTAssertEqual(task.completed, true)
        XCTAssertEqual(catchUp.asks, 1, "nothing is left to ask for")
    }

    func testOpeningTheAppHandsTheBookBackToTheApp() async {
        let (model, scheduler, _) = await pausedAway()
        let task = FakeCatchUpTask()
        model.caughtUp(task); await settle()
        model.isActive = true
        model.becameActive(); await settle()
        XCTAssertEqual(task.completed, true)
        XCTAssertFalse(model.queue.isPaused)
        XCTAssertEqual(scheduler.starts.count, 2, "the app's own task carries it on")
    }

    func testTimeWithNothingToMakeEndsAtOnce() async {
        let (model, _, _, _) = model()
        model.isActive = false
        let task = FakeCatchUpTask()
        model.caughtUp(task); await settle()
        XCTAssertEqual(task.completed, true)
    }

    func testWokenWithoutAScreenTheBookLeftOnDiskCarriesOn() async throws {
        let paths = AppPaths.temporary()
        let folder = paths.queue.appendingPathComponent("1000-a")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: markdown, to: folder.appendingPathComponent("ukazka.md"))
        try JSONEncoder().encode(PendingJob(file: "ukazka.md", chapters: [1], language: "sk", speed: "normal", singleFile: false))
            .write(to: folder.appendingPathComponent("job.json"))
        let installer = FakeInstaller(); installer.installed = ["sk"]
        let recorder = Recorder(); recorder.hold = true
        let model = AppModel(paths: paths, installer: installer, run: recorder.run, catchUp: catchUp,
                             defaults: UserDefaults(suiteName: UUID().uuidString)!)
        let task = FakeCatchUpTask()
        await model.restored()
        model.caughtUp(task); await settle()
        XCTAssertNil(task.completed, "the time is used, not handed back")
        XCTAssertEqual(recorder.requests.count, 1)
    }
}
