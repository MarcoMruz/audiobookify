import AudiobookifyKit
import SwiftUI

struct PlayerSheet: View {
    @Bindable var player: PhonePlayer
    @State private var dragging: Double?

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            VStack(spacing: 6) {
                Text(player.queue.currentMark?.title ?? "").font(.title2.weight(.semibold)).multilineTextAlignment(.center)
                Text(player.book?.title ?? "").foregroundStyle(.secondary)
                Text(Phrasing.chapterPlace(number: player.queue.current + 1, of: player.queue.marks.count))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            VStack(spacing: 4) {
                Slider(value: Binding(get: { dragging ?? player.elapsed }, set: { dragging = $0 }),
                       in: 0...max(player.chapterLength, 1)) { editing in
                    if !editing, let value = dragging { player.seek(toElapsed: value); dragging = nil }
                }
                .accessibilityLabel(Wording.whereYouAre)
                Text(Phrasing.position(elapsed: dragging ?? player.elapsed, length: player.chapterLength))
                    .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            }
            HStack(spacing: 32) {
                labelled(Wording.previous, "backward.end.fill") { player.previous() }
                labelled(player.isPlaying ? Wording.pause : Wording.resume,
                         player.isPlaying ? "pause.circle.fill" : "play.circle.fill", large: true) {
                    player.isPlaying ? player.pause() : player.resume()
                }
                labelled(Wording.next, "forward.end.fill") { player.next() }.disabled(player.queue.next() == nil)
            }
            Spacer()
        }
        .padding(24)
        .presentationDragIndicator(.visible)
    }

    /// Icons with their words under them: nothing she has to guess.
    private func labelled(_ title: String, _ symbol: String, large: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(large ? .system(size: 64) : .title)
                Text(title).font(.caption)
            }
            .frame(minWidth: 88)
        }
        .buttonStyle(.plain)
    }
}
