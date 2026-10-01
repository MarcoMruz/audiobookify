import XCTest

/// The front page's shelves. Needs a finished book without a genre, as the other UI tests have.
final class ShelvesUITests: XCTestCase {
    func testAShelfOpensAndABookMovesToANewGenre() throws {
        let app = XCUIApplication()
        app.launch()
        let other = app.buttons["Other"]
        XCTAssertTrue(other.waitForExistence(timeout: 20), "books without a genre are on Other")
        keep(app, "shelves")
        other.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "audiobook")).firstMatch
            .waitForExistence(timeout: 3), "the header says how many")
        keep(app, "shelf")

        app.buttons["More"].firstMatch.tap()
        app.buttons["Genre"].tap()
        app.buttons["New genre…"].tap()
        app.typeText("Skúška")
        app.buttons["Save"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        let moved = app.buttons["Skúška"]
        XCTAssertTrue(moved.waitForExistence(timeout: 3), "the new genre is a shelf")

        // Back to its own genre, so the other UI tests find it where it was.
        moved.tap()
        app.buttons["More"].firstMatch.tap()
        app.buttons["Genre"].tap()
        app.buttons["The book's own genre"].tap()
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("abk-ui-\(name).png")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url)
        print("SNAPSHOT \(url.path)")
    }
}
