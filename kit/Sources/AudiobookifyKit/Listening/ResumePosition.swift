import CryptoKit
import Foundation

/// How a book is known across devices: by the id stamped into it, or by its
/// folder for a book made before ids. Hashed, because iCloud keys are at most
/// 64 bytes. Byte for byte the Mac's ListeningKey.
public enum ListeningKey {
    public static func book(stableID: String, folderName: String) -> String {
        let identity = stableID.isEmpty ? "folder:" + folderName : "id:" + stableID
        let digest = SHA256.hash(data: Data(identity.precomposedStringWithCanonicalMapping.utf8))
        return "book:" + digest.prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    public static func book(_ book: LibraryBook) -> String {
        Self.book(stableID: book.stableID, folderName: book.folder.lastPathComponent)
    }
}

/// Where she stopped in one book: a file, a time in it, and when.
public struct ResumePosition: Codable, Equatable, Sendable {
    public let file: String
    public let seconds: Double
    public let at: Double

    public init(file: String, seconds: Double, at: Double) { (self.file, self.seconds, self.at) = (file, seconds, at) }

    /// The later place wins; at the same moment, the further one.
    public func merged(with other: ResumePosition) -> ResumePosition {
        if other.at != at { return other.at > at ? other : self }
        return other.seconds > seconds ? other : self
    }
}

public enum ResumePolicy {
    /// A few seconds back, so the sentence she stopped in starts again.
    public static let rewind = 2.0
    /// Opening a book and closing it again is not a place worth remembering.
    public static let minimumListened = 5.0

    public static func shouldRemember(chapterIndex: Int, elapsedInChapter: Double) -> Bool {
        chapterIndex > 0 || elapsedInChapter >= minimumListened
    }

    /// Which chapter to start in and where. A place whose file is gone means the
    /// book was made again or changed: start it from the beginning.
    public static func start(for position: ResumePosition, in queue: PlaybackQueue, folder: URL)
        -> (index: Int, seconds: Double) {
        let file = folder.appendingPathComponent(position.file)
        guard let index = queue.mark(in: file, at: position.seconds) else { return (0, 0) }
        let start = queue.marks[index].start
        return (index, max(start, position.seconds - rewind))
    }
}

public protocol PositionStore: AnyObject {
    func position(for key: String) -> ResumePosition?
    func save(_ position: ResumePosition?, for key: String)
}

/// On this device only. Milestone 4 mirrors it to iCloud with the same keys.
public final class DefaultsPositionStore: PositionStore {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func position(for key: String) -> ResumePosition? {
        defaults.data(forKey: "position." + key).flatMap { try? JSONDecoder().decode(ResumePosition.self, from: $0) }
    }

    public func save(_ position: ResumePosition?, for key: String) {
        guard let position, let data = try? JSONEncoder().encode(position) else {
            defaults.removeObject(forKey: "position." + key)
            return
        }
        defaults.set(data, forKey: "position." + key)
    }
}
