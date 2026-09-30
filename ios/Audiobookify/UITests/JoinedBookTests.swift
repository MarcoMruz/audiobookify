import XCTest

/// A book saved as one joined file lists its chapters too. Needs "Spojená ukážka",
/// the fixture book made with "Join into one file" (see CLAUDE.md).
final class JoinedBookTests: XCTestCase {
    func testAJoinedBookShowsAndPlaysItsChapters() throws {
        let app = XCUIApplication()
        app.launch()
        let book = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Spojená ukážka")).firstMatch
        XCTAssertTrue(book.waitForExistence(timeout: 20))
        book.tap()
        let second = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Kapitola XV")).firstMatch
        XCTAssertTrue(second.waitForExistence(timeout: 5), "the joined book's chapters are listed")
        second.tap()
        let bar = app.otherElements["nowPlayingBar"]
        XCTAssertTrue(bar.staticTexts["Kapitola XV"].waitForExistence(timeout: 5), "tapping a chapter plays from it")
    }
}
