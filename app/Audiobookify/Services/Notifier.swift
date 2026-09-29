import Foundation
import UserNotifications
import AudiobookifyKit

/// Tells the reader the audiobook is done, for when they walked away.
///
/// Permission is asked for once at launch rather than at the moment of
/// success, so the first thing a new user sees is not a permission sheet
/// stacked on top of good news.
enum Notifier {
    static func requestPermission() {
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func announceFinished(title: String) {
        let content = UNMutableNotificationContent()
        content.title = "Your audiobook is ready"
        // Naming the book matters now that several can be converting at once:
        // "an audiobook is ready" would leave the reader guessing which.
        content.body = title.isEmpty
            ? "It's saved and ready to listen to."
            : "\(title) is saved and ready to listen to."
        content.sound = .default

        let request = UNNotificationRequest(identifier: UUID().uuidString,
                                            content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
