import Foundation
@testable import Audiobookify

@MainActor
final class FakeHandle: BackgroundTaskHandle {
    let progress = Progress(totalUnitCount: 0)
    var onExpire: (() -> Void)?
    var shown: [String] = []
    var completed: Bool?
    func show(title: String, subtitle: String) { shown.append(title) }
    func complete(success: Bool) { completed = success }
}

@MainActor
final class FakeScheduler: BackgroundScheduling {
    var starts: [String] = []
    var handles: [FakeHandle] = []
    var refuses = false
    /// Like iOS: the task arrives after `start` has returned, when `launch()` is called.
    var launchesLater = false
    private var pending: [(BackgroundTaskHandle) -> Void] = []
    func start(id: String, title: String, subtitle: String, run: @escaping (BackgroundTaskHandle) -> Void) throws {
        if refuses { throw NSError(domain: "BGTaskSchedulerErrorDomain", code: 1) }
        starts.append(title)
        pending.append(run)
        if !launchesLater { launch() }
    }

    func launch() {
        let runs = pending
        pending = []
        runs.forEach { run in
            let handle = FakeHandle()
            handles.append(handle)
            run(handle)
        }
    }
}

@MainActor
final class FakeCentre: NoticeCentre {
    var asked = 0
    var posted: [Notice] = []
    func ask() async -> Bool { asked += 1; return true }
    func post(_ notice: Notice) { posted.append(notice) }
}
