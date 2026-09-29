import AudiobookifyKit
import SwiftUI

enum BookScreen {
    static func primaryAction(hasPlace: Bool) -> String { hasPlace ? Wording.resume : Wording.play }
    static func showsPlayFromStart(hasPlace: Bool) -> Bool { hasPlace }
    /// A chapter whose length is not known says nothing rather than "under a minute".
    static func chapterDetail(_ chapter: LibraryChapter) -> String { chapter.seconds > 0 ? Phrasing.duration(chapter.seconds) : "" }
}

struct BookView: View {
    @Bindable var model: AppModel
    let opened: LibraryBook

    init(model: AppModel, book: LibraryBook) {
        self.model = model
        opened = book
    }

    private var book: LibraryBook { model.current(opened) }

    var body: some View {
        let book = book
        let hasPlace = model.player.hasPlace(in: book)
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(book.title).font(.title.weight(.bold))
                    Text(book.author).foregroundStyle(.secondary)
                    Text(Phrasing.summary(chapterCount: book.chapterCount, totalSeconds: book.totalSeconds,
                                          isSingleFile: book.isSingleFile)).foregroundStyle(.secondary)
                    // Where Play was tapped, not only in the list: whether the audio is here yet.
                    switch model.state(of: book) {
                    case .here: EmptyView()
                    case .inCloud: Label(Wording.inICloud, systemImage: "icloud").font(.footnote).foregroundStyle(.secondary)
                    case .downloading(let fraction): ProgressView(value: fraction) { Text(Wording.downloading).font(.footnote) }
                    }
                }
                Button {
                    Task { await model.play(book) }
                } label: {
                    Text(BookScreen.primaryAction(hasPlace: hasPlace)).font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
                if BookScreen.showsPlayFromStart(hasPlace: hasPlace) {
                    Button(Wording.playFromStart) { Task { await model.play(book, chapter: 0) } }.frame(maxWidth: .infinity)
                }
            }
            Section { BookActions(model: model, book: book) }
            if !book.isSingleFile {
                Section {
                    ForEach(Array(book.chapters.enumerated()), id: \.offset) { index, chapter in
                        Button { Task { await model.play(book, chapter: index) } } label: {
                            HStack {
                                Text("\(index + 1)").monospacedDigit().foregroundStyle(.secondary).frame(minWidth: 24, alignment: .trailing)
                                Text(chapter.title).foregroundStyle(.primary)
                                Spacer()
                                if model.player.bookID == book.id && model.player.queue.current == index {
                                    Image(systemName: "speaker.wave.2.fill").foregroundStyle(.tint)
                                        .accessibilityLabel(Wording.nowPlaying)
                                }
                                Text(Phrasing.withFinished(BookScreen.chapterDetail(chapter),
                                                           isFinished: model.listening.isFinished(chapter: chapter.file, of: book)))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions {
                            let heard = model.listening.isFinished(chapter: chapter.file, of: book)
                            Button(heard ? Wording.markChapterNotListened : Wording.markChapterListened) {
                                model.listening.setFinished(!heard, chapter: chapter.file, of: book)
                            }
                        }
                    }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The quieter things to do with a book, under Play: each a word, not a guess.
struct BookActions: View {
    @Bindable var model: AppModel
    let book: LibraryBook

    var body: some View {
        let favourite = model.listening.isFavourite(book)
        let heard = model.listening.isFinished(book)
        Button(favourite ? Wording.removeFavourite : Wording.addFavourite, systemImage: favourite ? "heart.fill" : "heart") {
            model.listening.setFavourite(!favourite, for: book)
        }
        Button(heard ? Wording.markNotListened : Wording.markListened, systemImage: heard ? "checkmark.circle.fill" : "checkmark.circle") {
            model.listening.setFinished(!heard, for: book)
        }
        if model.state(of: book) == .here {
            ShareLink(items: book.chapters.map(book.url(of:))) { Label(Wording.send, systemImage: "square.and.arrow.up") }
        } else {
            // Still in iCloud: Send fetches it first; the line under the title shows how far.
            Button(Wording.send, systemImage: "square.and.arrow.up") { _ = model.filesToSend(book) }
        }
        if model.location.isCloud && model.state(of: book) == .here {
            Button(Wording.removeDownload, systemImage: "icloud") { model.removeDownload(book) }
        }
    }
}
