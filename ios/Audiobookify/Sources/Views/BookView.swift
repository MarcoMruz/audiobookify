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

/// A book's page, after the audiobook pages of the big players: its cover on the
/// cover's own colour, the title, a row of small round actions with one big round
/// Play on the right, and the chapters below.
/// The bar names the book once its title on the page has scrolled under the bar.
enum BookTitleBar {
    static let coverTop: CGFloat = 8
    static let coverSize: CGFloat = 250
    static let spacing: CGFloat = 18
    /// How far the page has scrolled when the title's line is gone: cover, gap and one line of title.
    static let titleGone: CGFloat = coverTop + coverSize + spacing + 28

    static func showsTitle(scrolled: CGFloat) -> Bool { scrolled >= titleGone }
}

struct BookView: View {
    @Bindable var model: AppModel
    let opened: LibraryBook
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bops = 0
    @State private var naming: LibraryBook?
    @State private var titleInBar = false

    init(model: AppModel, book: LibraryBook) {
        self.model = model
        opened = book
    }

    private var book: LibraryBook { model.current(opened) }

    var body: some View {
        let book = book
        ScrollView {
            VStack(alignment: .leading, spacing: BookTitleBar.spacing) {
                CoverArt(book: book, size: BookTitleBar.coverSize).frame(maxWidth: .infinity).padding(.top, BookTitleBar.coverTop)
                VStack(alignment: .leading, spacing: 4) {
                    Text(book.title).font(.title2.weight(.bold))
                    Text(book.author).font(.subheadline)
                    Text(Phrasing.withFinished(Phrasing.summary(chapterCount: book.chapterCount, totalSeconds: book.totalSeconds,
                                                                isSingleFile: book.isSingleFile),
                                               isFinished: model.listening.isFinished(book)))
                        .font(.footnote).foregroundStyle(.secondary)
                    downloadLine(book)
                    genreLine(book)
                }
                actions(book)
                chapters(book)
            }
            .padding(.horizontal, 20).padding(.bottom, 24)
            // Exactly the screen's width: a fraction of a point wider let the page slide
            // sideways under a thumb that drifted while scrolling.
            .containerRelativeFrame(.horizontal)
        }
        .onScrollGeometryChange(for: Bool.self) { geometry in
            BookTitleBar.showsTitle(scrolled: geometry.contentOffset.y + geometry.contentInsets.top)
        } action: { _, shows in
            withAnimation(.easeInOut(duration: 0.2)) { titleInBar = shows }
        }
        .background(CoverBackdrop(book: book))
        .navigationTitle(titleInBar ? book.title : "")
        .navigationBarTitleDisplayMode(.inline)
        .newGenreAlert(for: $naming, model: model)
    }

    /// The shelf it is on; tapping it moves the book to another.
    private func genreLine(_ book: LibraryBook) -> some View {
        let genre = Shelves.genre(of: book, chosen: model.listening.chosenGenre) ?? Wording.otherGenre
        return GenreMenu(model: model, book: book, naming: $naming,
                         label: Label(genre, systemImage: "tag").font(.footnote.weight(.medium)))
            .padding(.top, 4)
            .accessibilityLabel("\(Wording.genre): \(genre)")
    }

    /// Whether the audio is here yet, under the title where Play is.
    @ViewBuilder
    private func downloadLine(_ book: LibraryBook) -> some View {
        switch model.state(of: book) {
        case .here: EmptyView()
        case .inCloud: Label(Wording.inICloud, systemImage: "icloud").font(.footnote).foregroundStyle(.secondary)
        case .downloading(let fraction): ProgressView(value: fraction) { Text(Wording.downloading).font(.footnote) }
        }
    }

