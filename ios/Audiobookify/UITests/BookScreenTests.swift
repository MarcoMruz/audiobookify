import XCTest

/// Reaching a book's page. Needs the same finished book as SendTests.
final class BookScreenTests: XCTestCase {
    private let title = "Ukážka novej verzie"

    func testABookFoundBySearchOpens() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Search"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Search"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        app.typeText("ukazka")
        let found = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 3))
        found.tap()
        XCTAssertTrue(app.staticTexts["Chapters"].waitForExistence(timeout: 5), "the book's page opens")
    }

    /// Needs a book long enough to scroll: "Dlhá kniha", twenty short chapters (see CLAUDE.md).
    func testScrolledDownTheBarNamesTheBook() throws {
        let long = "Dlhá kniha"
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Search"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Search"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        app.typeText("dlha")
        let found = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", long)).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 3))
        found.tap()
        XCTAssertTrue(app.staticTexts["Chapters"].waitForExistence(timeout: 5))
        let inBar = app.navigationBars.staticTexts[long]
        XCTAssertFalse(inBar.exists, "at the top the page itself says the title")
        app.swipeUp(); app.swipeUp()
        XCTAssertTrue(inBar.waitForExistence(timeout: 3), "scrolled down, the bar says which book this is")
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast)
        XCTAssertFalse(inBar.waitForExistence(timeout: 1.5), "back at the top it goes again")
    }
}
