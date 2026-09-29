import AudiobookifyKit
import XCTest
@testable import Audiobookify

final class BookScreenTests: XCTestCase {
    func testOneBigButtonThatSaysWhatHappens() {
        XCTAssertEqual(BookScreen.primaryAction(hasPlace: false), "Play")
        XCTAssertEqual(BookScreen.primaryAction(hasPlace: true), "Continue")
        XCTAssertFalse(BookScreen.showsPlayFromStart(hasPlace: false))
        XCTAssertTrue(BookScreen.showsPlayFromStart(hasPlace: true))
    }

    func testChaptersSayHowLongTheyAre() {
        XCTAssertEqual(BookScreen.chapterDetail(LibraryChapter(title: "Úvod", seconds: 754, file: "01 Úvod.m4a")), "13 minutes")
        XCTAssertEqual(BookScreen.chapterDetail(LibraryChapter(title: "Úvod", seconds: 0, file: "01 Úvod.m4a")), "")
    }
}
