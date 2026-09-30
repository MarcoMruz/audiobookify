import AudiobookifyKit
import SwiftUI

/// What is playing, on every screen. The whole bar opens the full player; only
/// the pause button does something else, and a swipe moves between chapters.
struct MiniPlayer: View {
    @Bindable var player: PhonePlayer
    let onOpen: () -> Void
    let onSwipe: (Swipe.Direction) -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(player.queue.currentMark?.title ?? "").font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(player.book?.title ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: Wording.nowPlaying, onOpen)
            Button { player.isPlaying ? player.pause() : player.resume() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title2).frame(width: 44, height: 44)
            }
            .accessibilityLabel(player.isPlaying ? Wording.pause : Wording.resume)
        }
        .padding(.horizontal, 16)
        // Fills the tab bar's accessory, so every part of the glass takes the tap and swipe.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The padding and the gaps are part of the bar too, not only its words.
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .swipeToSkip(onSwipe)
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nowPlayingBar")
    }
}
