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

    /// Only a place listening has moved is worth saving again: re-saving the same
    /// place with a new time would beat a later place from her other device.
    public static func shouldSave(file: String, seconds: Double, since last: ResumePosition?) -> Bool {
        guard let last else { return true }
        return last.file != file || abs(last.seconds - seconds) >= 1
    }

    /// A place the other device saved after this one's last save, to go to first.
    public static func newerPlace(stored: ResumePosition?, lastSaved: ResumePosition?) -> ResumePosition? {
        guard let stored else { return nil }
        guard let lastSaved else { return stored }
        return stored.at > lastSaved.at ? stored : nil
    }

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
