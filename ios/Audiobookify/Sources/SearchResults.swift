import AudiobookifyKit
import Foundation

/// One author and their audiobooks, in library order.
struct AuthorResult: Identifiable, Hashable {
    let name: String
    let books: [LibraryBook]
    var id: String { name }
}

/// Opening an author: their name only, so the page shows the library as it is now.
struct AuthorRoute: Hashable {
    let name: String
}

/// Search, after Spotify Kids: the authors who match first, then the audiobooks.
enum SearchResults {
    /// How many authors show before "See all".
    static let shownAuthors = 3

    /// Authors whose name has every word typed, without minding case or accents. Most books first.
    static func authors(_ query: String, in library: [LibraryBook]) -> [AuthorResult] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let named = library.filter { !$0.author.isEmpty && $0.author != unknown }
        // The first spelling names the author; "pavol dobšinský" joins "Pavol Dobšinský".
        let names = named.reduce(into: [String: String]()) { names, book in
            if names[key(book.author)] == nil { names[key(book.author)] = book.author }
        }
        return names.values
            .filter { name in words.allSatisfy { name.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil } }
            .map { name in AuthorResult(name: name, books: books(by: name, in: named)) }
            .sorted { a, b in
                a.books.count != b.books.count ? a.books.count > b.books.count
                    : a.name.compare(b.name, locale: Locale(identifier: "sk")) == .orderedAscending
            }
    }

    /// One author's audiobooks, however their name is spelled on each.
    static func books(by author: String, in library: [LibraryBook]) -> [LibraryBook] {
        library.filter { key($0.author) == key(author) }
    }

    /// The letters on an author's circle: their first and last name's.
    static func initials(_ name: String) -> String {
        let words = name.split(whereSeparator: \.isWhitespace)
        return [words.first, words.count > 1 ? words.last : nil].compactMap { $0?.first.map(String.init) }.joined().uppercased()
    }

    /// The line under a result: how far she is and what is left, or how long it is.
    static func detail(_ book: LibraryBook, place: ResumePosition?, isFinished: Bool) -> String {
        let summary = Phrasing.summary(chapterCount: book.chapterCount, totalSeconds: book.totalSeconds, isSingleFile: book.isSingleFile)
        let listened = Shelves.listened(book, place: place, isFinished: isFinished)
        guard !isFinished, listened > 0 else { return Phrasing.withFinished(summary, isFinished: isFinished) }
        return "\(Phrasing.listened(listened)) · \(Phrasing.duration(book.totalSeconds * (1 - listened))) left"
    }

    /// What the library calls a book whose author it does not know.
    private static let unknown = "Unknown"

    private static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespaces).folding(options: [.caseInsensitive], locale: nil)
    }
}
