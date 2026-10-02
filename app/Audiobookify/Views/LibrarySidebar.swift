import SwiftUI
import AudiobookifyKit

/// The list of finished audiobooks, plus the way to make another.
struct LibrarySidebar: View {
    @Bindable var model: ConversionModel
    let listening: ListeningStore

    /// Which audiobooks are showing their chapters, by folder. Opening one is a
    /// view's business, not the converter's, so it lives here and is forgotten
    /// when the window closes.
    @State private var opened: Set<String> = []

    private var favourites: [SidecarEvent.Library.Book] {
        model.library.filter(listening.isFavourite)
    }

    private var others: [SidecarEvent.Library.Book] {
        model.library.filter { !listening.isFavourite($0) }
    }

    @ViewBuilder
    private func row(for book: SidecarEvent.Library.Book) -> some View {
        if book.hasChaptersToShow {
            OpenedBook(book: book, model: model, listening: listening, isOpen: isOpen(book))
        } else {
            LibraryRow(book: book, isFinished: listening.isFinished(book))
                .tag(LibrarySelection.book(book))
        }
    }

    private func isOpen(_ book: SidecarEvent.Library.Book) -> Binding<Bool> {
        Binding(
            get: { opened.contains(book.id) },
            set: { wanted in
                if wanted { opened.insert(book.id) } else { opened.remove(book.id) }
            })
    }

    var body: some View {
        List(selection: $model.selection) {
            Section {
                Button {
                    model.showNewConversion()
                } label: {
                    Label("Make an audiobook", systemImage: "plus.circle.fill")
                        .font(.body.weight(.medium))
                }
                .buttonStyle(.plain)
                .padding(.vertical, 2)
            }

            // Three separate sections, because "being made" and "waiting to
            // be made" are different things to the reader. Lumping a queued
            // book under "Making now" reads as a stalled conversion.
            if !model.activeJobs.isEmpty {
                Section("Making now") {
                    ForEach(model.activeJobs) { job in
                        JobRow(job: job, fromPhone: model.isFromPhone(job)) { model.stop(job) }
                    }
                }
            }

            if !model.waitingJobs.isEmpty {
                Section("Waiting") {
                    let places = ConversionModel.placesInLine(model.waitingJobs)
                    ForEach(Array(model.waitingJobs.enumerated()),
                            id: \.element.id) { index, job in
                        JobRow(job: job, placeInLine: places[index], fromPhone: model.isFromPhone(job)) {
                            model.stop(job)
                        }
                    }
                }
            }

            if !model.finishedJobs.isEmpty {
                Section {
                    ForEach(model.finishedJobs) { job in
                        JobRow(job: job, fromPhone: model.isFromPhone(job)) { model.stop(job) }
                    }
                } header: {
                    HStack {
                        Text("Just finished")
                        Spacer()
                        Button("Clear") { model.clearFinishedJobs() }
                            .buttonStyle(.link)
                            .font(.caption)
                    }
                }
            }

            // A favourite moves up here rather than showing twice: one row per
            // audiobook keeps the list's selection unambiguous.
            if !favourites.isEmpty {
                Section(ChapterActions.favourites) {
                    ForEach(favourites) { book in row(for: book) }
                }
            }

            Section("My audiobooks") {
                if model.library.isEmpty {
                    Text("Nothing here yet.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else if others.isEmpty {
                    Text("All of them are in your favourites.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(others) { book in row(for: book) }
                }
            }
        }
        .listStyle(.sidebar)
        .contextMenu(forSelectionType: LibrarySelection.self) { chosen in
            // Only for a book's own row: on a chapter it would read as
            // favouriting that chapter, and favourites are for whole books.
            if case .book(let book)? = chosen.first {
                FavouriteMenuItem(book: book, listening: listening)
            }
        }
        .navigationTitle("Audiobooks")
    }
}

/// An audiobook made of chapters: the book itself, and its chapters under it.
///
/// The rows are laid out by hand rather than with `DisclosureGroup`, which does
/// not let its own label be a selectable row — and the reader needs to be able
/// to get back to the whole audiobook, which is where Apple Books and sharing
/// the lot still live.
private struct OpenedBook: View {
    let book: SidecarEvent.Library.Book
    @Bindable var model: ConversionModel
    let listening: ListeningStore
    @Binding var isOpen: Bool

    var body: some View {
        HStack(spacing: 6) {
            Button {
                isOpen.toggle()
            } label: {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                    .frame(width: 12)
            }
            .buttonStyle(.plain)

            LibraryRow(book: book, isFinished: listening.isFinished(book))
        }
        .contentShape(Rectangle())
        // This row is not one of the list's selections, so the list's own menu
        // never sees it; it carries its own.
        .contextMenu { FavouriteMenuItem(book: book, listening: listening) }
        .onTapGesture {
            // Opening a book lands on its first chapter: that is the thing the
            // reader can act on, and an audiobook they cannot see inside is
            // what sent them here.
            isOpen = true
            model.choose(book)
        }
        .listRowBackground(isWholeBookOpen ? Color.accentColor.opacity(0.15)
                                           : Color.clear)

        if isOpen {
            // By place, not file: a joined book's chapters all share its one file.
            ForEach(Array(book.playableChapters.enumerated()), id: \.offset) { index, chapter in
                ChapterRow(chapter: chapter, number: index + 1,
                           isFinished: listening.isFinished(chapter: chapter.file, of: book))
                    .tag(LibrarySelection.chapter(book: book, index: index))
            }
        }
    }

    /// The whole audiobook is what the detail pane is showing. The row is
    /// highlighted by hand because it is not one of the list's own selections:
    /// tapping it always opens a chapter instead.
    private var isWholeBookOpen: Bool {
        model.selection == .book(book)
    }
}

private struct ChapterRow: View {
    let chapter: SidecarEvent.Library.Book.Chapter
    let number: Int
    let isFinished: Bool

    var body: some View {
        HStack(spacing: 10) {
            Text("\(number)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 16, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
                Text(chapter.title)
                    .lineLimit(1)
                Text(Phrasing.withFinished(Phrasing.duration(chapter.seconds),
                                                isFinished: isFinished))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 1)
        .padding(.leading, 14)
    }
}

private struct LibraryRow: View {
    let book: SidecarEvent.Library.Book
    let isFinished: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: book.isSingleFile ? "book.closed.fill" : "folder.fill")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(book.title)
                    .lineLimit(1)
                Text(Phrasing.withFinished(Phrasing.summary(book),
                                                isFinished: isFinished))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct FavouriteMenuItem: View {
    let book: SidecarEvent.Library.Book
    let listening: ListeningStore

    var body: some View {
        let favourite = listening.isFavourite(book)
        Button(favourite ? ChapterActions.removeFavourite : ChapterActions.addFavourite) {
            listening.setFavourite(!favourite, for: book)
        }
    }
}
