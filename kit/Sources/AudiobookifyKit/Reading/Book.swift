import Foundation

/// One chapter of a book, as every reader produces it (book.py).
public struct Chapter: Equatable, Codable, Sendable {
    public var title: String
    public var text: String

    public init(title: String, text: String) {
        self.title = title
        self.text = text
    }
}

/// The one shape every reader produces, whatever the file was.
public struct Book: Equatable, Sendable {
    public var title: String
    public var author: String
    public var chapters: [Chapter]
    public var language: String = "en"
    public var cover: Data?
    public var coverMime: String?
    /// The shelf it goes on, from the publisher's subjects; nil when it gave none.
    public var genre: String?
    public var wasScanned = false

    public var totalCharacters: Int { chapters.reduce(0) { $0 + PyText.count($1.text) } }
}

/// What can go wrong reading a book. The app says each in plain words, with
/// the wording the converter already uses (errors.py).
public enum ReadingError: Error, Equatable, Sendable {
    case noTextFound, noChaptersChosen, unreadableFile, drmProtected, scannedNotSupported, unsupportedFile
}

public enum BookText {
    // Python's `\v` is the vertical tab alone; ICU's is every vertical
    // space, newlines included. Spelled out so paragraph breaks survive.
    private static let spaces = PyRegex("[ \\t\\r\\f\\x{0B}]+")
    private static let blanks = PyRegex("\\n{3,}")

    /// Collapse runs of spaces and cap blank lines, keeping paragraph breaks.
    public static func normaliseWhitespace(_ text: String) -> String {
        let collapsed = spaces.sub(text, with: " ")
        let trimmed = PyText.lines(collapsed).map(PyText.strip).joined(separator: "\n")
        return PyText.strip(blanks.sub(trimmed, with: "\n\n"))
    }

    // The titles a reader makes up when the book has none, in English because
    // the reader does not know the language yet. Matched whole, so an author's
    // own "Part 1: The Road North" is never touched.
    private static let inventedTitle = PyRegex("^(Beginning|Part|Chapter)(?: (\\d+))?$")
    private static let inventedWords: [String: [String: String]] = [
        "sk": ["Beginning": "Začiatok", "Part": "Časť", "Chapter": "Kapitola"],
    ]

    /// Say invented titles in the book's language; a Slovak voice reading
    /// "Part 1" is the only English the listener would hear.
    public static func localiseTitles(_ chapters: [Chapter], language: String) -> [Chapter] {
        guard let words = inventedWords[language] else { return chapters }
        return chapters.map { chapter in
            guard let found = inventedTitle.match(chapter.title),
                  let word = found.group(1).flatMap({ words[$0] }) else { return chapter }
            let title = found.group(2).map { "\(word) \($0)" } ?? word
            return Chapter(title: title, text: chapter.text)
        }
    }

    /// Narrow a book to the chapters the reader ticked, in book order. `nil`
    /// means the whole book; an empty or entirely invalid choice is an error.
    public static func selectChapters(_ chapters: [Chapter], chosen: [Int]?) throws -> [Chapter] {
        guard let chosen else { return chapters }
        let wanted = Set(chosen.filter { chapters.indices.contains($0) })
        guard !wanted.isEmpty else { throw ReadingError.noChaptersChosen }
        return chapters.enumerated().filter { wanted.contains($0.offset) }.map(\.element)
    }
}
