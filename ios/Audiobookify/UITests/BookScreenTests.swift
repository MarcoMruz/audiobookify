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
}
