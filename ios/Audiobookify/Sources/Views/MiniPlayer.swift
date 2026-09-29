import AudiobookifyKit
import SwiftUI

/// What is playing, on every screen. The whole bar opens the full player; only
/// the pause button does something else. Swiped left it goes on (the next chapter,
/// or the next book), swiped right it goes back.
struct MiniPlayer: View {
    @Bindable var player: PhonePlayer
    let onOpen: () -> Void
    let onSwipe: (Swipe.Direction) -> Void
    /// Where her finger has dragged the bar; it springs back when she lets go.
    @State private var drag: CGFloat = 0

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
        .offset(x: drag)
        // The padding and the gaps are part of the bar too, not only its words.
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .gesture(DragGesture(minimumDistance: 20)
            .onChanged { value in
                // Mostly sideways only: a drag up or down is not a swipe.
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                drag = value.translation.width / 2
            }
            .onEnded { value in
                withAnimation(.spring(duration: 0.3)) { drag = 0 }
                guard abs(value.translation.width) > abs(value.translation.height),
                      let direction = Swipe.direction(forDrag: value.translation.width) else { return }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                onSwipe(direction)
            })
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nowPlayingBar")
        // Swiping is not available to VoiceOver; the same moves are actions on the bar.
        .accessibilityAction(named: Wording.next) { onSwipe(.next) }
        .accessibilityAction(named: Wording.previous) { onSwipe(.previous) }
    }
}
