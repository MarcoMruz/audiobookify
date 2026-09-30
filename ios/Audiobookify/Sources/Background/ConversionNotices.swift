import AudiobookifyKit
import Foundation
import UserNotifications

@MainActor
protocol NoticeCentre {
    func ask() async -> Bool
    func post(_ notice: Notice)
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
}

enum NoticeTap {
    static let folderKey = "folder"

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
        if let folder = notice.folder { content.userInfo = [NoticeTap.folderKey: folder] }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
}

/// No banner while she is in the app; a tap on "ready" hands the book's folder on.
final class NoticeDelegate: NSObject, UNUserNotificationCenterDelegate {
    /// Set once the app is ready; taps that came first are handed over then.
    @MainActor var onTap: ((String) -> Void)? {
        didSet {
            guard let onTap else { return }
            let folders = early
            early = []
            folders.forEach(onTap)
        }
    }
    @MainActor private var early: [String] = []

    @MainActor func tapped(_ folder: String) {
        guard let onTap else { early.append(folder); return }
        onTap(folder)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [] }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let folder = response.notification.request.content.userInfo[NoticeTap.folderKey] as? String else { return }
        await MainActor.run { tapped(folder) }
    }
}

/// No notices at all: for tests that do not look at them.
struct NoNotices: NoticeCentre {
    func ask() async -> Bool { false }
    func post(_ notice: Notice) {}
}
