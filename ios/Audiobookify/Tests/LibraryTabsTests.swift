import AudiobookifyKit
import XCTest
@testable import Audiobookify

final class LibraryTabsTests: XCTestCase {
    private static func book(_ title: String, author: String = "Pavol Dobšinský") -> LibraryBook {
        LibraryBook(stableID: title, title: title, author: author, folder: URL(fileURLWithPath: "/tmp/\(title)"), kind: "chapters",
                    chapterCount: 1, totalSeconds: 60, created: "", chapters: [LibraryChapter(title: "K", seconds: 60, file: "01 K.m4a")])
    }
    private let heard = book("Heard"), started = book("Started"), fresh = book("Fresh"), loved = book("Loved")
    private var all: [LibraryBook] { [fresh, heard, started, loved] }

    private func books(_ tab: LibraryTab) -> [String] {
        let heard = heard, started = started, loved = loved
        return LibraryTabs.books(for: tab, in: all, isFinished: { $0 == heard }, hasPlace: { $0 == started },
                                 isFavourite: { $0 == loved }).map(\.title)
    }

    func testTheTabsAreInHerOrder() {
        XCTAssertEqual(LibraryTab.allCases, [.all, .notFinished, .listenedTo, .favourites])
    }

    func testAudiobooksIsEverything() {
        XCTAssertEqual(books(.all), ["Fresh", "Heard", "Started", "Loved"])
    }

    func testNotFinishedIsWhatIsStartedFirstThenWhatIsUnread() {
        XCTAssertEqual(books(.notFinished), ["Started", "Fresh", "Loved"])
    }

    func testListenedToIsWhatWasHeardToTheEnd() {
        XCTAssertEqual(books(.listenedTo), ["Heard"])
    }

    func testFavouritesAreTheFavourites() {
        XCTAssertEqual(books(.favourites), ["Loved"])
    }

    func testSearchFindsTitlesAndAuthorsWithoutAccents() {
        let books = [Self.book("Soľ nad zlato"), Self.book("Alica v krajine zázrakov", author: "Lewis Carroll")]
        XCTAssertEqual(LibraryTabs.search("sol", in: books).map(\.title), ["Soľ nad zlato"])
        XCTAssertEqual(LibraryTabs.search("  CARROLL ", in: books).map(\.title), ["Alica v krajine zázrakov"])
        XCTAssertEqual(LibraryTabs.search("dobsinsky", in: books).count, 1)
        XCTAssertEqual(LibraryTabs.search("", in: books).count, 2, "nothing typed: everything")
        XCTAssertEqual(LibraryTabs.search("kniha", in: books).count, 0)
    }

    func testEveryTabSaysHowBooksGetThere() {
        for tab in LibraryTab.allCases {
            XCTAssertFalse(tab.title.isEmpty); XCTAssertFalse(tab.emptyHint.isEmpty)
        }
        XCTAssertEqual(LibraryTab.listenedTo.title, "Listened to")
        XCTAssertEqual(LibraryTab.favourites.title, "Favourites")
        XCTAssertEqual(LibraryTab.allCases.map(\.tabLabel), ["All", "Not finished", "Listened to", "Favourites"])
        XCTAssertEqual(LibraryTab.all.title, "Audiobooks")
    }
}

final class TabLabelTests: XCTestCase {
    func testOnlyTheSelectedTabShowsItsWord() {
        XCTAssertEqual(MainTab.list(.notFinished).visibleText(selected: .list(.notFinished)), "Not finished")
        XCTAssertNil(MainTab.list(.notFinished).visibleText(selected: .list(.all)))
        XCTAssertNil(MainTab.list(.all).visibleText(selected: .search))
        XCTAssertEqual(MainTab.list(.all).visibleText(selected: .list(.all)), "All")
    }

    func testEveryTabKeepsItsNameForVoiceOver() {
        XCTAssertEqual(LibraryTab.allCases.map { MainTab.list($0).spokenName }, ["All", "Not finished", "Listened to", "Favourites"])
    }
}
