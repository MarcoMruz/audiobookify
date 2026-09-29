import AudiobookifyKit
import SwiftUI

enum BookScreen {
    static func primaryAction(hasPlace: Bool) -> String { hasPlace ? Wording.resume : Wording.play }
    static func showsPlayFromStart(hasPlace: Bool) -> Bool { hasPlace }
    /// A chapter whose length is not known says nothing rather than "under a minute".
    static func chapterDetail(_ chapter: LibraryChapter) -> String { chapter.seconds > 0 ? Phrasing.duration(chapter.seconds) : "" }
}

struct BookView: View {
    @Bindable var model: AppModel
    let book: LibraryBook

    var body: some View {
        let hasPlace = model.player.hasPlace(in: book)
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(book.title).font(.title.weight(.bold))
                    Text(book.author).foregroundStyle(.secondary)
                    Text(Phrasing.summary(chapterCount: book.chapterCount, totalSeconds: book.totalSeconds,
                                          isSingleFile: book.isSingleFile)).foregroundStyle(.secondary)
                }
                Button {
                    Task { await model.player.continueListening(book) }
                } label: {
                    Text(BookScreen.primaryAction(hasPlace: hasPlace)).font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
                if BookScreen.showsPlayFromStart(hasPlace: hasPlace) {
                    Button(Wording.playFromStart) { Task { await model.player.play(book) } }.frame(maxWidth: .infinity)
                }
            }
            if !book.isSingleFile {
                Section {
                    ForEach(Array(book.chapters.enumerated()), id: \.offset) { index, chapter in
                        Button { Task { await model.player.play(book, chapter: index) } } label: {
                            HStack {
                                Text("\(index + 1)").monospacedDigit().foregroundStyle(.secondary).frame(minWidth: 24, alignment: .trailing)
                                Text(chapter.title).foregroundStyle(.primary)
                                Spacer()
                                if model.player.bookID == book.id && model.player.queue.current == index {
                                    Image(systemName: "speaker.wave.2.fill").foregroundStyle(.tint)
                                        .accessibilityLabel(Wording.nowPlaying)
                                }
                                Text(BookScreen.chapterDetail(chapter)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
