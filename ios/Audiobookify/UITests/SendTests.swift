import XCTest

/// Taps through the real app. Needs a finished book in the simulator app's library
/// (fixtures: see CLAUDE.md, "iPhone UI tests").
final class SendTests: XCTestCase {
    func testSendOpensTheShareSheet() throws {
        let app = XCUIApplication()
        app.launch()
        // A row reads as its title followed by its length.
        let book = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Ukážka novej verzie")).firstMatch
        XCTAssertTrue(book.waitForExistence(timeout: 20), "the book is listed")
        book.tap()
        let send = app.buttons.matching(NSPredicate(format: "label == %@", "Send")).firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        XCTAssertTrue(send.isEnabled, "Send is available for a book on the phone")
        send.tap()
        // The system share sheet: its own view, or its Copy action.
        let sheet = app.otherElements["ActivityListView"].firstMatch
        let copy = app.buttons["Copy"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 8) || copy.exists, "the share sheet opens")
    }
}