    /// Small round actions on the left, the one big Play on the right.
    private func actions(_ book: LibraryBook) -> some View {
        let hasPlace = model.player.hasPlace(in: book)
        return HStack(spacing: 12) {
            BookActions(model: model, book: book)
            Menu {
                if hasPlace {
                    Button(Wording.playFromStart, systemImage: "backward.end") { Task { await model.play(book, chapter: 0) } }
                }
                if model.location.isCloud && model.state(of: book) == .here {
                    Button(Wording.removeDownload, systemImage: "icloud") { model.removeDownload(book) }
                }
            } label: {
                Image(systemName: "ellipsis").frame(width: 22, height: 22)
            }
            .buttonStyle(.glass).buttonBorderShape(.circle)
            .accessibilityLabel(Wording.more)
            Spacer()
            Button {
                bops += 1
                Task { await model.play(book) }
            } label: {
                Image(systemName: "play.fill").font(.title2).frame(width: 44, height: 44)
            }
            // Liquid Glass that swells and lights up under her finger, and bops when tapped.
            .buttonStyle(.glassProminent).buttonBorderShape(.circle)
            .accessibilityLabel(BookScreen.primaryAction(hasPlace: hasPlace))
            .keyframeAnimator(initialValue: CGFloat(1), trigger: bops) { button, scale in
                button.scaleEffect(scale)
            } keyframes: { _ in
                KeyframeTrack {
                    for scale in Bop.scales(reduceMotion: reduceMotion).dropFirst() {
                        SpringKeyframe(scale, duration: Bop.step)
                    }
                }
            }
        }
    }

    private func chapters(_ book: LibraryBook) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Wording.chapters).font(.headline).padding(.bottom, 6)
            // A joined book's chapters are marks in its one file: listened to as a whole book only.
            let joined = book.isSingleFile
            ForEach(Array(book.playableChapters.enumerated()), id: \.offset) { index, chapter in
                let heard = !joined && model.listening.isFinished(chapter: chapter.file, of: book)
                Button { Task { await model.play(book, chapter: index) } } label: {
                    HStack(spacing: 12) {
                        Text("\(index + 1)").monospacedDigit().foregroundStyle(.secondary).frame(minWidth: 22, alignment: .trailing)
                        Text(chapter.title).foregroundStyle(.primary).multilineTextAlignment(.leading)
                        Spacer()
                        if model.player.bookID == book.id && model.player.queue.current == index {
                            Image(systemName: "speaker.wave.2.fill").foregroundStyle(.tint).accessibilityLabel(Wording.nowPlaying)
                        }
                        Text(Phrasing.withFinished(BookScreen.chapterDetail(chapter), isFinished: heard))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    if !joined { Button(heard ? Wording.markChapterNotListened : Wording.markChapterListened,
                           systemImage: heard ? "checkmark.circle.badge.xmark" : "checkmark.circle") {
                        model.listening.setFinished(!heard, chapter: chapter.file, of: book)
                    } }
                }
                if index < book.playableChapters.count - 1 { Divider() }
            }
        }
    }
}

/// Favourite, listened to and send: small round glass buttons, filled when on.
struct BookActions: View {
    @Bindable var model: AppModel
    let book: LibraryBook

    var body: some View {
        let favourite = model.listening.isFavourite(book)
        let heard = model.listening.isFinished(book)
        Group {
            Button { model.listening.setFavourite(!favourite, for: book) } label: {
                Image(systemName: BookScreen.favouriteIcon(isOn: favourite)).frame(width: 22, height: 22)
            }
            .accessibilityLabel(BookScreen.favouriteName(isOn: favourite))
            Button { model.listening.setFinished(!heard, for: book) } label: {
                Image(systemName: BookScreen.listenedIcon(isOn: heard)).frame(width: 22, height: 22)
            }
            .accessibilityLabel(BookScreen.listenedName(isOn: heard))
            if model.state(of: book) == .here {
                ShareLink(items: book.chapters.map(book.url(of:))) {
                    Image(systemName: "square.and.arrow.up").frame(width: 22, height: 22)
                }
                .accessibilityLabel(Wording.send)
            } else {
                // Still in iCloud: Send fetches it first; the line under the title shows how far.
                Button { _ = model.filesToSend(book) } label: {
                    Image(systemName: "square.and.arrow.up").frame(width: 22, height: 22)
                }
                .accessibilityLabel(Wording.send)
            }
        }
        .buttonStyle(.glass).buttonBorderShape(.circle)
    }
}
