import AudiobookifyKit
import XCTest
@testable import Audiobookify

@MainActor
final class ListeningScreenTests: XCTestCase {
    func testFavouritesComeFirstAndOnlyOnce() {
        let a = LibraryBook.sample(folder: URL(fileURLWithPath: "/tmp/A")), b = LibraryBook.sample(folder: URL(fileURLWithPath: "/tmp/B"))
        let s = LibraryScreen.sections(books: [a, b], isFavourite: { $0.folder == b.folder })
        XCTAssertEqual(s.favourites.map(\.folder), [b.folder]); XCTAssertEqual(s.others.map(\.folder), [a.folder])
    }

    func testHearingAChapterToTheEndMarksIt() {
        let store = ListeningStore(local: MemoryShelf(), cloud: MemoryShelf())
        let model = AppModel(paths: .temporary(), installer: FakeInstaller(), location: .onDevice(FileManager.default.temporaryDirectory),
                             watcher: FakeWatcher(), listening: store, defaults: UserDefaults(suiteName: UUID().uuidString)!)
        let book = LibraryBook.sample()
        model.player.onChapterFinished?(book, "01 Úvod.m4a")
        XCTAssertTrue(store.isFinished(chapter: "01 Úvod.m4a", of: book))
    }
}
