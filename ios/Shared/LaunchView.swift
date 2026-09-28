import AudiobookifyKit
import SwiftUI

/// The mark as the app opens. It begins exactly as the still launch screen
/// (same colour, same image, same place), so the hand-over is invisible; then
/// the bars dip and the whole thing fades into the app.
struct LaunchView: View {
    let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    /// The launch image is 1024 px at 3x.
    private let side: CGFloat = 1024.0 / 3

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSince(start)
            ZStack {
                Color("LaunchBackground")
                mark(at: t)
            }
            .opacity(LaunchTimeline.opacity(at: t, reduceMotion: reduceMotion))
        }
        // The launch screen centres its image on the whole screen, not the
        // safe area; so does this.
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            try? await Task.sleep(for: .seconds(LaunchTimeline.duration))
            onFinished()
        }
    }

    private func mark(at t: Double) -> some View {
        ZStack(alignment: .topLeading) {
            Image("LaunchBook")
            ForEach(0..<LaunchTimeline.barCount, id: \.self) { index in
                let bar = LaunchTimeline.barRect(index, canvas: side)
                let height = bar.height * LaunchTimeline.barScale(index, at: t, reduceMotion: reduceMotion)
                // Shorter, not squashed: the ends stay round as the bar dips.
                Capsule()
                    .fill(.white)
                    .frame(width: bar.width, height: height)
                    .offset(x: bar.minX, y: bar.maxY - height)
            }
        }
        .frame(width: side, height: side)
    }
}

/// Shows the launch animation once, over whatever the app puts underneath.
struct WithLaunchAnimation<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var launching = true

    var body: some View {
        ZStack {
            content
            if launching { LaunchView { launching = false } }
        }
    }
}
