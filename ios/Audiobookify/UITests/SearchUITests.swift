import XCTest

/// Search's two sections. Needs the finished book the other UI tests have.
final class SearchUITests: XCTestCase {
    func testAuthorsComeFirstThenTheAudiobooks() throws {
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Search"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        keep(app, "search-empty")
        let authors = app.staticTexts["Authors"], audiobooks = app.staticTexts["Audiobooks"]
        XCTAssertTrue(authors.waitForExistence(timeout: 3))
        XCTAssertTrue(audiobooks.exists)
        XCTAssertLessThan(authors.frame.minY, audiobooks.frame.minY, "authors are above the audiobooks")
        app.typeText(ProcessInfo.processInfo.environment["SEARCH_QUERY"] ?? "ukazka")
        keep(app, "search-typed")
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("abk-ui-\(name).png")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url)
        print("SNAPSHOT \(url.path)")
    }
}
