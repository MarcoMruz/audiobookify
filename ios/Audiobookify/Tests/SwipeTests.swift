import AudiobookifyKit
import XCTest
@testable import Audiobookify

final class SwipeTests: XCTestCase {
    let a = LibraryBook.sample(folder: URL(fileURLWithPath: "/tmp/A"), files: ["01 A1.m4a", "02 A2.m4a", "03 A3.m4a"])
    let b = LibraryBook.sample(folder: URL(fileURLWithPath: "/tmp/B"), files: ["01 B1.m4a"])
    let c = LibraryBook.sample(folder: URL(fileURLWithPath: "/tmp/C"), files: ["01 C1.m4a"])
    private func queue(_ book: LibraryBook, at index: Int) -> PlaybackQueue {
        PlaybackQueue(marks: book.chapters.map { .init(file: book.url(of: $0), start: 0, title: $0.title) }, current: index)
    }
    private var library: [LibraryBook] { [a, b, c] }

    func testSwipingLeftGoesToTheNextChapter() {
        XCTAssertEqual(Swipe.target(.next, queue: queue(a, at: 0), playing: a, library: library), .chapter(1))
    }

    func testSwipingLeftOnTheLastChapterGoesToTheNextBook() {
        XCTAssertEqual(Swipe.target(.next, queue: queue(a, at: 2), playing: a, library: library), .book(b))
    }

    func testSwipingRightGoesToThePreviousChapter() {
        XCTAssertEqual(Swipe.target(.previous, queue: queue(a, at: 2), playing: a, library: library), .chapter(1))
    }

    func testSwipingRightOnTheFirstChapterGoesToThePreviousBook() {
        XCTAssertEqual(Swipe.target(.previous, queue: queue(b, at: 0), playing: b, library: library), .book(a))
    }

    func testAtEitherEndOfTheLibraryNothingHappens() {
        XCTAssertEqual(Swipe.target(.previous, queue: queue(a, at: 0), playing: a, library: library), .none)
        XCTAssertEqual(Swipe.target(.next, queue: queue(c, at: 0), playing: c, library: library), .none)
    }

    func testABookNoLongerInTheLibraryOnlyMovesBetweenItsChapters() {
        let gone = LibraryBook.sample(folder: URL(fileURLWithPath: "/tmp/Gone"), files: ["01 G.m4a"])
        XCTAssertEqual(Swipe.target(.next, queue: queue(gone, at: 0), playing: gone, library: library), .none)
    }

    func testAShortSwipeIsNotASwipe() {
        XCTAssertNil(Swipe.direction(forDrag: -30))
        XCTAssertEqual(Swipe.direction(forDrag: -80), .next)
        XCTAssertEqual(Swipe.direction(forDrag: 80), .previous)
    }

    @MainActor
    func testTheLibraryOrderIsAsShownFavouritesFirst() {
        let store = ListeningStore(local: MemoryShelf(), cloud: MemoryShelf())
        // Its own id: the samples share one, and marks are kept by id.
        let loved = LibraryBook(stableID: "c0ffee", title: "C", author: "A", folder: URL(fileURLWithPath: "/tmp/C"),
                                kind: "chapters", chapterCount: 1, totalSeconds: 60, created: "", chapters: c.chapters)
        store.setFavourite(true, for: loved)
        XCTAssertEqual(Swipe.order([a, b, loved], isFavourite: store.isFavourite).map(\.folder.lastPathComponent), ["C", "A", "B"])
    }
}

@MainActor
final class SwipeBetweenBooksTests: XCTestCase {
    /// A real, short book in `library`, made at `created` so the list order is known.
    private func makeBook(_ title: String, in library: URL, created: String) async throws {
        let folder = library.appendingPathComponent(title)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let spool = try PCMSpool(url: folder.appendingPathComponent("tmp.pcm"), sampleRate: 22050)
        try spool.append((0..<(5 * 22050)).map { Float(0.2 * sin(Double($0) * 0.1)) })
        try spool.finish()
        try await AudioFileWriter.write([spool], gain: 1, to: folder.appendingPathComponent("01 \(title).m4a"), fileType: .m4a,
                                        tags: AudioTags(title: title, album: title, artist: "A", track: nil, cover: nil, coverMime: nil),
                                        chapters: [])
        spool.remove()
        var manifest = Manifest.make(title: title, author: "A", language: "sk", kind: "chapters", chapters: [(title, 5)])
        manifest.created = created
        try manifest.write(into: folder)
    }

    func testSwipingPastTheEndsOfABookGoesToTheNeighbouringBook() async throws {
        let paths = AppPaths.temporary()
        try await makeBook("Novšia", in: paths.library, created: "2026-09-29T10:00:00+00:00")
        try await makeBook("Staršia", in: paths.library, created: "2026-09-01T10:00:00+00:00")
        let model = AppModel(paths: paths, installer: FakeInstaller(),
                             listening: ListeningStore(local: MemoryShelf(), cloud: MemoryShelf()),
                             defaults: UserDefaults(suiteName: UUID().uuidString)!)
        XCTAssertEqual(model.library.map(\.title), ["Novšia", "Staršia"])
        await model.play(model.library[0])
        await model.swipe(.next)
        XCTAssertEqual(model.player.book?.title, "Staršia", "past the last chapter: the next book")
        await model.swipe(.previous)
        XCTAssertEqual(model.player.book?.title, "Novšia", "before the first chapter: the previous book")
        await model.swipe(.previous)
        XCTAssertEqual(model.player.book?.title, "Novšia", "at the start of the library nothing happens")
        model.player.stop()
    }
}
