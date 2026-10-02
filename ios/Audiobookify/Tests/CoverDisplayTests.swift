import XCTest
@testable import Audiobookify

final class CoverDisplayTests: XCTestCase {
    func testAPictureReadIsShown() {
        XCTAssertEqual(CoverDisplay.show(hasFile: true, coming: false, imageLoaded: true, finishedReading: true), .picture)
    }

    func testACoverStillInICloudShowsLoading() {
        XCTAssertEqual(CoverDisplay.show(hasFile: false, coming: true, imageLoaded: false, finishedReading: false), .loading)
    }

    func testACoverBeingReadShowsLoading() {
        XCTAssertEqual(CoverDisplay.show(hasFile: true, coming: false, imageLoaded: false, finishedReading: false), .loading)
    }

    func testABookWithoutACoverShowsItsTitle() {
        XCTAssertEqual(CoverDisplay.show(hasFile: false, coming: false, imageLoaded: false, finishedReading: false), .titleTile)
    }

    func testACoverThatCannotBeReadFallsBackToTheTitle() {
        XCTAssertEqual(CoverDisplay.show(hasFile: true, coming: false, imageLoaded: false, finishedReading: true), .titleTile)
    }
}
