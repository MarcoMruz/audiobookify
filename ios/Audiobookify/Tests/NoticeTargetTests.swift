import AudiobookifyKit
import XCTest
@testable import Audiobookify

final class NoticeTargetTests: XCTestCase {
    private let failed = Notice.failed(title: "Malý princ", message: "The audio couldn't be saved.",
                                       suggestion: "Make sure there's enough free space, then try again.")

    func testEachNoticeSaysWhereItsTapGoes() {
        XCTAssertEqual(NoticeTarget(userInfo: Notice.ready(title: "M", folder: "M").userInfo), .play(folder: "M"))
        XCTAssertEqual(NoticeTarget(userInfo: failed.userInfo),
                       .failed(title: "Malý princ", message: "The audio couldn't be saved.",
                               suggestion: "Make sure there's enough free space, then try again."))
        XCTAssertEqual(NoticeTarget(userInfo: Notice.paused(title: "M").userInfo), .paused(title: "M"))
        XCTAssertNil(NoticeTarget(userInfo: [:]))
        XCTAssertNil(NoticeTarget(userInfo: ["kind": "failed"]))
    }

    func testAFailureSaysWhatHappenedWhatToDoAndWhereThingsStand() throws {
        let target = try XCTUnwrap(NoticeTarget(userInfo: failed.userInfo))
        let alone = try XCTUnwrap(NoticeExplanation.explain(target, othersMaking: 0, stillMaking: false))
        XCTAssertEqual(alone.message, "“Malý princ” couldn't be made")
        XCTAssertEqual(alone.suggestion, "The audio couldn't be saved. Make sure there's enough free space, then try again.\n\n"
                       + "Nothing was added to your library. To try again, open the book once more.")
        let busy = try XCTUnwrap(NoticeExplanation.explain(target, othersMaking: 2, stillMaking: false))
        XCTAssertTrue(busy.suggestion.hasSuffix("\n\nThe other 2 books are still being made."))
    }

    func testAPauseSaysItIsBeingMadeAgain() throws {
        let explained = try XCTUnwrap(NoticeExplanation.explain(.paused(title: "M"), othersMaking: 0, stillMaking: true))
        XCTAssertEqual(explained.message, "Making “M” again")
        XCTAssertEqual(explained.suggestion, Wording.pausedExplained)
    }

    func testAPauseThatHasSinceFinishedSaysNothing() {
        XCTAssertNil(NoticeExplanation.explain(.paused(title: "M"), othersMaking: 0, stillMaking: false))
    }

    func testReadyNeedsNoWords() {
        XCTAssertNil(NoticeExplanation.explain(.play(folder: "M"), othersMaking: 0, stillMaking: false))
    }
}
