import UIKit

/// The tab bar's search field ignores @FocusState, and opening the search does not
/// always bring up the keyboard, so the field is focused directly.
@MainActor
enum SearchField {
    /// While the bar is still animating the field refuses focus, so it is asked again.
    static func focus(attempts: Int = 10) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            let field = windows.lazy.compactMap { find(in: $0) }.first
            if field?.isFirstResponder == true || field?.becomeFirstResponder() == true { return }
            if attempts > 1 { focus(attempts: attempts - 1) }
        }
    }

    static func find(in view: UIView) -> UISearchTextField? {
        (view as? UISearchTextField) ?? view.subviews.lazy.compactMap(find(in:)).first
    }

    /// A tap anywhere but the field puts the keyboard away. Watched from the window
    /// without taking the tap: a SwiftUI tap gesture over the results swallowed the
    /// tap on a book.
    static func putAwayOnTap() {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        windows.filter { window in !(window.gestureRecognizers ?? []).contains { $0 is KeyboardTap } }
            .forEach { $0.addGestureRecognizer(KeyboardTap()) }
    }
}

private final class KeyboardTap: UITapGestureRecognizer, UIGestureRecognizerDelegate {
    init() {
        super.init(target: nil, action: nil)
        addTarget(self, action: #selector(tapped))
        cancelsTouchesInView = false
        delegate = self
    }

    @objc private func tapped() {
        guard let window = view as? UIWindow, let field = SearchField.find(in: window), field.isFirstResponder,
              !(window.hitTest(location(in: window), with: nil) is UISearchTextField) else { return }
        field.resignFirstResponder()
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
