import Foundation

/// `audiobook.json`: what a book folder is, in the Mac's format (library.write_manifest).
public struct Manifest: Codable, Equatable, Sendable {
    public static let fileName = "audiobook.json"

    public var version: Int
    public var id: String
    public var title: String
    public var author: String
    public var language: String
    public var kind: String
    public var chapters: [ManifestChapter]
    public var totalSeconds: Double
    public var created: String
    /// Left out when the book has none, as the Mac leaves it out.
    public var genre: String?

    enum CodingKeys: String, CodingKey {
        case version, id, title, author, language, kind, chapters, created, genre
        case totalSeconds = "total_seconds"
    }

    public static func make(title: String, author: String, language: String, kind: String,
                            chapters: [(title: String, seconds: Double)], now: Date = Date(),
                            id: String = newID(), genre: String? = nil) -> Manifest {
        Manifest(version: 1, id: id, title: title, author: author, language: language, kind: kind,
                 chapters: chapters.map { ManifestChapter(title: $0.title, seconds: rounded($0.seconds)) },
                 totalSeconds: rounded(chapters.reduce(0) { $0 + $1.seconds }),
                 created: timestamp(now), genre: genre)
    }

    /// Random, as `uuid4().hex`: 32 lowercase hex digits.
    public static func newID() -> String {
        UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    }

    public func write(into folder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys]
        try encoder.encode(self).write(to: folder.appendingPathComponent(Self.fileName), options: .atomic)
    }

    private static func rounded(_ seconds: Double) -> Double { (seconds * 100).rounded() / 100 }

    /// As `isoformat(timespec="seconds")` in UTC: `2026-09-29T07:13:10+00:00`.
    private static func timestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ssxxx"
        return formatter.string(from: date)
    }
}

public struct ManifestChapter: Codable, Equatable, Sendable {
    public var title: String
    public var seconds: Double

    public init(title: String, seconds: Double) { (self.title, self.seconds) = (title, seconds) }
}

/// Moves a finished book folder into the library, never over another book.
public enum Publisher {
    public static func publish(_ built: URL, into library: URL, name: String) throws -> URL {
        // A new phone's library may not exist until its first book.
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        let target = LibraryNames.uniqueFolder(in: library, name: name.precomposedStringWithCanonicalMapping)
        // Coordinated, so iCloud sees one finished folder arrive, never a half-moved one.
        var coordination: NSError?
        var outcome: Result<URL, Error> = .failure(CocoaError(.fileWriteUnknown))
        NSFileCoordinator().coordinate(writingItemAt: built, options: .forMoving,
                                       writingItemAt: target, options: .forReplacing, error: &coordination) { from, to in
            outcome = Result { try move(from, to: to) }
        }
        if let coordination { throw coordination }
        return try outcome.get()
    }

    /// Named composed, as the Mac names it. Across disks a rename cannot work, so
    /// the folder is moved by Foundation and then given its composed name in place.
    static func move(_ built: URL, to target: URL) throws -> URL {
        let library = target.deletingLastPathComponent()
        do {
            return try ComposedNames.move(built, to: library, named: target.lastPathComponent)
        } catch let error as CocoaError where (error.userInfo[NSUnderlyingErrorKey] as? POSIXError)?.code == .EXDEV {
            let moved = library.appendingPathComponent(".moving-\(UUID().uuidString)")
            try FileManager.default.moveItem(at: built, to: moved)
            return try ComposedNames.move(moved, to: library, named: target.lastPathComponent)
        }
    }
}
