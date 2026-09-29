import XCTest
@testable import AudiobookifyKit

final class PhrasingTests: XCTestCase {
    func testDurationsAsTheMacSaysThem() {
        XCTAssertEqual(Phrasing.duration(20), "under a minute")
        XCTAssertEqual(Phrasing.duration(60), "1 minute")
        XCTAssertEqual(Phrasing.duration(3600), "1 hour")
        XCTAssertEqual(Phrasing.duration(9000), "2 hours 30 min")
        XCTAssertFalse(Phrasing.duration(3661).contains(":"))
    }

    func testPlacesAndPositions() {
        XCTAssertEqual(Phrasing.chapterPlace(number: 2, of: 3), "Chapter 2 of 3")
        XCTAssertEqual(Phrasing.chapterPlace(number: 1, of: 1), "The whole audiobook")
        XCTAssertEqual(Phrasing.position(elapsed: 185, length: 760), "3:05 of 12:40")
        XCTAssertEqual(Phrasing.position(elapsed: 3725, length: 4000), "1:02:05 of 1:06:40")
        XCTAssertEqual(Phrasing.position(elapsed: 12, length: 0), "0:12")
        XCTAssertEqual(Phrasing.position(elapsed: .nan, length: .infinity), "0:00")
    }

    func testSummaries() {
        XCTAssertEqual(Phrasing.summary(chapterCount: 2, totalSeconds: 180, isSingleFile: false), "2 chapters · 3 minutes")
        XCTAssertEqual(Phrasing.summary(chapterCount: 1, totalSeconds: 180, isSingleFile: false), "1 chapter · 3 minutes")
        XCTAssertEqual(Phrasing.summary(chapterCount: 5, totalSeconds: 180, isSingleFile: true), "3 minutes")
    }

    func testAListenedToRowSaysSoFirst() {
        XCTAssertEqual(Phrasing.withFinished("12 minutes", isFinished: true), "Listened to · 12 minutes")
        XCTAssertEqual(Phrasing.withFinished("12 minutes", isFinished: false), "12 minutes")
    }

    func testTheMacsWordsForMarks() {
        XCTAssertEqual([Wording.favourites, Wording.addFavourite, Wording.removeFavourite, Wording.listenedTo,
                        Wording.markListened, Wording.markNotListened, Wording.markChapterListened, Wording.markChapterNotListened],
                       ["Favourites", "Add to favourites", "Remove from favourites", "Listened to", "Mark as listened to",
                        "Mark as not listened to", "Mark this chapter as listened to", "Mark this chapter as not listened to"])
        XCTAssertEqual(Wording.send, "Send")
    }

    func testTimeLeftCountsDown() {
        XCTAssertEqual(Phrasing.remaining(elapsed: 264, length: 509), "-4:05")
        XCTAssertEqual(Phrasing.remaining(elapsed: 10, length: 3735), "-1:02:05")
        XCTAssertEqual(Phrasing.remaining(elapsed: 600, length: 509), "-0:00")
        XCTAssertEqual(Phrasing.remaining(elapsed: 5, length: .nan), "")
    }
}
