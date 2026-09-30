import XCTest

/// The bar along the bottom. Needs the same finished book as SendTests, not yet listened to.
final class TabsTests: XCTestCase {
    func testTheFourListsAndSearch() throws {
        let app = XCUIApplication()
        app.launch()
        let tabs = ["All", "Not finished", "Listened to", "Favourites"]
        tabs.forEach { XCTAssertTrue(app.tabBars.buttons[$0].waitForExistence(timeout: 20), $0) }

        app.tabBars.buttons["Favourites"].tap()
        XCTAssertTrue(app.staticTexts["No favourites yet."].waitForExistence(timeout: 3))

        app.tabBars.buttons["Not finished"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Ukážka novej verzie")).firstMatch
            .waitForExistence(timeout: 3), "a book not listened to is not finished")

        app.tabBars.buttons["Search"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        // Focused on its own: typing works without tapping the field first.
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3), "the keyboard is up")
        app.typeText("ukazka")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Ukážka novej verzie")).firstMatch
            .waitForExistence(timeout: 3), "search ignores accents")
    }

    func testSearchOpensEveryTimeAndATapOutsidePutsTheKeyboardAway() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Search"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Search"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3), "the keyboard is up")
        // Empty space below the results, well clear of the field and the keyboard.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3), "a tap outside puts the keyboard away")
        // Away to a list and back: the field is ready again.
        app.buttons["All"].tap()
        XCTAssertTrue(app.tabBars.buttons["Search"].waitForExistence(timeout: 3))
        app.tabBars.buttons["Search"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3), "the keyboard is up the second time too")
    }
}
