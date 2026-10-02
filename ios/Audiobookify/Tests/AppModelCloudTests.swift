import AudiobookifyKit
import XCTest
@testable import Audiobookify

@MainActor
final class FakeWatcher: LibraryWatching {
    var books: [LibraryBook] = []
    var states: [String: DownloadState] = [:]
    var onChange: (() -> Void)?
    var started = false
    var hasLoaded = true
    func state(of book: LibraryBook) -> DownloadState { states[book.id] ?? .here }
    func start() { started = true }
    func refresh() { onChange?() }
}

@MainActor
final class AppModelCloudTests: XCTestCase {
    private func model(location: LibraryLocation, watcher: FakeWatcher? = nil, defaults: UserDefaults = UserDefaults(suiteName: UUID().uuidString)!) -> AppModel {
        AppModel(paths: .temporary(), installer: FakeInstaller(), location: location, watcher: watcher ?? FakeWatcher(),
                 listening: ListeningStore(local: MemoryShelf(), cloud: MemoryShelf()), defaults: defaults)
    }

    func testBooksAreMadeIntoTheICloudLibrary() {
        let cloud = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        XCTAssertEqual(model(location: .cloud(cloud)).libraryFolder, cloud)
    }

    func testTheICloudOffNoticeIsShownOnce() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let here = FileManager.default.temporaryDirectory
        XCTAssertEqual(model(location: .onDevice(here), defaults: defaults).notice, Wording.iCloudOffPhone)
        XCTAssertNil(model(location: .onDevice(here), defaults: defaults).notice)
        XCTAssertNil(model(location: .cloud(here), defaults: UserDefaults(suiteName: UUID().uuidString)!).notice)
    }

    func testTheListFollowsICloud() {
        let watcher = FakeWatcher()
        let m = model(location: .cloud(FileManager.default.temporaryDirectory), watcher: watcher)
        XCTAssertTrue(watcher.started)
        watcher.books = [LibraryBook.sample()]
        watcher.refresh()
        XCTAssertEqual(m.library.map(\.title), ["Povesti"])
    }

    func testABookInICloudIsFetchedBeforeItPlays() async {
        let watcher = FakeWatcher()
        let book = LibraryBook.sample()
        watcher.books = [book]; watcher.states[book.id] = .inCloud
        let m = model(location: .cloud(FileManager.default.temporaryDirectory), watcher: watcher)
        var asked: [String] = []
        m.download = { asked.append($0.id) }
        await m.play(book)
        XCTAssertEqual(asked, [book.id])
        XCTAssertNil(m.player.bookID, "nothing plays until the audio is here")
    }

    func testRemovingADownloadNeverDeletesTheBook() {
        let watcher = FakeWatcher()
        let book = LibraryBook.sample()
        watcher.books = [book]
        let m = model(location: .cloud(FileManager.default.temporaryDirectory), watcher: watcher)
        var evicted: [String] = []
        m.evict = { evicted.append($0.id) }
        m.removeDownload(book)
        XCTAssertEqual(evicted, [book.id])
        XCTAssertEqual(m.library.map(\.id), [book.id])
    }
}
