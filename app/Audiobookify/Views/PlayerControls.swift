import SwiftUI
import AudiobookifyKit

/// Previous, pause or continue, next — for the audiobook on show.
///
/// Until this audiobook -- or on a chapter's page, this chapter -- is playing,
/// one button starts it. The keyboard shortcuts live in the Listening menu, so
/// they work from every screen and exist exactly once.
struct PlayerControls: View {
    let book: SidecarEvent.Library.Book
    /// The chapter on show, or `nil` for the whole audiobook.
    let chapter: Int?
    let player: AudiobookPlayer

    /// Where the reader is dragging to. While set, the bar follows her hand
    /// rather than the clock, and the jump happens when she lets go.
    @State private var dragged: Double?
    @State private var isDragging = false

    /// A joined file with no chapter markers is one long chapter: nothing to
    /// skip to, so no buttons that would do nothing.
    private var hasChapters: Bool { player.queue.marks.count > 1 }

    var body: some View {
        if isActive {
            controls
        } else if chapter == nil && player.hasPlace(in: book) {
            // Where she stopped, here or on her iPhone, is the one big button.
            VStack(spacing: 8) {
                Button { Task { await player.continueListening(book) } } label: {
                    Label(ChapterActions.resume, systemImage: "play.fill").frame(minWidth: 160)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                Button(ChapterActions.playFromStart) { Task { await player.play(book, chapter: 0) } }
                    .buttonStyle(.link)
            }
        } else {
            Button {
                Task { await player.play(book, chapter: chapter ?? 0) }
            } label: {
                Label(chapter == nil ? ChapterActions.playFromStart : ChapterActions.playChapter,
                      systemImage: "play.fill")
                    .frame(minWidth: 160)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
        }
    }

    /// Showing the controls, not the start button. On a chapter's own page that
    /// means this chapter is the one playing; on the whole audiobook, any of it.
    private var isActive: Bool {
        guard player.isPlaying(book) else { return false }
        guard let chapter, !book.isSingleFile else { return true }
        return player.isCurrent(book, chapter: chapter)
    }

    private var position: Binding<Double> {
        // The arrow keys and VoiceOver change the slider without a drag, so
        // there is no letting go to wait for: those jump straight away.
        Binding(get: { dragged ?? min(player.elapsed, player.chapterLength) },
                set: { value in
                    if isDragging { dragged = value } else { player.seek(toElapsed: value) }
                })
    }

    private var controls: some View {
        VStack(spacing: 10) {
            if chapter == nil || book.isSingleFile, let mark = player.queue.currentMark,
               player.queue.marks.count > 1 {
                Text(mark.title)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
            }

            HStack(spacing: 18) {
                if hasChapters {
                    Button(action: player.previous) {
                        Label(ChapterActions.previous, systemImage: "backward.end.fill")
                            .labelStyle(.iconOnly)
                    }
                    .help(ChapterActions.previous)
                }

                Button {
                    player.isPlaying ? player.pause() : player.resume()
                } label: {
                    Label(player.isPlaying ? ChapterActions.pause : ChapterActions.resume,
                          systemImage: player.isPlaying ? "pause.fill" : "play.fill")
                        .frame(minWidth: 110)
                }
                .buttonStyle(.borderedProminent)

                if hasChapters {
                    Button(action: player.next) {
                        Label(ChapterActions.next, systemImage: "forward.end.fill")
                            .labelStyle(.iconOnly)
                    }
                    .help(ChapterActions.next)
                    .disabled(player.queue.next() == nil)
                }
            }
            .controlSize(.large)

            Slider(value: position, in: 0...max(player.chapterLength, 1)) { editing in
                isDragging = editing
                if !editing, let dragged {
                    player.seek(toElapsed: dragged)
                    self.dragged = nil
                }
            }
            .disabled(player.chapterLength <= 0)
            .accessibilityLabel(ChapterActions.whereYouAre)
            .frame(maxWidth: 320)
            Text(Phrasing.position(elapsed: dragged ?? player.elapsed,
                                          length: player.chapterLength))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }
}
