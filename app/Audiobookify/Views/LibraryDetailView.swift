import AppKit
import SwiftUI

/// One finished audiobook: what it is, and the two things worth doing with it.
struct LibraryDetailView: View {
    let book: SidecarEvent.Library.Book
    @Bindable var model: ConversionModel

    /// Whether this audiobook can go to Apple Books. Read from the folder
    /// rather than derived, because the answer lives on disk: the file can be
    /// moved or deleted between one visit to this pane and the next.
    @State private var appleBooks: AppleBooks.Readiness?
    /// Books declining the file is worth saying, but it is not worth taking
    /// over the window: the audiobook itself is fine either way.
    @State private var handOffProblem: PlainError?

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
                if case .ready(let audiobook) = appleBooks {
                    Button(AppleBooks.addButtonTitle) {
                        AppleBooks.add(audiobook) { handOffProblem = $0 }
                    }
                }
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
        .task(id: book.id) { appleBooks = AppleBooks.readiness(for: book) }
        .alert(handOffProblem?.message ?? "",
               isPresented: Binding(get: { handOffProblem != nil },
                                    set: { if !$0 { handOffProblem = nil } })) {
            Button("All right") { handOffProblem = nil }
        } message: {
            Text(handOffProblem?.suggestion ?? "")
        }
    }
}
