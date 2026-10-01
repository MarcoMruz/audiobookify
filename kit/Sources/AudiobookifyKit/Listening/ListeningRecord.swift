import Foundation

/// Anything whose marks can be kept: the kit's library book on the iPhone, the
/// sidecar's book on the Mac.
public protocol ListenableBook {
    var stableID: String { get }
    var folderName: String { get }
    var chapterFiles: [String] { get }
}

extension LibraryBook: ListenableBook {
    public var folderName: String { folder.lastPathComponent.precomposedStringWithCanonicalMapping }
    public var chapterFiles: [String] { chapters.map(\.file) }
}

extension ListeningKey {
    public static func book(_ book: ListenableBook) -> String {
        Self.book(stableID: book.stableID, folderName: book.folderName)
    }
}

/// What is remembered about one audiobook: whether it is a favourite, which
/// chapters have been listened to the end, and where she stopped.
///
/// A book is listened to when every chapter is. Storing chapters only -- never
/// a separate flag for the book -- means the two can never disagree.
///
/// Each thing remembers when it last changed, so two devices merge thing by
/// thing: a favourite set on one never wipes a chapter heard on the other.
public struct ListeningRecord: Codable, Equatable, Sendable {
    public struct Mark: Codable, Equatable, Sendable {
        public let isOn: Bool
        public let at: Double

        public init(isOn: Bool, at: Double) { (self.isOn, self.at) = (isOn, at) }

        /// The later change wins. At the same moment, "on" wins, so both devices
        /// always reach the same answer.
        public func merged(with other: Mark) -> Mark {
            if other.at != at { return other.at > at ? other : self }
            return isOn ? self : other
        }
    }

    public private(set) var favourite = Mark(isOn: false, at: 0)
    /// Chapters by file name. A chapter marked as not listened to stays here,
    /// switched off, so that the unmarking can win against an older mark.
    public private(set) var chapters: [String: Mark] = [:]
    /// Whether there is a place and when that was said. Off with a time is a
    /// place cleared (the book was finished), which must win against an older place.
    private var place = Mark(isOn: false, at: 0)
    private var placeValue: ResumePosition?
    /// The shelf she put the book on. Off with a time is going back to the book's own genre.
    private var shelf = Mark(isOn: false, at: 0)
    private var shelfName: String?

    public init() {}

    /// The genre she chose, or nil for the one the book was made with.
    public var genre: String? { shelf.isOn ? shelfName : nil }

    public var isFavourite: Bool { favourite.isOn }
    public var position: ResumePosition? { place.isOn ? placeValue : nil }

    public func isFinished(chapter file: String) -> Bool { chapters[file]?.isOn == true }

    public func isFinished(_ book: ListenableBook) -> Bool {
        !book.chapterFiles.isEmpty && book.chapterFiles.allSatisfy { isFinished(chapter: $0) }
    }

    public func favouriting(_ favourite: Bool, at time: Double) -> ListeningRecord {
        var copy = self
        copy.favourite = Mark(isOn: favourite, at: time)
        return copy
    }

    public func finishing(chapter file: String, at time: Double) -> ListeningRecord {
        marking([file], listened: true, at: time)
    }

    public func unfinishing(chapter file: String, at time: Double) -> ListeningRecord {
        marking([file], listened: false, at: time)
    }

    public func finishingBook(_ book: ListenableBook, at time: Double) -> ListeningRecord {
        marking(book.chapterFiles, listened: true, at: time)
    }

    public func unfinishingBook(_ book: ListenableBook, at time: Double) -> ListeningRecord {
        marking(book.chapterFiles, listened: false, at: time)
    }

    /// A place, said at the place's own time.
    public func placing(_ position: ResumePosition) -> ListeningRecord { placing(position, at: position.at) }

    /// A place, or none (the book was finished), said at `time`.
    public func placing(_ position: ResumePosition?, at time: Double) -> ListeningRecord {
        var copy = self
        copy.place = Mark(isOn: position != nil, at: time)
        copy.placeValue = position
        return copy
    }

    public func choosingGenre(_ genre: String?, at time: Double) -> ListeningRecord {
        var copy = self
        copy.shelf = Mark(isOn: genre != nil, at: time)
        copy.shelfName = genre
        return copy
    }

    public func merged(with other: ListeningRecord) -> ListeningRecord {
        var copy = self
        let shelved = shelf.merged(with: other.shelf)
        copy.shelf = shelved
        // At the same moment the names are compared, so both devices keep the same one.
        copy.shelfName = shelved == shelf && shelved != other.shelf ? shelfName
            : shelved == other.shelf && shelved != shelf ? other.shelfName
            : [shelfName, other.shelfName].compactMap { $0 }.min()
        copy.favourite = favourite.merged(with: other.favourite)
        copy.chapters = chapters.merging(other.chapters) { $0.merged(with: $1) }
        let winner = place.merged(with: other.place)
        copy.place = winner
        copy.placeValue = winner == place && winner != other.place ? placeValue
            : winner == other.place && winner != place ? other.placeValue
            : Self.further(placeValue, other.placeValue)
        return copy
    }

    public func encoded() -> Data { (try? JSONEncoder().encode(self)) ?? Data() }

    public static func decode(_ data: Data) -> ListeningRecord? { try? JSONDecoder().decode(ListeningRecord.self, from: data) }

    enum CodingKeys: String, CodingKey { case favourite, chapters, place, placeValue, shelf, shelfName }

    /// Records written before places existed have neither place key.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // Required, as the Mac always wrote them: data without them is from a version
        // this one cannot read, and must be left alone rather than read as empty.
        favourite = try c.decode(Mark.self, forKey: .favourite)
        chapters = try c.decode([String: Mark].self, forKey: .chapters)
        place = try c.decodeIfPresent(Mark.self, forKey: .place) ?? Mark(isOn: false, at: 0)
        placeValue = try c.decodeIfPresent(ResumePosition.self, forKey: .placeValue)
        shelf = try c.decodeIfPresent(Mark.self, forKey: .shelf) ?? Mark(isOn: false, at: 0)
        shelfName = try c.decodeIfPresent(String.self, forKey: .shelfName)
    }

    /// Two places said at the same moment: both devices keep the same one.
    private static func further(_ a: ResumePosition?, _ b: ResumePosition?) -> ResumePosition? {
        guard let a, let b else { return a ?? b }
        return a.merged(with: b)
    }

    private func marking(_ files: [String], listened: Bool, at time: Double) -> ListeningRecord {
        var copy = self
        copy.chapters = files.reduce(into: chapters) { $0[$1] = Mark(isOn: listened, at: time) }
        return copy
    }
}
