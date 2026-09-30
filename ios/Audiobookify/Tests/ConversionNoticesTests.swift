import AudiobookifyKit
import XCTest
@testable import Audiobookify

@MainActor
final class ConversionNoticesTests: XCTestCase {
    private func defaults() -> UserDefaults { UserDefaults(suiteName: UUID().uuidString)! }

    func testPermissionIsAskedOnlyOnce() async {
        let centre = FakeCentre()
        let notices = ConversionNotices(centre: centre, defaults: defaults())
        await notices.askOnce(); await notices.askOnce()
        XCTAssertEqual(centre.asked, 1)
    }

    func testANoticeIsPosted() {
        let centre = FakeCentre()
        ConversionNotices(centre: centre, defaults: defaults()).send(.paused(title: "M"))
        XCTAssertEqual(centre.posted, [.paused(title: "M")])
    }

    func testAPausedBookRepeatsOneNoticeInsteadOfStackingThem() {
        // Seen on the phone: each pause of the same book added another notice.
        XCTAssertEqual(Notice.paused(title: "M").id, Notice.paused(title: "M").id)
        XCTAssertNotEqual(Notice.paused(title: "M").id, Notice.paused(title: "N").id)
        XCTAssertNotEqual(Notice.paused(title: "M").id, Notice.failed(title: "M", message: "", suggestion: "").id)
        XCTAssertNotEqual(Notice.ready(title: "M", folder: "M").id, Notice.paused(title: "M").id)
    }

    func testATapWaitsForTheBookToBeListed() async {
        let book = LibraryBook.sample(folder: URL(fileURLWithPath: "/lib/Malý princ"), files: ["01 A.m4a"])
        var listed: [LibraryBook] = []
        var waits = 0
        let found = await NoticeTap.book(folder: "Malý princ", library: { listed },
                                         wait: { waits += 1; if waits == 3 { listed = [book] } })
        XCTAssertEqual(found?.folder, book.folder)
        XCTAssertEqual(waits, 3)
    }

    func testATapForABookThatNeverAppearsGivesUp() async {
        var waits = 0
        let found = await NoticeTap.book(folder: "X", library: { [] }, wait: { waits += 1 }, attempts: 5)
        XCTAssertNil(found)
        XCTAssertEqual(waits, 5)
    }

    func testATapBeforeAnyoneListensIsKept() {
        let delegate = NoticeDelegate()
        var opened: [NoticeTarget] = []
        delegate.tapped(.play(folder: "A"))
        delegate.onTap = { opened.append($0) }
        delegate.tapped(.paused(title: "B"))
        XCTAssertEqual(opened, [.play(folder: "A"), .paused(title: "B")])
    }
}
