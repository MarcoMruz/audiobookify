import AppKit
import SwiftUI
import AudiobookifyKit

/// One finished audiobook: what it is, and the two things worth doing with it.
struct LibraryDetailView: View {
    let book: SidecarEvent.Library.Book
    @Bindable var model: ConversionModel
    let player: AudiobookPlayer
    let listening: ListeningStore

    /// Whether this audiobook can go to Apple Books. Read from the folder
    /// rather than derived, because the answer lives on disk: the file can be
    /// moved or deleted between one visit to this pane and the next.
    @State private var appleBooks: AppleBooks.Readiness?
    /// Books declining the file is worth saying, but it is not worth taking
    /// over the window: the audiobook itself is fine either way.
    @State private var handOffProblem: PlainError?

    /// The same treatment for anything the converter reports while this pane is
    /// showing — a failed share, most often.
    private var problem: PlainError? { handOffProblem ?? model.libraryProblem }

    private func dismissProblem() {
        handOffProblem = nil
        model.libraryProblem = nil
    }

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
                Text(Phrasing.withFinished(Phrasing.summary(book),
                                                isFinished: listening.isFinished(book)))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: 420)

            CloudGate(model: model, book: book) { PlayerControls(book: book, chapter: nil, player: player) }

            HStack(spacing: 12) {
                Button(ChapterActions.sendToPhone) { model.prepareForSharing(book) }
                    .disabled(model.state(of: book) != .here)
                // Always offered, never hidden. A button that vanishes leaves
                // the reader hunting for it; one that explains itself when
                // pressed tells her the single thing to do about it.
                Button(AppleBooks.addButtonTitle) {
                    switch appleBooks {
                    case .ready(let audiobook):
                        AppleBooks.add(audiobook) { handOffProblem = $0 }
                    case .notPossible(let why):
                        handOffProblem = why
                    case nil:
                        break
                    }
                }
                .disabled(model.state(of: book) != .here)
                Button(ChapterActions.showInFinder) {
                    NSWorkspace.shared.activateFileViewerSelecting(
                        [URL(fileURLWithPath: book.folder)])
                }
            }

            ListeningMarks(isFavourite: listening.isFavourite(book),
                           isFinished: listening.isFinished(book),
                           canMarkListened: !book.chapters.isEmpty,
                           setFavourite: { listening.setFavourite($0, for: book) },
                           setFinished: { listening.setFinished($0, for: book) })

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
        .alert(problem?.message ?? "",
               isPresented: Binding(get: { problem != nil },
                                    set: { if !$0 { dismissProblem() } })) {
            Button("All right") { dismissProblem() }
        } message: {
            Text(problem?.suggestion ?? "")
        }
    }
}
