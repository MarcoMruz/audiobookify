import AudiobookifyKit
import XCTest
@testable import Audiobookify

final class ShelvesTests: XCTestCase {
    private static func book(_ title: String, genre: String? = nil, seconds: [Double] = [60],
                             kind: String = "chapters") -> LibraryBook {
        let chapters = seconds.enumerated().map { LibraryChapter(title: "K\($0.offset)", seconds: $0.element, file: "0\($0.offset).m4a") }
        return LibraryBook(stableID: title, title: title, author: "A", folder: URL(fileURLWithPath: "/tmp/\(title)"), kind: kind,
                           chapterCount: chapters.count, totalSeconds: seconds.reduce(0, +), created: "", chapters: chapters,
                           genre: genre)
    }

    private func shelves(_ books: [LibraryBook], chosen: [String: String] = [:]) -> [(String, [String])] {
        Shelves.shelves(books, chosen: { chosen[$0.title] }).map { ($0.name, $0.books.map(\.title)) }
    }

    func testBooksAreShelvedByGenreInAlphabeticalOrderWithOtherLast() {
        let got = shelves([Self.book("A", genre: "Rozprávky"), Self.book("B"), Self.book("C", genre: "Detektívky"),
                           Self.book("D", genre: "Rozprávky")])
        XCTAssertEqual(got.map(\.0), ["Detektívky", "Rozprávky", Wording.otherGenre])
        XCTAssertEqual(got[1].1, ["A", "D"], "books keep the library's order")
        XCTAssertEqual(got[2].1, ["B"])
    }

    func testAccentedNamesSortAsSheReadsThem() {
        XCTAssertEqual(shelves([Self.book("A", genre: "Zvieratá"), Self.book("B", genre: "Čítanky"),
                                Self.book("C", genre: "Cesty")]).map(\.0), ["Cesty", "Čítanky", "Zvieratá"])
    }

    func testTheGenreSheChoseWinsOverTheBooksOwn() {
        let got = shelves([Self.book("A", genre: "Fiction"), Self.book("B")], chosen: ["A": "Rozprávky", "B": "Rozprávky"])
        XCTAssertEqual(got.map(\.0), ["Rozprávky"])
        XCTAssertEqual(got[0].1, ["A", "B"])
    }

    func testTheSameGenreSpelledInAnotherCaseIsOneShelf() {
        let got = shelves([Self.book("A", genre: "Fantasy"), Self.book("B", genre: "fantasy ")])
        XCTAssertEqual(got.map(\.0), ["Fantasy"])
        XCTAssertEqual(got[0].1, ["A", "B"])
    }

    func testAnEmptyLibraryHasNoShelves() {
        XCTAssertTrue(shelves([]).isEmpty)
    }

    func testTheGenresToChooseFromLeaveOutOther() {
        let names = Shelves.genres([Self.book("A", genre: "Fantasy"), Self.book("B")], chosen: { _ in nil })
        XCTAssertEqual(names, ["Fantasy"])
    }

    func testANewGenreIsItsNameWithoutTheSpaceAround() {
        XCTAssertEqual(Shelves.named("  Rozprávky "), "Rozprávky")
        XCTAssertNil(Shelves.named("   "), "an empty name changes nothing")
    }

    func testHowFarSheListenedCountsTheChaptersBeforeHerPlace() {
        let book = Self.book("A", seconds: [100, 100, 200])
        XCTAssertEqual(Shelves.listened(book, place: nil, isFinished: false), 0)
        XCTAssertEqual(Shelves.listened(book, place: ResumePosition(file: "01.m4a", seconds: 100, at: 0), isFinished: false), 0.5)
        XCTAssertEqual(Shelves.listened(book, place: nil, isFinished: true), 1)
        XCTAssertEqual(Shelves.listened(book, place: ResumePosition(file: "gone.m4a", seconds: 50, at: 0), isFinished: false), 0,
                       "a place in a file the book no longer has says nothing")
    }

    func testAJoinedBookCountsItsOneFile() {
        let joined = LibraryBook(stableID: "J", title: "J", author: "A", folder: URL(fileURLWithPath: "/tmp/J"), kind: "single",
                                 chapterCount: 3, totalSeconds: 400, created: "",
                                 chapters: [LibraryChapter(title: "J", seconds: 0, file: "J.m4b")])
        XCTAssertEqual(Shelves.listened(joined, place: ResumePosition(file: "J.m4b", seconds: 100, at: 0), isFinished: false), 0.25)
    }

    func testEachShelfHasItsOwnTwoColours() {
        let fantasy = Shelves.hues(for: "Fantasy")
        XCTAssertEqual(fantasy.top, Shelves.hues(for: "Fantasy").top, "the same every time")
        XCTAssertNotEqual(fantasy.top, fantasy.bottom)
        XCTAssertNotEqual(fantasy.top, Shelves.hues(for: "Rozprávky").top)
        XCTAssert((0..<1).contains(fantasy.bottom))
    }
}
