import AudiobookifyKit
import XCTest
@testable import Audiobookify

final class SearchResultsTests: XCTestCase {
    private static func book(_ title: String, by author: String, seconds: [Double] = [3600]) -> LibraryBook {
        let chapters = seconds.enumerated().map { LibraryChapter(title: "K", seconds: $0.element, file: "0\($0.offset).m4a") }
        return LibraryBook(stableID: title, title: title, author: author, folder: URL(fileURLWithPath: "/tmp/\(title)"),
                           kind: "chapters", chapterCount: chapters.count, totalSeconds: seconds.reduce(0, +), created: "",
                           chapters: chapters)
    }

    private let library = [book("Sherlock Holmes", by: "Arthur Conan Doyle"), book("Hobit", by: "J. R. R. Tolkien"),
                           book("Pes baskervillský", by: "Arthur Conan Doyle"), book("Povesti", by: "Pavol Dobšinský"),
                           book("Poznámky", by: "Unknown")]

    func testAuthorsMatchByNameWithoutMindingAccents() {
        XCTAssertEqual(SearchResults.authors("dobsinsky", in: library).map(\.name), ["Pavol Dobšinský"])
        XCTAssertEqual(SearchResults.authors("conan doyle", in: library).map(\.name), ["Arthur Conan Doyle"])
        XCTAssertTrue(SearchResults.authors("hobit", in: library).isEmpty, "a title is not an author")
    }

    func testAnAuthorCarriesAllTheirBooksInLibraryOrder() {
        let doyle = SearchResults.authors("doyle", in: library).first
        XCTAssertEqual(doyle?.books.map(\.title), ["Sherlock Holmes", "Pes baskervillský"])
    }

    func testTheSameAuthorSpelledInAnotherCaseIsOne() {
        let books = [Self.book("A", by: "Pavol Dobšinský"), Self.book("B", by: "pavol dobšinský")]
        XCTAssertEqual(SearchResults.authors("pavol", in: books).map(\.books.count), [2])
        XCTAssertEqual(SearchResults.books(by: "PAVOL DOBŠINSKÝ", in: books).map(\.title), ["A", "B"], "their page has both")
    }

    func testWithNothingTypedEveryAuthorShowsMostBooksFirst() {
        XCTAssertEqual(SearchResults.authors("", in: library).map(\.name),
                       ["Arthur Conan Doyle", "J. R. R. Tolkien", "Pavol Dobšinský"])
    }

    func testAnUnknownAuthorIsNeverListed() {
        XCTAssertTrue(SearchResults.authors("unknown", in: library).isEmpty)
    }

    func testAnAuthorsInitialsAreTheFirstAndLastName() {
        XCTAssertEqual(SearchResults.initials("Arthur Conan Doyle"), "AD")
        XCTAssertEqual(SearchResults.initials("Homér"), "H")
        XCTAssertEqual(SearchResults.initials("  "), "")
    }

    func testABookStartedSaysHowFarAndHowMuchIsLeft() {
        let book = Self.book("A", by: "B", seconds: [3600, 3600])
        let place = ResumePosition(file: "01.m4a", seconds: 1800, at: 0)
        XCTAssertEqual(SearchResults.detail(book, place: place, isFinished: false), "75% · 30 minutes left")
    }

    func testABookNotStartedSaysItsLength() {
        let book = Self.book("A", by: "B", seconds: [3600, 3600])
        XCTAssertEqual(SearchResults.detail(book, place: nil, isFinished: false), "2 chapters · 2 hours")
    }

    func testABookListenedToSaysSo() {
        let book = Self.book("A", by: "B", seconds: [3600])
        XCTAssertEqual(SearchResults.detail(book, place: nil, isFinished: true), "Listened to · 1 chapter · 1 hour")
    }
}
