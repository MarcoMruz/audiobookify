import AudiobookifyKit
import Foundation

/// Tells the phone the Mac is here: `macSeen` every minute while the app runs.
/// Asleep or quit, the time goes stale and the phone makes its books itself.
@MainActor
final class MacPresence {
    private let store: NSUbiquitousKeyValueStore
    private var timer: Timer?
    /// Sent with every beat, so the phone offers only what this Mac has, with its own times.
    var voices: [String: MacVoice] = [:] { didSet { beat() } }

    init(store: NSUbiquitousKeyValueStore = .default) { self.store = store }

    func start() {
        beat()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.beat() }
        }
    }

    private func beat() {
        store.set(Date().timeIntervalSince1970, forKey: HandOff.presenceKey)
        store.set(MacVoices.encode(voices), forKey: MacVoices.key)
        store.synchronize()
    }
}
