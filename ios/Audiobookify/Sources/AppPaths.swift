import Foundation

/// Where things live on the phone.
struct AppPaths {
    /// Finished audiobooks. Files shows this as On My iPhone › Audiobookify.
    let library: URL
    /// Conversions in progress: same disk as the library, never shown in Files.
    let working: URL
    /// Private copies of books opened from Files or another app.
    let inbox: URL
    let voices: URL
    /// Books waiting or being made, each with her choices, so a relaunch carries on.
    let queue: URL

    /// Where iOS puts books other apps hand over with "Open in": inside the library folder.
    var mailInbox: URL { library.appendingPathComponent("Inbox") }

    static func standard() -> AppPaths {
        let fm = FileManager.default
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return AppPaths(library: fm.urls(for: .documentDirectory, in: .userDomainMask)[0],
                        working: support.appendingPathComponent("Working"),
                        inbox: fm.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Inbox"),
                        voices: support.appendingPathComponent("voices"), queue: support.appendingPathComponent("Queue"))
    }

    static func temporary() -> AppPaths {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return AppPaths(library: root.appendingPathComponent("Library"), working: root.appendingPathComponent("Working"),
                        inbox: root.appendingPathComponent("Inbox"), voices: root.appendingPathComponent("voices"),
                        queue: root.appendingPathComponent("Queue"))
    }
}
