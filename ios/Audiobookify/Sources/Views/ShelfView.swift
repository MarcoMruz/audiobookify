import AudiobookifyKit
import SwiftUI

/// All of one shelf.
struct ShelfView: View {
    @Bindable var model: AppModel
    let name: String

    var body: some View {
        BooksPage(model: model, name: name, books: Shelves.shelves(model.library, chosen: model.listening.chosenGenre)
            .first { $0.name == name }?.books ?? [])
    }
}

/// All of one author's audiobooks.
struct AuthorView: View {
    @Bindable var model: AppModel
    let name: String

    var body: some View {
        BooksPage(model: model, name: name, books: SearchResults.books(by: name, in: model.library))
    }
}

/// A header on the name's own two colours, then the books two by two.
struct BooksPage: View {
    @Bindable var model: AppModel
    let name: String
    let books: [LibraryBook]
    @State private var naming: LibraryBook?

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ShelfHeader(name: name, books: books)
                if books.isEmpty {
                    Text(Wording.nothingYet).foregroundStyle(.secondary).padding(.top, 40)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible())], spacing: 16) {
                    ForEach(books) { BookTile(model: model, book: $0, naming: $naming) }
                }
                .padding(20)
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        // The header says the name; the bar keeps only the way back.
        .toolbar(removing: .title)
        .newGenreAlert(for: $naming, model: model)
    }
}

/// The shelf's name and what is on it, in white on a gradient of its own two colours.
struct ShelfHeader: View {
    let name: String
    let books: [LibraryBook]

    var body: some View {
        let hues = Shelves.hues(for: name)
        VStack(spacing: 8) {
            Text(name).font(.largeTitle.weight(.bold)).multilineTextAlignment(.center)
            Text(Phrasing.shelf(bookCount: books.count, totalSeconds: books.reduce(0) { $0 + $1.totalSeconds }))
                .font(.subheadline).opacity(0.85)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20).padding(.top, 40).padding(.bottom, 36)
        .background {
            LinearGradient(colors: [Color(hue: hues.top, saturation: 0.55, brightness: 0.78),
                                    Color(hue: hues.bottom, saturation: 0.7, brightness: 0.38)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                // Up under the bar and past the top, so pulling down never shows a gap.
                .padding(.top, -600)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A book on its shelf's page, after Fable's library: the cover on a card, how far
/// she has listened under it, and a menu of what she can do with it.
struct BookTile: View {
    @Bindable var model: AppModel
    let book: LibraryBook
    @Binding var naming: LibraryBook?

    var body: some View {
        let finished = model.listening.isFinished(book)
        let listened = Shelves.listened(book, place: model.listening.position(for: book), isFinished: finished)
        VStack(alignment: .leading, spacing: 8) {
            NavigationLink(value: book) {
                Color.clear.aspectRatio(1, contentMode: .fit)
                    .overlay { GeometryReader { CoverArt(book: book, size: $0.size.width) } }
                    .overlay(alignment: .topLeading) { if finished { badge } }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(book.title), \(book.author)")
            .accessibilityValue(Phrasing.listened(listened))
            HStack {
                Text(Phrasing.listened(listened))
                    .font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(.green)
                    .accessibilityHidden(true)
                Spacer()
                Menu { BookMenuItems(model: model, book: book, naming: $naming) } label: {
                    Image(systemName: "ellipsis").font(.body.weight(.semibold)).foregroundStyle(.secondary)
                        .frame(width: 44, height: 28).contentShape(Rectangle())
                }
                .tint(.secondary)
                .accessibilityLabel(Wording.more)
            }
        }
        .padding(10)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 16, style: .continuous))
        .contextMenu { BookMenuItems(model: model, book: book, naming: $naming) }
    }

    private var badge: some View {
        Text(Wording.listenedTo.uppercased())
            .font(.caption2.weight(.bold)).foregroundStyle(.black)
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(.white, in: .rect(cornerRadius: 4))
            .padding(8)
    }
}
