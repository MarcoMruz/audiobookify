import AudiobookifyKit
import XCTest
@testable import Audiobookify

@MainActor
final class LibraryLoadingTests: XCTestCase {
    func testWhileNothingIsListedAndTheLibraryIsStillComingItWaits() {
        XCTAssertTrue(LibraryLoading.isWaiting(loaded: false, bookCount: 0))
    }

    func testBooksAlreadyListedAreShownNotASpinner() {
        XCTAssertFalse(LibraryLoading.isWaiting(loaded: false, bookCount: 3))
    }

    func testALoadedEmptyLibraryIsEmptyNotLoading() {
        XCTAssertFalse(LibraryLoading.isWaiting(loaded: true, bookCount: 0))
    }

    func testTheModelSaysSoUntilTheWatcherHasLoaded() {
        let watcher = FakeWatcher()
        watcher.hasLoaded = false
        let model = AppModel(paths: .temporary(), installer: FakeInstaller(), location: .cloud(FileManager.default.temporaryDirectory),
                             watcher: watcher, listening: ListeningStore(local: MemoryShelf(), cloud: MemoryShelf()),
                             defaults: UserDefaults(suiteName: UUID().uuidString)!, requests: FolderRequestWatcher(library: FileManager.default.temporaryDirectory))
        XCTAssertTrue(model.isWaitingForLibrary)
        watcher.hasLoaded = true
        watcher.refresh()
        XCTAssertFalse(model.isWaitingForLibrary)
    }
}
