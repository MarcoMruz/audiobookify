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

/// Taps that arrive before the app is ready are played once it is.
@MainActor
final class PendingTaps {
    private var waiting: [String] = []

    func receive(_ folder: String, open: ((String) -> Void)?) {
        guard let open else { waiting.append(folder); return }
        open(folder)
    }

    func deliver(_ open: (String) -> Void) {
        let folders = waiting
        waiting = []
        folders.forEach(open)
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
    @MainActor var onTap: ((String) -> Void)?

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [] }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let folder = response.notification.request.content.userInfo[NoticeTap.folderKey] as? String else { return }
        await MainActor.run { onTap?(folder) }
    }
}

/// No notices at all: for tests that do not look at them.
struct NoNotices: NoticeCentre {
    func ask() async -> Bool { false }
    func post(_ notice: Notice) {}
}
