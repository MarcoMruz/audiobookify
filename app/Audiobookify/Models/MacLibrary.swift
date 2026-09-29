import AudiobookifyKit
import Foundation

/// The kit's library on the Mac: its books in the shape the Mac's views already
/// know, and the one-time move of the Mac's books into iCloud Drive.
enum MacLibrary {
    static func book(_ book: LibraryBook) -> SidecarEvent.Library.Book {
        SidecarEvent.Library.Book(
            title: book.title, author: book.author, folder: book.folder.path, kind: book.kind,
            chapterCount: book.chapterCount, totalSeconds: book.totalSeconds, created: book.created,
            chapters: book.chapters.map { .init(title: $0.title, seconds: $0.seconds, file: $0.file) },
            stableID: book.stableID)
    }

    /// Moves the books in `old` into iCloud Drive and says so, the first time there is
    /// something to move. Without iCloud nothing moves, and that is said once instead.
    static func moveIn(from old: URL, to location: LibraryLocation, defaults: UserDefaults) -> String? {
        switch location {
        case .onDevice:
            guard !defaults.bool(forKey: "notice.iCloudOff") else { return nil }
            defaults.set(true, forKey: "notice.iCloudOff")
            return Wording.iCloudOffMac
        case .cloud(let library):
            let moved = (try? LibraryMigration.move(from: old, into: library)) ?? []
            guard !moved.isEmpty, !defaults.bool(forKey: "notice.movedToICloud") else { return nil }
            defaults.set(true, forKey: "notice.movedToICloud")
            return Wording.movedToICloud
        }
    }
}
