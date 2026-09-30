import XCTest

/// The bar at the bottom while something plays opens the full player wherever it is
/// tapped, not only on its words. Needs the same finished book as SendTests.
final class NowPlayingBarTests: XCTestCase {
    func testTappingAnywhereOnTheBarOpensThePlayer() throws {
        let app = XCUIApplication()
        app.launch()
        let book = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Ukážka novej verzie")).firstMatch
        XCTAssertTrue(book.waitForExistence(timeout: 20))
        book.tap()
        let play = app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@", "Play", "Continue")).firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        play.tap()
        let bar = app.otherElements["nowPlayingBar"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "the bar appears while playing")
        // The bar's edge, above the titles and left of the pause button: still the bar.
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        XCTAssertTrue(app.buttons["Back 15 seconds"].waitForExistence(timeout: 5), "the full player opens")
    }

    func testThePauseButtonOnTheBarOnlyPauses() throws {
        let app = XCUIApplication()
        app.launch()
        let book = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Ukážka novej verzie")).firstMatch
        XCTAssertTrue(book.waitForExistence(timeout: 20))
        book.tap()
        app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@", "Play", "Continue")).firstMatch.tap()
        let bar = app.otherElements["nowPlayingBar"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        bar.buttons["Pause"].tap()
        XCTAssertTrue(bar.buttons["Continue"].waitForExistence(timeout: 3), "paused")
        XCTAssertFalse(app.buttons["Back 15 seconds"].exists, "the full player did not open")
    }

    func testSwipingTheBarMovesBetweenChapters() throws {
        let app = XCUIApplication()
        app.launch()
        let book = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Ukážka novej verzie")).firstMatch
        XCTAssertTrue(book.waitForExistence(timeout: 20))
        book.tap()
        // From the first chapter, whatever place was kept before.
        let chapter = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Kapitola XIV")).firstMatch
        XCTAssertTrue(chapter.waitForExistence(timeout: 5))
        chapter.tap()
        let bar = app.otherElements["nowPlayingBar"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        XCTAssertTrue(bar.staticTexts["Kapitola XIV"].waitForExistence(timeout: 3))
        bar.swipeLeft()
        XCTAssertTrue(bar.staticTexts["Kapitola XV"].waitForExistence(timeout: 3), "swiping left goes to the next chapter")
        bar.swipeRight()
        XCTAssertTrue(bar.staticTexts["Kapitola XIV"].waitForExistence(timeout: 3), "swiping right goes back a chapter")
    }

    func testSwipingTheCoverInThePlayerMovesBetweenChapters() throws {
        let app = XCUIApplication()
        app.launch()
        let book = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Ukážka novej verzie")).firstMatch
        XCTAssertTrue(book.waitForExistence(timeout: 20))
        book.tap()
        let chapter = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Kapitola XIV")).firstMatch
        XCTAssertTrue(chapter.waitForExistence(timeout: 5))
        chapter.tap()
        let bar = app.otherElements["nowPlayingBar"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        let cover = app.descendants(matching: .any)["playerCover"]
        XCTAssertTrue(cover.waitForExistence(timeout: 5), "the full player opens")
        // The book page behind lists every chapter, so only the player's own title counts.
        let playing = app.staticTexts["playerChapter"]
        func shows(_ title: String) -> Bool {
            let named = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", title), object: playing)
            return XCTWaiter.wait(for: [named], timeout: 3) == .completed
        }
        XCTAssertEqual(playing.label, "Kapitola XIV")
        cover.swipeLeft()
        XCTAssertTrue(shows("Kapitola XV"), "swiping the cover left goes to the next chapter")
        cover.swipeRight()
        XCTAssertTrue(shows("Kapitola XIV"), "swiping it right goes back a chapter")
        XCTAssertTrue(app.buttons["Back 15 seconds"].exists, "the player stays open")
    }
}
