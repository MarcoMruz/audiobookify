import AppKit
import SwiftUI

/// One finished audiobook: what it is, and the two things worth doing with it.
struct LibraryDetailView: View {
    let book: SidecarEvent.Library.Book
    @Bindable var model: ConversionModel

    var body: some View {
        VStack(spacing: 22) {
            Spacer()

            Image(systemName: book.isSingleFile ? "book.closed" : "folder")
                .font(.system(size: 46, weight: .light))
                .foregroundStyle(.secondary)

            VStack(spacing: 7) {
                Text(book.title)
                    .font(.title2.weight(.medium))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                Text(book.author)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text(LibraryFormat.summary(book))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: 420)

            HStack(spacing: 12) {
                Button("Send to my phone") { model.prepareForSharing(book) }
                    .buttonStyle(.borderedProminent)
                Button("Show me where it is") {
                    NSWorkspace.shared.activateFileViewerSelecting(
                        [URL(fileURLWithPath: book.folder)])
                }
            }

            Text(book.isSingleFile
                 ? "One file that remembers your place."
                 : "A folder with one file for each chapter.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(28)
    }
}
