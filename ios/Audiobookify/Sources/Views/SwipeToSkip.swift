import AudiobookifyKit
import SwiftUI

/// Swiped left it goes on (the next chapter, or the next book), swiped right it goes
/// back. It follows her finger and springs back when she lets go.
struct SwipeToSkip: ViewModifier {
    let onSwipe: (Swipe.Direction) -> Void
    @State private var drag: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .offset(x: drag)
            .contentShape(Rectangle())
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
            // Swiping is not available to VoiceOver; the same moves are actions here.
            .accessibilityAction(named: Wording.next) { onSwipe(.next) }
            .accessibilityAction(named: Wording.previous) { onSwipe(.previous) }
    }
}

extension View {
    func swipeToSkip(_ onSwipe: @escaping (Swipe.Direction) -> Void) -> some View {
        modifier(SwipeToSkip(onSwipe: onSwipe))
    }
}
