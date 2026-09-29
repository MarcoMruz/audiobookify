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

    func testTheCornerIconsShowWhetherTheyAreOn() {
        XCTAssertEqual(BookScreen.favouriteIcon(isOn: true), "heart.fill")
        XCTAssertEqual(BookScreen.favouriteIcon(isOn: false), "heart")
        XCTAssertEqual(BookScreen.listenedIcon(isOn: true), "checkmark.circle.fill")
        XCTAssertEqual(BookScreen.listenedIcon(isOn: false), "checkmark.circle")
    }

    func testTheCornerIconsSayWhatTheyDoForVoiceOver() {
        XCTAssertEqual(BookScreen.favouriteName(isOn: false), "Add to favourites")
        XCTAssertEqual(BookScreen.favouriteName(isOn: true), "Remove from favourites")
        XCTAssertEqual(BookScreen.listenedName(isOn: false), "Mark as listened to")
        XCTAssertEqual(BookScreen.listenedName(isOn: true), "Mark as not listened to")
    }

    func testTheBopSqueezesOvershootsAndSettles() {
        let scales = Bop.scales(reduceMotion: false)
        XCTAssertEqual(scales.first, 1); XCTAssertEqual(scales.last, 1)
        XCTAssertLessThan(scales.min() ?? 1, 1, "it squeezes")
        XCTAssertGreaterThan(scales.max() ?? 1, 1, "and overshoots")
    }

    func testReduceMotionMeansNoBop() {
        XCTAssertEqual(Set(Bop.scales(reduceMotion: true)), [1])
    }
}
