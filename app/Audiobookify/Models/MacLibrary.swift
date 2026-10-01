import AudiobookifyKit
import Foundation

/// The kit's library on the Mac: its books in the shape the Mac's views already
/// know, and the one-time move of the Mac's books into iCloud Drive.
enum MacLibrary {
    static func book(_ book: LibraryBook) -> SidecarEvent.Library.Book {
        SidecarEvent.Library.Book(
            title: book.title, author: book.author, folder: book.folder.path, kind: book.kind,
            chapterCount: book.chapterCount, totalSeconds: book.totalSeconds, created: book.created,
            chapters: book.chapters.map(chapter), stableID: book.stableID,
            playableChapters: book.playableChapters.map(chapter), cover: book.cover)
    }

    private static func chapter(_ chapter: LibraryChapter) -> SidecarEvent.Library.Book.Chapter {
        .init(title: chapter.title, seconds: chapter.seconds, file: chapter.file)
    }

    /// The Mac's books moved into iCloud Drive once, and what to tell her (the kit's rule).
    static func moveIn(from old: URL, to location: LibraryLocation, defaults: UserDefaults) -> String? {
        LibraryMigration.moveIn(from: old, to: location, defaults: defaults, offNotice: Wording.iCloudOffMac)
    }

    /// Everything done at launch once the library's place is known: the Mac's books
    /// moved in, and finished books left in staging published. Returns what to tell her.
    static func open(location: LibraryLocation, music: URL, staging: URL, defaults: UserDefaults) -> String? {
        let notice = moveIn(from: music, to: location, defaults: defaults)
        _ = publishLeftovers(from: staging, into: location.folder)
        return notice
    }

    /// Books the converter finished but that never reached the library (the app quit
    /// first, or the move failed) are moved in at launch. Hidden working folders stay.
    static func publishLeftovers(from staging: URL, into library: URL) -> [URL] {
        LibraryMigration.moveEach(from: staging, into: library).moved
    }
}
