import CryptoKit
import Foundation

/// What is remembered about one audiobook: whether it is a favourite, and which
/// of its chapters have been listened to the end.
///
/// A book is listened to when every chapter is. Storing chapters only -- never
/// a separate flag for the book -- means the two can never disagree.
///
/// Each thing remembers when it last changed, so two Macs merge thing by thing:
/// a favourite set on one never wipes a chapter heard on the other. Times come
/// from each Mac's own clock, so "later" is only as good as the clocks are.
struct ListeningRecord: Codable, Equatable {
    struct Mark: Codable, Equatable {
        let isOn: Bool
        let at: Double

        /// The later change wins. At the same moment, "on" wins, so both Macs
        /// always reach the same answer.
        func merged(with other: Mark) -> Mark {
            if other.at != at { return other.at > at ? other : self }
            return isOn ? self : other
        }
    }

    private(set) var favourite = Mark(isOn: false, at: 0)
    /// Chapters by file name. A chapter marked as not listened to stays here,
    /// switched off, so that the unmarking can win against an older mark.
    private(set) var chapters: [String: Mark] = [:]

    var isFavourite: Bool { favourite.isOn }

    func isFinished(chapter file: String) -> Bool { chapters[file]?.isOn == true }

    func isFinished(_ book: SidecarEvent.Library.Book) -> Bool {
        !book.chapters.isEmpty && book.chapters.allSatisfy { isFinished(chapter: $0.file) }
    }

    func favouriting(_ favourite: Bool, at time: Double) -> ListeningRecord {
        var copy = self
        copy.favourite = Mark(isOn: favourite, at: time)
        return copy
    }

    func finishing(chapter file: String, at time: Double) -> ListeningRecord {
        marking([file], listened: true, at: time)
    }

    func unfinishing(chapter file: String, at time: Double) -> ListeningRecord {
        marking([file], listened: false, at: time)
    }

    func finishingBook(_ book: SidecarEvent.Library.Book, at time: Double) -> ListeningRecord {
        marking(book.chapters.map(\.file), listened: true, at: time)
    }

    func unfinishingBook(_ book: SidecarEvent.Library.Book, at time: Double) -> ListeningRecord {
        marking(book.chapters.map(\.file), listened: false, at: time)
    }

    func merged(with other: ListeningRecord) -> ListeningRecord {
        var copy = self
        copy.favourite = favourite.merged(with: other.favourite)
        copy.chapters = chapters.merging(other.chapters) { $0.merged(with: $1) }
        return copy
    }

    func encoded() -> Data {
        (try? JSONEncoder().encode(self)) ?? Data()
    }

    static func decode(_ data: Data) -> ListeningRecord? {
        try? JSONDecoder().decode(ListeningRecord.self, from: data)
    }

    private func marking(_ files: [String], listened: Bool, at time: Double) -> ListeningRecord {
        var copy = self
        copy.chapters = files.reduce(into: chapters) { $0[$1] = Mark(isOn: listened, at: time) }
        return copy
    }
}

/// How a book is known across the reader's Macs.
///
/// By the id the converter stamped into it: never reused, and it travels with
/// the folder when it is copied or renamed. Title and author are not enough --
/// every untitled PDF is "Audiobook" by "Unknown" -- and a folder name is taken
/// again by the next book of that title. A book made before ids existed falls
/// back to its folder name. Hashed, because iCloud allows keys of 64 bytes at
/// most.
enum ListeningKey {
    static func book(_ book: SidecarEvent.Library.Book) -> String {
        let identity = book.stableID.isEmpty
            ? "folder:" + URL(fileURLWithPath: book.folder).lastPathComponent
            : "id:" + book.stableID
        let digest = SHA256.hash(data: Data(identity.precomposedStringWithCanonicalMapping.utf8))
        return "book:" + digest.prefix(16).map { String(format: "%02x", $0) }.joined()
    }
}
