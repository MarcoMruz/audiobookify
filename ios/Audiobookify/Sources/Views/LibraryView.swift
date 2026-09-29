import AudiobookifyKit
import SwiftUI

/// One of the four lists. "Audiobooks" also holds making a new one and the books
/// being made; the others are that list, filtered.
struct LibraryView: View {
    @Bindable var model: AppModel
    var tab: LibraryTab = .all
    @State private var isChoosing = false

    var body: some View {
        let books = LibraryTabs.books(for: tab, in: model.library, isFinished: model.listening.isFinished,
                                      hasPlace: model.player.hasPlace, isFavourite: model.listening.isFavourite)
        List {
            if tab == .all { making }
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
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: model.importTypes) { result in
            if case .success(let url) = result { Task { await model.open(url) } }
        }
        .refreshable { model.refreshLibrary() }
    }

    /// Making a new audiobook, and the ones being made.
    @ViewBuilder
    private var making: some View {
            Section {
                Button { isChoosing = true } label: {
                    Label(Wording.makeAnAudiobook, systemImage: "plus.circle.fill")
                        .font(.title3.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
            if !model.queue.making.isEmpty {
                Section(Wording.makingNow) {
                    ForEach(model.queue.making) { job in
                        JobRow(job: job, status: model.queue.status(of: job)) { model.queue.stop(job.id) }
                    }
                }
            }
            if !model.queue.waiting.isEmpty {
                Section(Wording.waitingSection) {
                    ForEach(model.queue.waiting) { job in
                        JobRow(job: job, status: model.queue.status(of: job)) { model.queue.stop(job.id) }
                    }
                }
            }
            if !model.queue.finished.isEmpty {
                Section {
                    ForEach(model.queue.finished) { JobRow(job: $0, status: model.queue.status(of: $0), onStop: nil) }
                } header: {
                    HStack { Text(Wording.justFinished); Spacer(); Button(Wording.clear) { model.queue.clearFinished() } }
                }
            }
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
