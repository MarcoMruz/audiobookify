import AudiobookifyKit
import SwiftUI

struct BookView: View {
    @Bindable var model: AppModel
    let book: LibraryBook

    var body: some View { Text(book.title) }
}
