import AppKit
import SwiftUI
import AudiobookifyKit

/// One chapter of an audiobook: what it is, and the three things to do with it.
struct ChapterDetailView: View {
    let book: SidecarEvent.Library.Book
    let index: Int
    @Bindable var model: ConversionModel
    let player: AudiobookPlayer
    let listening: ListeningStore

    /// Apple Books cannot take a lone chapter. Saying so when asked beats
    /// hiding the button and leaving the reader hunting for it.
    @State private var problem: PlainError?

    private var chapter: SidecarEvent.Library.Book.Chapter? {
        book.chapters.indices.contains(index) ? book.chapters[index] : nil
    }

    var body: some View {
        VStack(spacing: 22) {
            HStack {
                Button {
                    model.showWholeAudiobook()
                } label: {
                    Label(ChapterActions.wholeAudiobook, systemImage: "chevron.left")
                        .font(.callout)
                }
                .buttonStyle(.link)
                Spacer()
            }

            Spacer()

            if let chapter {
                Image(systemName: "waveform")
                    .font(.system(size: 46, weight: .light))
                    .foregroundStyle(.secondary)

                VStack(spacing: 7) {
                    Text(chapter.title)
                        .font(.title2.weight(.medium))
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                    Text(place)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Text(Phrasing.withFinished(
                        Phrasing.duration(chapter.seconds),
                        isFinished: listening.isFinished(chapter: chapter.file, of: book)))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: 420)

                CloudGate(model: model, book: book) { PlayerControls(book: book, chapter: index, player: player) }

                HStack(spacing: 12) {
                    Button(ChapterActions.sendToPhone) {
                        model.share(chapter.url(in: book))
                    }
                    .disabled(model.state(of: book) != .here)

                    Button(AppleBooks.addButtonTitle) {
                        if case .notPossible(let why) =
                            AppleBooks.readinessForChapter(of: book) {
                            problem = why
                        }
                    }
                    .disabled(model.state(of: book) != .here)

                    Button(ChapterActions.showInFinder) {
                        NSWorkspace.shared.activateFileViewerSelecting(
                            [chapter.url(in: book)])
                    }
                }

                ListeningMarks(
                    isFavourite: listening.isFavourite(book),
                    isFinished: listening.isFinished(chapter: chapter.file, of: book),
                    isChapter: true,
                    setFavourite: { listening.setFavourite($0, for: book) },
                    setFinished: { listening.setFinished($0, chapter: chapter.file, of: book) })

                Text("From “\(book.title)”.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(28)
        .alert(problem?.message ?? "",
               isPresented: Binding(get: { problem != nil },
                                    set: { if !$0 { problem = nil } })) {
            Button("All right") { problem = nil }
        } message: {
            Text(problem?.suggestion ?? "")
        }
    }

    /// "Chapter 2 of 3" — counted the way a person counts.
    private var place: String {
        Phrasing.chapterPlace(number: index + 1,
                                   of: book.chapters.count)
    }
}
