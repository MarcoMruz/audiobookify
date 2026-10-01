import AudiobookifyKit
import BackgroundTasks
import Foundation
import os

/// What the background work did, for Console and a device log.
let backgroundLog = Logger(subsystem: "com.marcomruz.audiobookify", category: "background")

@MainActor
protocol BackgroundTaskHandle: AnyObject {
    var progress: Progress { get }
    var onExpire: (() -> Void)? { get set }
    func show(title: String, subtitle: String)
    func complete(success: Bool)
}

@MainActor
protocol BackgroundScheduling {
    func start(id: String, title: String, subtitle: String, run: @escaping (BackgroundTaskHandle) -> Void) throws
}

/// One iOS background task for as long as books are waiting or being made. It can
/// only be started while she is in the app; iOS shows its title and progress.
@MainActor
final class BackgroundConversion {
    static let prefix = "com.marcomruz.audiobookify.convert."
    /// One name for every task: iOS lists each name it is given, and a fresh one per
    /// task left a stack of entries for one book.
    static let id = prefix + "books"
    private let scheduler: BackgroundScheduling
    private let onExpired: () -> Void
    private var task: BackgroundTaskHandle?
    /// Submitted, and iOS has not handed the task over yet.
    private var onItsWay = false
    /// iOS said no: asked again on her next visit, not on every progress report.
    private var refused = false
    private var lastMoved = Date()
    private var nudge = ProgressNudge()
    private let clock: () -> Double
    private var heartbeat: Timer?
    private var latest: (status: BackgroundStatus?, succeeded: Bool) = (nil, false)

    init(scheduler: BackgroundScheduling, onExpired: @escaping () -> Void,
         clock: @escaping () -> Double = { Date().timeIntervalSinceReferenceDate }) {
        self.scheduler = scheduler
        self.onExpired = onExpired
        self.clock = clock
    }

    /// Every few seconds while a task runs, so iOS never sees the bar stand still.
    func tick() {
        guard let task else { return }
        task.progress.completedUnitCount = nudge.shown(at: clock())
        ticks += 1
        if ticks % 12 == 0 {
            backgroundLog.info("heartbeat: real \(self.latest.status?.completed ?? -1), shown \(task.progress.completedUnitCount), last report \(Int(Date().timeIntervalSince(self.lastMoved)))s ago")
        }
    }
    private var ticks = 0

    func update(_ status: BackgroundStatus?, appActive: Bool, lastSucceeded: Bool) {
        latest = (status, lastSucceeded)
        if let status, task == nil, !onItsWay, !refused, appActive { start(status) }
        show()
    }

    func retry() { refused = false }

    private func show() {
        guard let task else { return }
        guard let status = latest.status else {
            task.onExpire = nil
            stopHeartbeat()
            backgroundLog.info("task completed, success \(self.latest.succeeded)")
            task.complete(success: latest.succeeded)
            self.task = nil
            return
        }
        task.show(title: status.title, subtitle: status.subtitle)
        task.progress.totalUnitCount = BackgroundStatus.total
        if status.completed / 10_000 != task.progress.completedUnitCount / 10_000 {
            backgroundLog.info("progress \(status.completed / 10_000) %, thermal \(ProcessInfo.processInfo.thermalState.rawValue)")
        }
        if status.completed != task.progress.completedUnitCount { lastMoved = Date() }
        nudge.report(status.completed, at: clock())
        task.progress.completedUnitCount = nudge.shown(at: clock())
    }

    private func start(_ status: BackgroundStatus) {
        onItsWay = true
        do {
            try scheduler.start(id: Self.id, title: status.title, subtitle: status.subtitle) { [weak self] handle in
                self?.arrived(handle)
            }
            backgroundLog.info("task requested: \(status.title, privacy: .public)")
        } catch {
            backgroundLog.error("task refused: \(String(describing: error), privacy: .public)")
            // Refused (iOS is busy, or it is not allowed here): the book still converts
            // while she is in the app, and the next change tries again.
            onItsWay = false
            refused = true
        }
    }

    private func stopHeartbeat() {
        heartbeat?.invalidate()
        heartbeat = nil
    }

    private func arrived(_ handle: BackgroundTaskHandle) {
        backgroundLog.info("task running")
        onItsWay = false
        task = handle
        nudge = ProgressNudge()
        heartbeat = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        // Holds the handle itself: once the task is dropped below, nothing else may.
        handle.onExpire = { [weak self] in
            let info = ProcessInfo.processInfo
            let quiet = Int(Date().timeIntervalSince(self?.lastMoved ?? .distantPast))
            backgroundLog.error("task expired by iOS at \(handle.progress.completedUnitCount)/\(handle.progress.totalUnitCount), thermal \(info.thermalState.rawValue), low power \(info.isLowPowerModeEnabled), last progress \(quiet)s ago")
            handle.onExpire = nil
            self?.stopHeartbeat()
            if self?.task === handle { self?.task = nil }
            self?.onExpired()
            // The book picks up where it stopped on her next visit: iOS must not call it failed.
            if let paused = self?.latest.status?.paused, !paused.isEmpty {
                handle.show(title: paused, subtitle: Wording.openToCarryOn)
            }
            handle.complete(success: true)
        }
        show()
    }
}

/// iOS's scheduler. Its launch handler runs on the main queue, where the queue it
/// reports to lives.
final class SystemScheduler: BackgroundScheduling {
    /// iOS takes a name's handler once per launch, so the handler runs whatever the latest start asked for.
    @MainActor private var runs: [String: (BackgroundTaskHandle) -> Void] = [:]

    @MainActor
    func start(id: String, title: String, subtitle: String, run: @escaping (BackgroundTaskHandle) -> Void) throws {
        if runs[id] == nil {
            let registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: .main) { [weak self] task in
                guard let task = task as? BGContinuedProcessingTask else { return }
                MainActor.assumeIsolated { self?.runs[id]?(SystemTask(task)) }
            }
            guard registered else { throw BGTaskScheduler.Error(.notPermitted) }
        }
        runs[id] = run
        let request = BGContinuedProcessingTaskRequest(identifier: id, title: title, subtitle: subtitle)
        // She tapped Make: now or not at all, never later.
        request.strategy = .fail
        try BGTaskScheduler.shared.submit(request)
    }
}

@MainActor
private final class SystemTask: BackgroundTaskHandle {
    private let task: BGContinuedProcessingTask
    var onExpire: (() -> Void)?
    var progress: Progress { task.progress }

    init(_ task: BGContinuedProcessingTask) {
        self.task = task
        task.expirationHandler = { [weak self] in
            DispatchQueue.main.async { self?.onExpire?() }
        }
    }

    func show(title: String, subtitle: String) { task.updateTitle(title, subtitle: subtitle) }
    func complete(success: Bool) { task.setTaskCompleted(success: success) }
}

/// No background task at all: for screens and tests that do not need one.
struct NoBackground: BackgroundScheduling {
    func start(id: String, title: String, subtitle: String, run: @escaping (BackgroundTaskHandle) -> Void) throws {
        throw BGTaskScheduler.Error(.unavailable)
    }
}
