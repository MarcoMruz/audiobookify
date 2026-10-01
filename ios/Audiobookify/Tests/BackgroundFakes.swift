import Foundation
@testable import Audiobookify

@MainActor
final class FakeHandle: BackgroundTaskHandle {
    let progress = Progress(totalUnitCount: 0)
    var onExpire: (() -> Void)?
    var shown: [String] = []
    var completed: Bool?
    private let report: (Bool) -> Void
    init(report: @escaping (Bool) -> Void = { _ in }) { self.report = report }
    func show(title: String, subtitle: String) { shown.append(title) }
    func complete(success: Bool) { completed = success; report(success) }
}

@MainActor
final class FakeScheduler: BackgroundScheduling {
    var starts: [String] = []
    var ids: [String] = []
    var handles: [FakeHandle] = []
    var refuses = false
    /// Like iOS: the task arrives after `start` has returned, when `launch()` is called.
    var launchesLater = false
    /// Like iOS: nothing but the code under test keeps the task alive.
    var holdsHandles = true
    private(set) var loose: [() -> FakeHandle?] = []
    private(set) var completions: [Bool] = []
    private var pending: [(BackgroundTaskHandle) -> Void] = []

    func start(id: String, title: String, subtitle: String, run: @escaping (BackgroundTaskHandle) -> Void) throws {
        if refuses { throw NSError(domain: "BGTaskSchedulerErrorDomain", code: 1) }
        starts.append(title)
        ids.append(id)
        pending.append(run)
        if !launchesLater { launch() }
    }

    func launch() {
        let runs = pending
        pending = []
        runs.forEach { run in
            let handle = FakeHandle { [weak self] in self?.completions.append($0) }
            if holdsHandles { handles.append(handle) } else { loose.append { [weak handle] in handle } }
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
    var clearedPaused = 0
    func clearPaused() { clearedPaused += 1 }
}

@MainActor
final class FakeCatchUp: CatchUpScheduling {
    var asks = 0
    var cancels = 0
    func ask() { asks += 1 }
    func cancel() { cancels += 1 }
}

@MainActor
final class FakeCatchUpTask: CatchUpTask {
    var onExpire: (() -> Void)?
    var completed: Bool?
    func complete(success: Bool) { completed = success }
}
