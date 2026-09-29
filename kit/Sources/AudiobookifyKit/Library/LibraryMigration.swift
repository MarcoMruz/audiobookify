import Foundation

/// The Mac's books, moved into iCloud Drive once. Each folder is moved whole
/// and never over another book; what is not a book stays where it was.
public enum LibraryMigration {
    public static func move(from old: URL, into library: URL) throws -> [URL] {
        moveEach(from: old, into: library).moved
    }

    /// Each book moved on its own: one that cannot move stays where it was, and the
    /// rest still go. Returns where the moved books landed and the folders left behind.
    public static func moveEach(from old: URL, into library: URL) -> (moved: [URL], left: [URL]) {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: old.path) else { return ([], []) }
        let books = names.filter { !$0.hasPrefix(".") }.sorted()
            .map { old.appendingPathComponent($0) }
            .filter { LibraryListing.read($0) != nil }
        let outcomes = books.map { book in (book, try? Publisher.publish(book, into: library, name: book.lastPathComponent)) }
        return (outcomes.compactMap(\.1), outcomes.filter { $0.1 == nil }.map(\.0))
    }

    /// A device's own books moved into iCloud Drive, and what to tell her: that they
    /// moved (once), that some could not move yet (each time, until they do), or that
    /// iCloud Drive is off (once).
    public static func moveIn(from old: URL, to location: LibraryLocation, defaults: UserDefaults,
                              offNotice: String) -> String? {
        switch location {
        case .onDevice:
            guard !defaults.bool(forKey: "notice.iCloudOff") else { return nil }
            defaults.set(true, forKey: "notice.iCloudOff")
            return offNotice
        case .cloud(let library):
            let result = moveEach(from: old, into: library)
            if !result.left.isEmpty { return Wording.someStayedBehind }
            guard !result.moved.isEmpty, !defaults.bool(forKey: "notice.movedToICloud") else { return nil }
            defaults.set(true, forKey: "notice.movedToICloud")
            return Wording.movedToICloud
        }
    }
}
