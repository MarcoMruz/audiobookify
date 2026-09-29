import SwiftUI
import AudiobookifyKit

/// What is playing, and a way to pause it, wherever the reader is in the app.
struct NowPlayingBar: View {
    let model: ConversionModel
    let player: AudiobookPlayer

    var body: some View {
        HStack(spacing: 10) {
            Button {
                open()
            } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(ChapterActions.nowPlaying)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(player.queue.currentMark?.title ?? player.bookTitle)
                        .font(.callout)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(player.bookTitle)

            Button {
                player.isPlaying ? player.pause() : player.resume()
            } label: {
                Label(player.isPlaying ? ChapterActions.pause : ChapterActions.resume,
                      systemImage: player.isPlaying ? "pause.fill" : "play.fill")
                    .labelStyle(.iconOnly)
                    .frame(width: 22, height: 22)
            }
            .help(player.isPlaying ? ChapterActions.pause : ChapterActions.resume)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }

    /// Back to the page of what is playing: its chapter, or the whole audiobook.
    private func open() {
        guard let book = model.library.first(where: { $0.id == player.bookID }) else { return }
        model.selection = book.hasChaptersToShow
            ? .chapter(book: book, index: player.queue.current)
            : .book(book)
    }
}
