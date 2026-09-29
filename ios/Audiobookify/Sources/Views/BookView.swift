import AudiobookifyKit
import SwiftUI

/// The little bounce of the big button when tapped: a squeeze, a small overshoot, then back.
enum Bop {
    static func scales(reduceMotion: Bool) -> [CGFloat] { reduceMotion ? [1] : [1, 0.94, 1.05, 1] }
    static let step = 0.09
}

enum BookScreen {
    static func primaryAction(hasPlace: Bool) -> String { hasPlace ? Wording.resume : Wording.play }
    static func showsPlayFromStart(hasPlace: Bool) -> Bool { hasPlace }
    /// A chapter whose length is not known says nothing rather than "under a minute".
    /// The corner icons: filled when on, so the state shows without words.
    static func favouriteIcon(isOn: Bool) -> String { isOn ? "heart.fill" : "heart" }
    static func listenedIcon(isOn: Bool) -> String { isOn ? "checkmark.circle.fill" : "checkmark.circle" }
    /// What each does, for VoiceOver and a long press.
    static func favouriteName(isOn: Bool) -> String { isOn ? Wording.removeFavourite : Wording.addFavourite }
    static func listenedName(isOn: Bool) -> String { isOn ? Wording.markNotListened : Wording.markListened }

    static func chapterDetail(_ chapter: LibraryChapter) -> String { chapter.seconds > 0 ? Phrasing.duration(chapter.seconds) : "" }
}

struct BookView: View {
    @Bindable var model: AppModel
    let opened: LibraryBook
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bops = 0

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
                    bops += 1
                    Task { await model.play(book) }
                } label: {
                    Text(BookScreen.primaryAction(hasPlace: hasPlace)).font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }
                // Liquid Glass that swells and lights up under her finger, and bops when tapped.
                .buttonStyle(.glassProminent).controlSize(.large)
                .keyframeAnimator(initialValue: CGFloat(1), trigger: bops) { button, scale in
                    button.scaleEffect(scale)
                } keyframes: { _ in
                    KeyframeTrack {
                        for scale in Bop.scales(reduceMotion: reduceMotion).dropFirst() {
                            SpringKeyframe(scale, duration: Bop.step)
                        }
                    }
                }
                if BookScreen.showsPlayFromStart(hasPlace: hasPlace) {
                    Button(Wording.playFromStart) { Task { await model.play(book, chapter: 0) } }.frame(maxWidth: .infinity)
                }
            }
            if model.location.isCloud && model.state(of: book) == .here {
                Section {
                    Button(Wording.removeDownload, systemImage: "icloud") { model.removeDownload(book) }
                }
            }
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
        .toolbar { ToolbarItemGroup(placement: .topBarTrailing) { BookActions(model: model, book: book) } }
    }
}

/// Favourite, listened to and send, as icons in the top-right corner.
struct BookActions: View {
    @Bindable var model: AppModel
    let book: LibraryBook

    var body: some View {
        let favourite = model.listening.isFavourite(book)
        let heard = model.listening.isFinished(book)
        Button { model.listening.setFavourite(!favourite, for: book) } label: {
            Image(systemName: BookScreen.favouriteIcon(isOn: favourite))
        }
        .accessibilityLabel(BookScreen.favouriteName(isOn: favourite))
        Button { model.listening.setFinished(!heard, for: book) } label: {
            Image(systemName: BookScreen.listenedIcon(isOn: heard))
        }
        .accessibilityLabel(BookScreen.listenedName(isOn: heard))
        if model.state(of: book) == .here {
            ShareLink(items: book.chapters.map(book.url(of:))) { Image(systemName: "square.and.arrow.up") }
                .accessibilityLabel(Wording.send)
        } else {
            // Still in iCloud: Send fetches it first; the line under the title shows how far.
            Button { _ = model.filesToSend(book) } label: { Image(systemName: "square.and.arrow.up") }
                .accessibilityLabel(Wording.send)
        }
    }
}
