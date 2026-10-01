import BackgroundTasks
import Foundation

/// Time iOS hands out later, while she is away, to carry on a paused book.
@MainActor
protocol CatchUpTask: AnyObject {
    var onExpire: (() -> Void)? { get set }
    func complete(success: Bool)
}

@MainActor
protocol CatchUpScheduling {
    func ask()
    func cancel()
}

/// No later time at all: for screens and tests that do not need it.
struct NoCatchUp: CatchUpScheduling {
    func ask() {}
    func cancel() {}
}

/// Two asks: on the charger iOS gives time readily and lifts its CPU limit; on battery
/// rarely, and only as a backup.
final class SystemCatchUp: CatchUpScheduling {
    static let charging = "com.marcomruz.audiobookify.resume.charging"
    static let battery = "com.marcomruz.audiobookify.resume.battery"

    /// Before launch finishes, as iOS requires; `run` hears whichever comes.
    static func register(_ run: @escaping @MainActor (CatchUpTask) -> Void) {
        [charging, battery].forEach { id in
            let registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: .main) { task in
                MainActor.assumeIsolated { run(SystemCatchUpTask(task)) }
            }
            if !registered { backgroundLog.error("catch-up not registered: \(id, privacy: .public)") }
        }
    }

    func ask() {
        [(Self.charging, true), (Self.battery, false)].forEach { id, power in
            let request = BGProcessingTaskRequest(identifier: id)
            request.requiresExternalPower = power
            request.requiresNetworkConnectivity = false
            do {
                try BGTaskScheduler.shared.submit(request)
                backgroundLog.info("catch-up asked: \(id, privacy: .public)")
            } catch {
                backgroundLog.error("catch-up refused: \(id, privacy: .public) \(String(describing: error), privacy: .public)")
            }
        }
    }

    func cancel() {
        [Self.charging, Self.battery].forEach(BGTaskScheduler.shared.cancel(taskRequestWithIdentifier:))
    }
}

@MainActor
private final class SystemCatchUpTask: CatchUpTask {
    private let task: BGTask
    var onExpire: (() -> Void)?

    init(_ task: BGTask) {
        self.task = task
        task.expirationHandler = { [weak self] in
            DispatchQueue.main.async { self?.onExpire?() }
        }
    }

    func complete(success: Bool) { task.setTaskCompleted(success: success) }
}
