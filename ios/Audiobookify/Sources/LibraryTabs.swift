import AudiobookifyKit
import Foundation

/// The four lists along the bottom, in her order. Search is the separate button beside them.
enum LibraryTab: String, CaseIterable, Hashable {
    case all, notFinished, listenedTo, favourites

    var title: String {
        switch self {
        case .all: return Wording.libraryTitle
        case .notFinished: return Wording.notFinished
        case .listenedTo: return Wording.listenedTo
        case .favourites: return Wording.favourites
        }
    }

    /// The word under the tab's icon; the list's title can be longer.
    var tabLabel: String { self == .all ? Wording.allTab : title }

    var systemImage: String {
        switch self {
        case .all: return "books.vertical"
        case .notFinished: return "clock"
        case .listenedTo: return "checkmark.circle"
        case .favourites: return "heart"
        }
    }

    /// What an empty list says, and how books get there.
    var emptyTitle: String {
        switch self {
        case .all: return Wording.nothingYet
        case .notFinished: return Wording.nothingNotFinished
        case .listenedTo: return Wording.nothingListened
        case .favourites: return Wording.noFavourites
        }
    }

    var emptyHint: String {
        switch self {
        case .all: return Wording.nothingYetHint
        case .notFinished: return Wording.nothingNotFinishedHint
        case .listenedTo: return Wording.nothingListenedHint
        case .favourites: return Wording.noFavouritesHint
        }
    }
}

enum LibraryTabs {
    /// The books a tab lists, in library order. "Not finished" puts the books she has
    /// started first, then those not started yet.
    static func books(for tab: LibraryTab, in library: [LibraryBook], isFinished: (LibraryBook) -> Bool,
                      hasPlace: (LibraryBook) -> Bool, isFavourite: (LibraryBook) -> Bool) -> [LibraryBook] {
        switch tab {
        case .all: return library
        case .notFinished:
            let open = library.filter { !isFinished($0) }
            return open.filter(hasPlace) + open.filter { !hasPlace($0) }
        case .listenedTo: return library.filter(isFinished)
        case .favourites: return library.filter(isFavourite)
        }
    }

    /// Titles and authors, without minding case or accents: "sol" finds "Soľ".
    static func search(_ query: String, in books: [LibraryBook]) -> [LibraryBook] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return books }
        return books.filter { book in
            let text = book.title + " " + book.author
            return words.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }
}

/// Which tab is showing: one of the four lists, or search.
enum MainTab: Hashable {
    case list(LibraryTab), search

    /// Only the selected tab shows its word; four words side by side are squashed.
    func visibleText(selected: MainTab) -> String? {
        guard self == selected, case .list(let tab) = self else { return nil }
        return tab.tabLabel
    }

    /// What VoiceOver says, whether or not the word is showing.
    var spokenName: String {
        switch self {
        case .list(let tab): return tab.tabLabel
        case .search: return "Search"
        }
    }
}
