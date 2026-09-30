import AudiobookifyKit
import Foundation
import UserNotifications

@MainActor
protocol NoticeCentre {
    func ask() async -> Bool
    func post(_ notice: Notice)
    func clearPaused()
}

/// Tells her, away from the app, that a book is ready, failed, or paused.
@MainActor
final class ConversionNotices {
    private static let askedKey = "noticesAsked"
    private let centre: NoticeCentre
    private let defaults: UserDefaults

    init(centre: NoticeCentre, defaults: UserDefaults) {
        self.centre = centre
        self.defaults = defaults
    }

    /// On her first Make tap, when why is obvious; never again.
    func askOnce() async {
        guard !defaults.bool(forKey: Self.askedKey) else { return }
        defaults.set(true, forKey: Self.askedKey)
        _ = await centre.ask()
    }

    func send(_ notice: Notice) { centre.post(notice) }

    /// Back in the app the book is making again, so its paused notice no longer holds.
    func clearPaused() { centre.clearPaused() }
}

enum NoticeTap {
    /// iCloud may list a just-made book a moment after it is announced.
    static func book(folder: String, library: () -> [LibraryBook], wait: () async -> Void, attempts: Int = 20) async -> LibraryBook? {
        if let book = library().first(where: { $0.folder.lastPathComponent == folder }) { return book }
        guard attempts > 0 else { return nil }
        await wait()
        return await book(folder: folder, library: library, wait: wait, attempts: attempts - 1)
    }
}

final class SystemNoticeCentre: NoticeCentre {
    func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func post(_ notice: Notice) {
        let content = UNMutableNotificationContent()
        content.title = notice.heading
        content.body = notice.body
        content.sound = .default
        content.userInfo = notice.userInfo
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: notice.id, content: content, trigger: nil))
    }

    func clearPaused() {
        let centre = UNUserNotificationCenter.current()
        centre.getDeliveredNotifications { delivered in
            let paused = delivered.map(\.request.identifier).filter { $0.hasPrefix("paused-") }
            centre.removeDeliveredNotifications(withIdentifiers: paused)
        }
    }
}

/// No banner while she is in the app; a tap hands on where it should take her.
final class NoticeDelegate: NSObject, UNUserNotificationCenterDelegate {
    /// Set once the app is ready; taps that came first are handed over then.
    @MainActor var onTap: ((NoticeTarget) -> Void)? {
        didSet {
            guard let onTap else { return }
            let targets = early
            early = []
            targets.forEach(onTap)
        }
    }
    @MainActor private var early: [NoticeTarget] = []

    @MainActor func tapped(_ target: NoticeTarget) {
        guard let onTap else { early.append(target); return }
        onTap(target)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [] }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let target = NoticeTarget(userInfo: response.notification.request.content.userInfo) else { return }
        await MainActor.run { tapped(target) }
    }
}

/// No notices at all: for tests that do not look at them.
struct NoNotices: NoticeCentre {
    func ask() async -> Bool { false }
    func post(_ notice: Notice) {}
    func clearPaused() {}
}
