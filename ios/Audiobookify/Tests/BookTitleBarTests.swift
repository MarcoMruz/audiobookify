import XCTest
@testable import Audiobookify

final class BookTitleBarTests: XCTestCase {
    func testAtTheTopTheBarLeavesTheTitleToThePage() {
        XCTAssertFalse(BookTitleBar.showsTitle(scrolled: 0))
        XCTAssertFalse(BookTitleBar.showsTitle(scrolled: BookTitleBar.titleGone - 1))
    }

    func testOnceTheTitleIsUnderTheBarTheBarSaysIt() {
        XCTAssertTrue(BookTitleBar.showsTitle(scrolled: BookTitleBar.titleGone))
        XCTAssertTrue(BookTitleBar.showsTitle(scrolled: 2_000))
    }

    func testPullingDownPastTheTopShowsNothing() {
        XCTAssertFalse(BookTitleBar.showsTitle(scrolled: -80))
    }
}
