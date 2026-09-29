import SwiftUI
import AudiobookifyKit

/// The two things the reader can mark: a favourite, for the whole audiobook,
/// and listened to, for whatever is on show. Quiet on purpose -- listening to
/// the end marks a chapter by itself, so this is for putting it right.
struct ListeningMarks: View {
    let isFavourite: Bool
    let isFinished: Bool
    /// A chapter's page says so, because the star beside it is for the book.
    var isChapter = false
    /// A book from an older converter has no chapter list, so there is
    /// nothing to mark as listened to.
    var canMarkListened = true
    let setFavourite: (Bool) -> Void
    let setFinished: (Bool) -> Void

    var body: some View {
        HStack(spacing: 18) {
            Button {
                setFavourite(!isFavourite)
            } label: {
                Label(isFavourite ? ChapterActions.removeFavourite : ChapterActions.addFavourite,
                      systemImage: isFavourite ? "star.fill" : "star")
            }

            if canMarkListened {
                Button {
                    setFinished(!isFinished)
                } label: {
                    Label(listenedLabel,
                          systemImage: isFinished ? "checkmark.circle.fill" : "checkmark.circle")
                }
            }
        }
        .buttonStyle(.link)
        .font(.callout)
    }

    private var listenedLabel: String {
        switch (isChapter, isFinished) {
        case (true, true): ChapterActions.markChapterNotListened
        case (true, false): ChapterActions.markChapterListened
        case (false, true): ChapterActions.markNotListened
        case (false, false): ChapterActions.markListened
        }
    }
}
