import AudiobookifyKit
import XCTest
@testable import Audiobookify

@MainActor
final class M4AppReviewFixTests: XCTestCase {
    // I5: books kept on the iPhone while iCloud was off move in once iCloud is there.
    func testTheIPhonesOwnBooksMoveIntoICloud() throws {
        let paths = AppPaths.temporary()
        let folder = paths.library.appendingPathComponent("Povesti")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appendingPathComponent("01 A.m4a"))
        let cloud = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let model = AppModel(paths: paths, installer: FakeInstaller(), location: .cloud(cloud), watcher: FakeWatcher(),
                             listening: ListeningStore(local: MemoryShelf(), cloud: MemoryShelf()),
                             defaults: UserDefaults(suiteName: UUID().uuidString)!)
        XCTAssertEqual(LibraryListing.list(cloud).map(\.title), ["Povesti"])
        XCTAssertEqual(model.notice, Wording.movedToICloud)
    }

    // I6: the book screen shows the book as it is now, not as it was when opened.
    func testTheBookScreenFollowsTheLibrary() {
        let watcher = FakeWatcher()
        let model = AppModel(paths: .temporary(), installer: FakeInstaller(), location: .cloud(FileManager.default.temporaryDirectory),
                             watcher: watcher, listening: ListeningStore(local: MemoryShelf(), cloud: MemoryShelf()),
                             defaults: UserDefaults(suiteName: UUID().uuidString)!)
        let opened = LibraryBook.sample(files: ["01 Úvod.m4a"])
        let now = LibraryBook.sample(files: ["01 Úvod.m4a", "02 Soľ.m4a"])
        watcher.books = [now]; watcher.refresh()
        XCTAssertEqual(model.current(opened).chapters.count, 2)
    }

    // I8: a book opened while the app is still starting is opened once it is ready.
    func testABookOpenedDuringLaunchIsNotLost() async {
        let opens = PendingOpens()
        let url = URL(fileURLWithPath: "/tmp/Kniha.epub")
        var opened: [URL] = []
        opens.receive(url, open: nil)
        XCTAssertEqual(opened, [])
        opens.deliver { opened.append($0) }
        XCTAssertEqual(opened, [url])
        opens.deliver { opened.append($0) }
        XCTAssertEqual(opened, [url], "delivered once")
        opens.receive(url, open: { opened.append($0) })
        XCTAssertEqual(opened, [url, url], "once ready, straight through")
    }
}

@MainActor
final class SendTests: XCTestCase {
    private func model(_ watcher: FakeWatcher) -> AppModel {
        AppModel(paths: .temporary(), installer: FakeInstaller(), location: .cloud(FileManager.default.temporaryDirectory),
                 watcher: watcher, listening: ListeningStore(local: MemoryShelf(), cloud: MemoryShelf()),
                 defaults: UserDefaults(suiteName: UUID().uuidString)!)
    }

    func testSendingABookThatIsHereSharesItsFiles() {
        let watcher = FakeWatcher(), book = LibraryBook.sample(files: ["01 Úvod.m4a", "02 Soľ.m4a"])
        watcher.books = [book]; watcher.states[book.id] = .here
        XCTAssertEqual(model(watcher).filesToSend(book)?.map(\.lastPathComponent), ["01 Úvod.m4a", "02 Soľ.m4a"])
    }

    func testSendingABookInICloudFetchesItFirst() {
        let watcher = FakeWatcher(), book = LibraryBook.sample()
        watcher.books = [book]; watcher.states[book.id] = .inCloud
        let m = model(watcher)
        var fetched: [String] = []
        m.download = { fetched.append($0.id) }
        XCTAssertNil(m.filesToSend(book))
        XCTAssertEqual(fetched, [book.id], "a tap on Send is never a dead tap")
    }
}
