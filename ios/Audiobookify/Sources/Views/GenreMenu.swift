import AudiobookifyKit
import SwiftUI

/// What she can do with a book from a shelf: the same in its long press and its "…" menu.
struct BookMenuItems: View {
    @Bindable var model: AppModel
    let book: LibraryBook
    @Binding var naming: LibraryBook?

    var body: some View {
        let favourite = model.listening.isFavourite(book)
        Button(favourite ? Wording.removeFavourite : Wording.addFavourite, systemImage: favourite ? "heart.slash" : "heart") {
            model.listening.setFavourite(!favourite, for: book)
        }
        GenreMenu(model: model, book: book, naming: $naming)
        if model.location.isCloud {
            Button(Wording.keepOnPhone, systemImage: "arrow.down.circle") { model.keepOnPhone(book) }
            Button(Wording.removeDownload, systemImage: "icloud") { model.removeDownload(book) }
        }
    }
}

/// Moving a book to another shelf: the genres there are, a new one, or back to its own.
struct GenreMenu<Label: View>: View {
    @Bindable var model: AppModel
    let book: LibraryBook
    @Binding var naming: LibraryBook?
    let label: Label

    var body: some View {
        let current = Shelves.genre(of: book, chosen: model.listening.chosenGenre)
        Menu {
            ForEach(Shelves.genres(model.library, chosen: model.listening.chosenGenre), id: \.self) { name in
                Button { model.listening.setGenre(name, for: book) } label: {
                    if name == current { SwiftUI.Label(name, systemImage: "checkmark") } else { Text(name) }
                }
            }
            Button(Wording.newGenre, systemImage: "plus") { naming = book }
            if model.listening.chosenGenre(for: book) != nil {
                Button(Wording.booksOwnGenre, systemImage: "arrow.uturn.backward") { model.listening.setGenre(nil, for: book) }
            }
        } label: { label }
    }
}

extension GenreMenu where Label == SwiftUI.Label<Text, Image> {
    init(model: AppModel, book: LibraryBook, naming: Binding<LibraryBook?>) {
        self.init(model: model, book: book, naming: naming, label: SwiftUI.Label(Wording.genre, systemImage: "tag"))
    }
}

extension View {
    /// Asks for a new genre's name, and puts the book on it.
    func newGenreAlert(for book: Binding<LibraryBook?>, model: AppModel) -> some View {
        modifier(NewGenreAlert(book: book, model: model))
    }
}

private struct NewGenreAlert: ViewModifier {
    @Binding var book: LibraryBook?
    let model: AppModel
    @State private var name = ""

    func body(content: Content) -> some View {
        content.alert(Wording.nameTheGenre, isPresented: Binding(get: { book != nil }, set: { if !$0 { close() } })) {
            TextField(Wording.genreName, text: $name)
            Button(Wording.save) {
                if let book, let genre = Shelves.named(name) { model.listening.setGenre(genre, for: book) }
                close()
            }
            Button(Wording.cancel, role: .cancel, action: close)
        }
    }

    private func close() {
        name = ""
        book = nil
    }
}
