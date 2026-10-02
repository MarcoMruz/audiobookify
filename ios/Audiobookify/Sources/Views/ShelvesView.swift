import AudiobookifyKit
import SwiftUI

/// The front page, after Spotify's audiobooks: making a new one, then a row of covers
/// for each genre. A shelf's name opens all of it.
struct ShelvesView: View {
    @Bindable var model: AppModel
    @State private var isChoosing = false
    @State private var naming: LibraryBook?

    var body: some View {
        let shelves = Shelves.shelves(model.library, chosen: model.listening.chosenGenre)
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                MakingPanel(model: model, isChoosing: $isChoosing)
                if model.isWaitingForLibrary {
                    LibraryLoadingView()
                } else if shelves.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Wording.nothingYet)
                        Text(Wording.nothingYetHint).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 20)
                }
                ForEach(shelves) { ShelfRow(model: model, shelf: $0, naming: $naming) }
            }
            .padding(.vertical, 12)
        }
        .navigationTitle(Wording.libraryTitle)
        .navigationDestination(for: ShelfRoute.self) { ShelfView(model: model, name: $0.name) }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: model.importTypes) { result in
            if case .success(let url) = result { Task { await model.open(url) } }
        }
        .refreshable { model.refreshLibrary() }
        .newGenreAlert(for: $naming, model: model)
    }
}

/// One genre: its name with a way into the whole shelf, and its covers side by side.
struct ShelfRow: View {
    @Bindable var model: AppModel
    let shelf: Shelf
    @Binding var naming: LibraryBook?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            NavigationLink(value: ShelfRoute(name: shelf.name)) {
                HStack(spacing: 6) {
                    Text(shelf.name).font(.title2.weight(.bold))
                    Image(systemName: "chevron.right").font(.headline).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(shelf.books) { book in
                        NavigationLink(value: book) { ShelfBookCard(book: book) }
                            .buttonStyle(.plain)
                            .contextMenu { BookMenuItems(model: model, book: book, naming: $naming) }
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 20)
                // Room for the covers' shadow, which the row would otherwise cut off.
                .padding(.vertical, 8)
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
        }
    }
}

/// A cover with its title and author under it.
struct ShelfBookCard: View {
    static let width: CGFloat = 140
    let book: LibraryBook

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CoverArt(book: book, size: Self.width)
            Text(book.title).font(.subheadline.weight(.semibold)).lineLimit(2)
            Text(book.author).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(width: Self.width, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Making a new audiobook, and the ones being made, above the shelves.
struct MakingPanel: View {
    @Bindable var model: AppModel
    @Binding var isChoosing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Button { isChoosing = true } label: {
                Label(Wording.makeAnAudiobook, systemImage: "plus.circle.fill")
                    .font(.title3.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            if !model.queue.making.isEmpty {
                jobs(Wording.makingNow, model.queue.making, canStop: true)
            }
            if !model.queue.waiting.isEmpty {
                jobs(Wording.waitingSection, model.queue.waiting, canStop: true)
            }
            if !model.queue.finished.isEmpty {
                jobs(Wording.justFinished, model.queue.finished, canStop: false) {
                    Button(Wording.clear) { model.queue.clearFinished() }.font(.subheadline)
                }
            }
        }
        .padding(.horizontal, 20)
    }

    private func jobs(_ title: String, _ jobs: [ConversionQueue.Job], canStop: Bool,
                      @ViewBuilder trailing: () -> some View = { EmptyView() }) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { Text(title).font(.headline); Spacer(); trailing() }
            VStack(spacing: 0) {
                ForEach(jobs) { job in
                    JobRow(job: job, status: model.queue.status(of: job), onStop: canStop ? { model.stop(job.id) } : nil)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                    if job.id != jobs.last?.id { Divider().padding(.leading, 16) }
                }
            }
            .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 16, style: .continuous))
        }
    }
}
