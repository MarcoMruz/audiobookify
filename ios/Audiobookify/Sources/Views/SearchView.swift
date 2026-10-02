import AudiobookifyKit
import SwiftUI

/// Search, laid out after ElevenReader with Spotify Kids' sections: the authors who
/// match, then the audiobooks, each under its own heading.
struct SearchView: View {
    @Bindable var model: AppModel
    let query: String
    /// The query "See all authors" was tapped for; typing something else folds them again.
    @State private var allAuthorsFor: String?
    @State private var naming: LibraryBook?

    var body: some View {
        let authors = SearchResults.authors(query, in: model.library)
        let shown = allAuthorsFor == query ? authors : Array(authors.prefix(SearchResults.shownAuthors))
        let books = LibraryTabs.search(query, in: model.library)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if !authors.isEmpty {
                    heading(Wording.authors)
                    ForEach(shown) { author in
                        NavigationLink(value: AuthorRoute(name: author.name)) { AuthorRow(author: author) }
                            .buttonStyle(.plain)
                    }
                    if shown.count < authors.count {
                        Button(Wording.seeAllAuthors) { allAuthorsFor = query }
                            .font(.subheadline.weight(.semibold)).padding(.top, 8)
                    }
                }
                if !books.isEmpty {
                    heading(Wording.libraryTitle)
                    ForEach(books) { book in
                        NavigationLink(value: book) {
                            SearchBookRow(book: book, detail: SearchResults.detail(book, place: model.listening.position(for: book),
                                                                                   isFinished: model.listening.isFinished(book)))
                        }
                        .buttonStyle(.plain)
                        .contextMenu { BookMenuItems(model: model, book: book, naming: $naming) }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 24)
        }
        .overlay {
            if model.isWaitingForLibrary {
                LibraryLoadingView()
            } else if authors.isEmpty && books.isEmpty && !query.trimmingCharacters(in: .whitespaces).isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .navigationTitle(Wording.libraryTitle)
        .navigationDestination(for: AuthorRoute.self) { AuthorView(model: model, name: $0.name) }
        .newGenreAlert(for: $naming, model: model)
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.title3.weight(.bold)).padding(.top, 24).padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
    }
}

/// An author: their initials on a circle of their own colours, their name, and what is theirs.
struct AuthorRow: View {
    let author: AuthorResult

    var body: some View {
        let hues = Shelves.hues(for: author.name)
        HStack(spacing: 16) {
            Text(SearchResults.initials(author.name))
                .font(.title3.weight(.bold)).foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background(LinearGradient(colors: [Color(hue: hues.top, saturation: 0.55, brightness: 0.78),
                                                    Color(hue: hues.bottom, saturation: 0.7, brightness: 0.45)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing), in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(author.name).font(.headline)
                Text(Phrasing.shelf(bookCount: author.books.count, totalSeconds: author.books.reduce(0) { $0 + $1.totalSeconds }))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// An audiobook found: its cover on a soft tile, then title, author, and how far she is.
struct SearchBookRow: View {
    let book: LibraryBook
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            CoverArt(book: book, size: 72)
                .padding(10)
                .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(book.title).font(.headline).lineLimit(2)
                Text(book.author).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.top, 6)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
