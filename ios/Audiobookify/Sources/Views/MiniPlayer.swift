import AudiobookifyKit
import SwiftUI

struct MiniPlayer: View {
    @Bindable var player: PhonePlayer
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(player.queue.currentMark?.title ?? "").font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(player.book?.title ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            Button { player.isPlaying ? player.pause() : player.resume() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title2).frame(width: 44, height: 44)
            }
            .accessibilityLabel(player.isPlaying ? Wording.pause : Wording.resume)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(.regularMaterial)
    }
}
