import Foundation

/// The Mac's books, moved into iCloud Drive once. Each folder is moved whole
/// and never over another book; what is not a book stays where it was.
public enum LibraryMigration {
    public static func move(from old: URL, into library: URL) throws -> [URL] {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: old.path) else { return [] }
        let books = names.filter { !$0.hasPrefix(".") }.sorted()
            .map { old.appendingPathComponent($0) }
            .filter { LibraryListing.read($0) != nil }
        return try books.map { try Publisher.publish($0, into: library, name: $0.lastPathComponent) }
    }
}
