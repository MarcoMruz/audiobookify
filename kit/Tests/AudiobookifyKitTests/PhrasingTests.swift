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

    func testAShelfSaysHowManyAndHowLong() {
        XCTAssertEqual(Phrasing.shelf(bookCount: 1, totalSeconds: 3600), "1 audiobook · 1 hour")
        XCTAssertEqual(Phrasing.shelf(bookCount: 12, totalSeconds: 9000), "12 audiobooks · 2 hours 30 min")
        XCTAssertEqual(Phrasing.shelf(bookCount: 2, totalSeconds: 0), "2 audiobooks", "a length not known says nothing")
    }

    func testHowFarSheListenedIsAWholePercent() {
        XCTAssertEqual(Phrasing.listened(0), "0%")
        XCTAssertEqual(Phrasing.listened(0.004), "0%")
        XCTAssertEqual(Phrasing.listened(0.996), "99%", "never 100% before the end")
        XCTAssertEqual(Phrasing.listened(1), "100%")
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
        XCTAssertEqual(Phrasing.clock(245), "4:05", "time played, as the bar shows it")
        XCTAssertEqual(Phrasing.clock(3725), "1:02:05")
        XCTAssertEqual(Phrasing.remaining(elapsed: 264, length: 509), "-4:05")
        XCTAssertEqual(Phrasing.remaining(elapsed: 10, length: 3735), "-1:02:05")
        XCTAssertEqual(Phrasing.remaining(elapsed: 600, length: 509), "-0:00")
        XCTAssertEqual(Phrasing.remaining(elapsed: 5, length: .nan), "")
    }
}
