import AudiobookifyKit
import Foundation

/// One genre's audiobooks, in library order.
struct Shelf: Identifiable, Hashable {
    let name: String
    let books: [LibraryBook]
    var id: String { name }
}

/// Opening a shelf: its name only, so the page always shows the library as it is now.
struct ShelfRoute: Hashable {
    let name: String
}

/// The front page: the library on shelves, one per genre, in alphabetical order with Other last.
enum Shelves {
    static func shelves(_ library: [LibraryBook], chosen: (LibraryBook) -> String?) -> [Shelf] {
        let named = library.map { (book: $0, genre: genre(of: $0, chosen: chosen)) }
        // The first spelling of a genre names its shelf; "fantasy" joins "Fantasy".
        let names = named.reduce(into: [String: String]()) { names, entry in
            if let genre = entry.genre, names[key(genre)] == nil { names[key(genre)] = genre }
        }
        let known = names.values.sorted { $0.compare($1, locale: Locale(identifier: "sk")) == .orderedAscending }
            .map { name in Shelf(name: name, books: named.filter { $0.genre.map(key) == key(name) }.map(\.book)) }
        let other = named.filter { $0.genre == nil }.map(\.book)
        return known + (other.isEmpty ? [] : [Shelf(name: Wording.otherGenre, books: other)])
    }

    /// The genres she can put a book on: every shelf but Other.
    static func genres(_ library: [LibraryBook], chosen: (LibraryBook) -> String?) -> [String] {
        shelves(library, chosen: chosen).map(\.name).filter { $0 != Wording.otherGenre }
    }

    /// The genre she chose, else the one it was made with; nil when neither says.
    static func genre(of book: LibraryBook, chosen: (LibraryBook) -> String?) -> String? {
        [chosen(book), book.genre].compactMap { $0?.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty }
    }

    /// What she typed as a new genre, or nil when it is only spaces.
    static func named(_ text: String) -> String? {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    /// How much of the book is behind her place, from 0 to 1.
    static func listened(_ book: LibraryBook, place: ResumePosition?, isFinished: Bool) -> Double {
        if isFinished { return 1 }
        guard let place, book.totalSeconds > 0,
              let index = book.chapters.firstIndex(where: { $0.file == place.file }) else { return 0 }
        let before = book.chapters.prefix(index).reduce(0) { $0 + $1.seconds }
        return min(max((before + place.seconds) / book.totalSeconds, 0), 1)
    }

    /// The two hues of a shelf page's header, the same every time for its name.
    static func hues(for name: String) -> (top: Double, bottom: Double) {
        let top = CoverColor.placeholderHue(for: name)
        return (top, (top + 0.18).truncatingRemainder(dividingBy: 1))
    }

    private static func key(_ genre: String) -> String {
        genre.trimmingCharacters(in: .whitespaces).folding(options: [.caseInsensitive], locale: nil)
    }
}
