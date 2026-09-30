import AudiobookifyKit
import SwiftUI

/// The full player, after the calm players of the listening apps: the cover on its
/// own colour, the chapter and the book, the time played and left, and one big
/// pause between fifteen seconds back and on. The cover swipes like the bar below.
struct PlayerSheet: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var dragging: Double?

    private var player: PhonePlayer { model.player }

    var body: some View {
        if let book = player.book {
            VStack(spacing: 22) {
                top(book)
                Spacer(minLength: 8)
                CoverArt(book: book, size: 300)
                    .swipeToSkip { direction in Task { await model.swipe(direction) } }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("playerCover")
                Spacer(minLength: 8)
                titles(book)
                progress
                controls
                bottomRow(book)
            }
            .padding(.horizontal, 24).padding(.vertical, 12)
            // Behind, not beside: a stretched cover must not set the screen's width.
            .background { CoverBackdrop(book: book, fillsScreen: true) }
            .environment(\.colorScheme, .dark)
            .presentationDragIndicator(.visible)
        }
    }

    private func top(_ book: LibraryBook) -> some View {
        HStack {
            Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 22, height: 22) }
                .buttonStyle(.glass).buttonBorderShape(.circle)
                .accessibilityLabel(Wording.close)
            Spacer()
            // Straight to any chapter of the book playing.
            Menu {
                ForEach(Array(player.queue.marks.enumerated()), id: \.offset) { index, mark in
                    Button(mark.title, systemImage: index == player.queue.current ? "speaker.wave.2" : "") { player.goToChapter(index) }
                }
            } label: { Image(systemName: "list.bullet").frame(width: 22, height: 22) }
                .buttonStyle(.glass).buttonBorderShape(.circle)
                .accessibilityLabel(Wording.chapters)
        }
    }

    private func titles(_ book: LibraryBook) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(book.title).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            Text(player.queue.currentMark?.title ?? "").font(.title2.weight(.semibold)).lineLimit(2)
                .accessibilityIdentifier("playerChapter")
            Text(book.author).font(.body).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var progress: some View {
        let shown = dragging ?? player.elapsed
        return VStack(spacing: 4) {
            Slider(value: Binding(get: { shown }, set: { dragging = $0 }), in: 0...max(player.chapterLength, 1)) { editing in
                if !editing, let value = dragging { player.seek(toElapsed: value); dragging = nil }
            }
            .tint(.white)
            .accessibilityLabel(Wording.whereYouAre)
            HStack {
                Text(Phrasing.position(elapsed: shown, length: 0))
                Spacer()
                Text(Phrasing.remaining(elapsed: shown, length: player.chapterLength))
            }
            .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
        }
    }

    private var controls: some View {
        HStack(spacing: 44) {
            Button { player.skip(by: -Skip.seconds) } label: { Image(systemName: "gobackward.15").font(.title) }
                .accessibilityLabel(Wording.back15)
            Button { player.isPlaying ? player.pause() : player.resume() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 30, weight: .semibold)).foregroundStyle(.black)
                    .frame(width: 76, height: 76)
                    .background(.white, in: Circle())
            }
            .accessibilityLabel(player.isPlaying ? Wording.pause : Wording.resume)
            Button { player.skip(by: Skip.seconds) } label: { Image(systemName: "goforward.15").font(.title) }
                .accessibilityLabel(Wording.forward15)
        }
        .buttonStyle(.plain).foregroundStyle(.white)
    }

    private func bottomRow(_ book: LibraryBook) -> some View {
        let favourite = model.listening.isFavourite(book)
        return HStack(spacing: 12) {
            Button(PlaybackRate.label(player.rate)) { player.cycleRate() }
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .buttonStyle(.glass)
                .accessibilityLabel("\(Wording.speedChip), \(PlaybackRate.label(player.rate))")
            Button { model.listening.setFavourite(!favourite, for: book) } label: {
                Image(systemName: BookScreen.favouriteIcon(isOn: favourite)).frame(width: 22, height: 22)
            }
            .buttonStyle(.glass).buttonBorderShape(.circle)
            .accessibilityLabel(BookScreen.favouriteName(isOn: favourite))
            if model.state(of: book) == .here {
                ShareLink(items: book.chapters.map(book.url(of:))) {
                    Image(systemName: "square.and.arrow.up").frame(width: 22, height: 22)
                }
                .buttonStyle(.glass).buttonBorderShape(.circle)
                .accessibilityLabel(Wording.send)
            }
            Spacer()
            Menu {
                Button(Wording.previous, systemImage: "backward.end") { player.previous() }
                Button(Wording.next, systemImage: "forward.end") { player.next() }.disabled(player.queue.next() == nil)
            } label: { Image(systemName: "ellipsis").frame(width: 22, height: 22) }
                .buttonStyle(.glass).buttonBorderShape(.circle)
                .accessibilityLabel(Wording.more)
        }
    }
}
