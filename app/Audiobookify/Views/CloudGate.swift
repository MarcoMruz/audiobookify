import AudiobookifyKit
import SwiftUI

/// Shows its content once the book's audio is on this Mac. Until then it says the
/// book is in iCloud, fetches it, and shows how far along that is.
struct CloudGate<Content: View>: View {
    let model: ConversionModel
    let book: SidecarEvent.Library.Book
    @ViewBuilder let content: () -> Content

    var body: some View {
        Group {
            switch model.state(of: book) {
            case .here:
                content()
            case .inCloud:
                Label(Wording.inICloud, systemImage: "icloud").foregroundStyle(.secondary)
            case .downloading(let fraction):
                ProgressView(value: fraction) { Text(Wording.downloading) }.frame(maxWidth: 240)
            }
        }
        .task(id: book.id) { _ = model.isHere(book) }
    }
}
