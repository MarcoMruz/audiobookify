import AudiobookifyKit
import SwiftUI

/// While iCloud has not yet said what is in the library, an empty list means "still coming", not "nothing here".
enum LibraryLoading {
    static func isWaiting(loaded: Bool, bookCount: Int) -> Bool { !loaded && bookCount == 0 }
}

struct LibraryLoadingView: View {
    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text(Wording.loadingLibrary).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .accessibilityElement(children: .combine)
    }
}
