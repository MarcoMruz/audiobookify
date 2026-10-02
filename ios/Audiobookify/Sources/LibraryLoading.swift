import AudiobookifyKit
import SwiftUI

/// While iCloud has not yet said what is in the library, an empty list means "still coming", not "nothing here".
enum LibraryLoading {
    static func isWaiting(loaded: Bool, bookCount: Int) -> Bool { !loaded && bookCount == 0 }
}

/// The front page's shelves in outline, the size the real ones will be.
struct ShelvesSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            ForEach(0..<2, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 12) {
                    Placeholder(width: 130, height: 24).padding(.horizontal, 20)
                    // Like the real shelf: from the leading edge, running off the trailing one.
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: 14) {
                            ForEach(0..<3, id: \.self) { _ in card }
                        }
                        .padding(.horizontal, 20)
                    }
                    .scrollDisabled(true)
                    .scrollIndicators(.hidden)
                }
            }
        }
        .skeleton()
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            Placeholder(width: ShelfBookCard.width, height: ShelfBookCard.width, corner: ShelfBookCard.width * 0.05)
            Placeholder(width: 110, height: 13)
            Placeholder(width: 70, height: 11)
        }
    }
}

/// Search results in outline: a heading, then rows shaped like the books that will fill them.
struct SearchSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Placeholder(width: 120, height: 22).padding(.top, 16).padding(.bottom, 8)
            ForEach(0..<5, id: \.self) { _ in
                HStack(alignment: .top, spacing: 16) {
                    Placeholder(width: 92, height: 92, corner: 14)
                    VStack(alignment: .leading, spacing: 8) {
                        Placeholder(width: 170, height: 15)
                        Placeholder(width: 110, height: 12)
                        Placeholder(width: 80, height: 11)
                    }
                    .padding(.top, 10)
                }
                .padding(.vertical, 8)
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .skeleton()
    }
}

struct Placeholder: View {
    let width: CGFloat
    let height: CGFloat
    var corner: CGFloat = 4

    var body: some View {
        RoundedRectangle(cornerRadius: corner, style: .continuous)
            .fill(Color(.systemFill))
            .frame(width: width, height: height)
    }
}

extension View {
    /// A soft light passing over the outline, and one thing for VoiceOver to say.
    func skeleton() -> some View {
        shimmer()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Wording.loadingLibrary)
    }

    /// A soft light passing over a placeholder; still when she asks for less motion.
    func shimmer() -> some View { modifier(Shimmer()) }
}

private struct Shimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -1

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    GeometryReader { proxy in
                        LinearGradient(colors: [.clear, .white.opacity(0.45), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: proxy.size.width * 0.6)
                            .offset(x: phase * proxy.size.width)
                    }
                    .mask(content)
                    .allowsHitTesting(false)
                }
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1.4 }
            }
    }
}
