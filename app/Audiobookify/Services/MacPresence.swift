import AudiobookifyKit
import Foundation

/// Tells the phone the Mac is here: `macSeen` every minute while the app runs.
/// Asleep or quit, the time goes stale and the phone makes its books itself.
@MainActor
final class MacPresence {
    private let store: NSUbiquitousKeyValueStore
    private var timer: Timer?

    init(store: NSUbiquitousKeyValueStore = .default) { self.store = store }

    func start() {
        beat()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.beat() }
        }
    }

    private func beat() {
        store.set(Date().timeIntervalSince1970, forKey: HandOff.presenceKey)
        store.synchronize()
    }
}
