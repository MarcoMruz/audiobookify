import AudiobookifyKit
import Foundation

/// Swiping the now-playing bar: left for what comes next, right for what came before.
/// Chapters first; past the ends of the book, the neighbouring book in the library.
enum Swipe: Equatable {
    enum Direction: Equatable { case next, previous }
    enum Target: Equatable { case chapter(Int), book(LibraryBook), none }

    /// How far the finger must travel before a drag counts, in points.
    static let threshold: Double = 60

    static func direction(forDrag width: Double) -> Direction? {
        if width <= -threshold { return .next }
        if width >= threshold { return .previous }
        return nil
    }

    /// The library as she sees it: favourites first, then the rest.
    static func order(_ books: [LibraryBook], isFavourite: (LibraryBook) -> Bool) -> [LibraryBook] {
        let sections = LibraryScreen.sections(books: books, isFavourite: isFavourite)
        return sections.favourites + sections.others
    }

    static func target(_ direction: Direction, queue: PlaybackQueue, playing book: LibraryBook,
                       library: [LibraryBook]) -> Target {
        switch direction {
        case .next:
            if let next = queue.next() { return .chapter(next) }
        case .previous:
            if queue.current > 0 { return .chapter(queue.current - 1) }
        }
        // Books are told apart by folder: two copies of one book share its id.
        guard let here = library.firstIndex(where: { $0.folder == book.folder }) else { return .none }
        let there = direction == .next ? here + 1 : here - 1
        return library.indices.contains(there) ? .book(library[there]) : .none
    }
}
