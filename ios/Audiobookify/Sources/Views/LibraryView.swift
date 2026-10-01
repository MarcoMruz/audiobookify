import AudiobookifyKit
import SwiftUI

/// One of the lists after the shelves: the library, filtered.
struct LibraryView: View {
    @Bindable var model: AppModel
    var tab: LibraryTab = .all

    var body: some View {
        let books = LibraryTabs.books(for: tab, in: model.library, isFinished: model.listening.isFinished,
                                      hasPlace: model.player.hasPlace, isFavourite: model.listening.isFavourite)
        List {
            Section {
                if books.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tab.emptyTitle)
                        Text(tab.emptyHint).foregroundStyle(.secondary)
                    }
                }
                ForEach(books) { row($0) }
            }
        }
        .navigationTitle(tab.title)
        .refreshable { model.refreshLibrary() }
    }

    private func row(_ book: LibraryBook) -> some View {
        let favourite = model.listening.isFavourite(book)
        return NavigationLink(value: book) {
            BookRow(book: book, state: model.state(of: book), isFinished: model.listening.isFinished(book))
        }
        .contextMenu {
            Button(favourite ? Wording.removeFavourite : Wording.addFavourite, systemImage: favourite ? "heart.slash" : "heart") {
                model.listening.setFavourite(!favourite, for: book)
            }
            if model.location.isCloud {
                Button(Wording.keepOnPhone, systemImage: "arrow.down.circle") { model.keepOnPhone(book) }
                Button(Wording.removeDownload, systemImage: "icloud") { model.removeDownload(book) }
            }
        }
    }
}

/// One audiobook in the list: its title, its length, and whether it is on this iPhone.
struct BookRow: View {
    let book: LibraryBook
    let state: DownloadState
    var isFinished = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(book.title).font(.headline)
            Text(Phrasing.withFinished(Phrasing.summary(chapterCount: book.chapterCount, totalSeconds: book.totalSeconds,
                                                        isSingleFile: book.isSingleFile), isFinished: isFinished))
                .font(.subheadline).foregroundStyle(.secondary)
            switch state {
            case .here:
                EmptyView()
            case .inCloud:
                Label(Wording.inICloud, systemImage: "icloud").font(.footnote).foregroundStyle(.secondary)
            case .downloading(let fraction):
                ProgressView(value: fraction) { Text(Wording.downloading).font(.footnote) }
            }
        }
    }
}

/// Favourites first, then everything else; a book is in one list only.
enum LibraryScreen {
    static func sections(books: [LibraryBook], isFavourite: (LibraryBook) -> Bool)
        -> (favourites: [LibraryBook], others: [LibraryBook]) {
        (books.filter(isFavourite), books.filter { !isFavourite($0) })
    }
}
