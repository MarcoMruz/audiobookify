import XCTest
@testable import AudiobookifyKit

final class ResumePositionTests: XCTestCase {
    let folder = URL(fileURLWithPath: "/tmp/Kniha")
    var chapters: PlaybackQueue {
        PlaybackQueue(marks: (1...3).map { .init(file: folder.appendingPathComponent("0\($0) K.m4a"), start: 0, title: "K\($0)") },
                      current: 0)
    }
    var joined: PlaybackQueue {
        PlaybackQueue(marks: [0.0, 300, 900].map { .init(file: folder.appendingPathComponent("Kniha.m4b"), start: $0, title: "K") },
                      current: 0)
    }

    func testTheKeyIsTheMacsKey() {
        // Computed with Python: "book:" + sha256(NFC(identity))[:16].hex()
        XCTAssertEqual(ListeningKey.book(stableID: "66bd1f71168c42228e69bcd83c259edc", folderName: "x"),
                       "book:32fcd9de1b9f09ebf699e21f9c7bff83")
        XCTAssertEqual(ListeningKey.book(stableID: "", folderName: "Povesti (2)"), "book:7cbb774d31e3fb951997a474378d0ed7")
    }

    func testAPlaceIsRememberedOnceShesReallyListening() {
        XCTAssertFalse(ResumePolicy.shouldRemember(chapterIndex: 0, elapsedInChapter: 4))
        XCTAssertTrue(ResumePolicy.shouldRemember(chapterIndex: 0, elapsedInChapter: 6))
        XCTAssertTrue(ResumePolicy.shouldRemember(chapterIndex: 2, elapsedInChapter: 0))
    }

    func testContinuingStartsALittleBeforeWhereSheStopped() {
        let place = ResumePosition(file: "02 K.m4a", seconds: 40, at: 1)
        let start = ResumePolicy.start(for: place, in: chapters, folder: folder)
        XCTAssertEqual(start.index, 1); XCTAssertEqual(start.seconds, 38)
        let early = ResumePolicy.start(for: ResumePosition(file: "02 K.m4a", seconds: 1, at: 1), in: chapters, folder: folder)
        XCTAssertEqual(early.seconds, 0)
    }

    func testInAJoinedFileThePlaceFindsItsChapter() {
        let start = ResumePolicy.start(for: ResumePosition(file: "Kniha.m4b", seconds: 450, at: 1), in: joined, folder: folder)
        XCTAssertEqual(start.index, 1); XCTAssertEqual(start.seconds, 448)
        let atMark = ResumePolicy.start(for: ResumePosition(file: "Kniha.m4b", seconds: 301, at: 1), in: joined, folder: folder)
        XCTAssertEqual(atMark.index, 1); XCTAssertEqual(atMark.seconds, 300)
    }

    func testAPlaceInAChapterThatIsGoneStartsTheBookAgain() {
        let start = ResumePolicy.start(for: ResumePosition(file: "09 Gone.m4a", seconds: 99, at: 1), in: chapters, folder: folder)
        XCTAssertEqual(start.index, 0); XCTAssertEqual(start.seconds, 0)
    }

    func testTheLaterPlaceWins() {
        let a = ResumePosition(file: "01 K.m4a", seconds: 10, at: 5), b = ResumePosition(file: "02 K.m4a", seconds: 3, at: 9)
        XCTAssertEqual(a.merged(with: b), b); XCTAssertEqual(b.merged(with: a), b)
    }

    func testPlacesAreKeptPerBook() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let store = DefaultsPositionStore(defaults: defaults)
        store.save(ResumePosition(file: "01 K.m4a", seconds: 12, at: 1), for: "book:a")
        XCTAssertEqual(store.position(for: "book:a")?.seconds, 12)
        XCTAssertNil(store.position(for: "book:b"))
        store.save(nil, for: "book:a")
        XCTAssertNil(store.position(for: "book:a"))
    }
}
