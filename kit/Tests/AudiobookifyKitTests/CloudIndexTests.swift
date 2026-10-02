import XCTest
@testable import AudiobookifyKit

final class CloudIndexTests: XCTestCase {
    let library = URL(fileURLWithPath: "/tmp/Cloud/Documents")
    private func item(_ path: String, here: Bool = true, downloading: Bool = false, percent: Double = 0) -> CloudItem {
        CloudItem(url: library.appendingPathComponent(path), isDownloaded: here, isDownloading: downloading, percent: percent)
    }
    private let manifest: (URL) -> [String: Any] = { folder in
        ["id": "abc", "title": folder.lastPathComponent == "Povesti" ? "Povesti" : "Iná", "author": "A", "kind": "chapters",
         "chapters": [["title": "Úvod", "seconds": 60.0], ["title": "Soľ", "seconds": 90.0]], "total_seconds": 150.0,
         "created": "2026-09-29T07:00:00+00:00"]
    }

    func testABookWithAudioStillInICloudIsListedAsInICloud() {
        let items = [item("Povesti/audiobook.json"), item("Povesti/01 Úvod.m4a", here: false), item("Povesti/02 Soľ.m4a", here: false)]
        let listed = CloudIndex.books(from: items, in: library, manifest: manifest)
        XCTAssertEqual(listed.map(\.book.title), ["Povesti"])
        XCTAssertEqual(listed[0].book.chapters.map(\.title), ["Úvod", "Soľ"])
        XCTAssertEqual(listed[0].state, .inCloud)
    }

    func testABookBeingFetchedShowsHowFar() {
        let items = [item("Povesti/audiobook.json"), item("Povesti/01 Úvod.m4a", here: true),
                     item("Povesti/02 Soľ.m4a", here: false, downloading: true, percent: 40)]
        XCTAssertEqual(CloudIndex.books(from: items, in: library, manifest: manifest)[0].state, .downloading(0.7))
    }

    func testAllAudioHereIsHere() {
        let items = [item("Povesti/audiobook.json"), item("Povesti/01 Úvod.m4a"), item("Povesti/02 Soľ.m4a")]
        XCTAssertEqual(CloudIndex.books(from: items, in: library, manifest: manifest)[0].state, .here)
    }

    func testFoldersWithoutAudioAndHiddenFoldersAreNotBooks() {
        let items = [item("Notes/readme.txt"), item(".Povesti-1-working/01 A.m4a"), item("Povesti/Inbox.txt")]
        XCTAssertEqual(CloudIndex.books(from: items, in: library, manifest: manifest).count, 0)
    }

    func testManifestsNotYetHereAreFetchedFirst() {
        let items = [item("Povesti/audiobook.json", here: false), item("Povesti/01 Úvod.m4a", here: false), item("Iná/audiobook.json")]
        XCTAssertEqual(CloudIndex.manifestsToFetch(items).map { $0.deletingLastPathComponent().lastPathComponent }, ["Povesti"])
    }

    func testABookWhoseManifestHasNotArrivedIsStillListed() {
        let items = [item("Povesti/audiobook.json", here: false), item("Povesti/01 Úvod.m4a", here: false)]
        let listed = CloudIndex.books(from: items, in: library, manifest: { _ in [:] })
        XCTAssertEqual(listed.map(\.book.title), ["Povesti"])
        XCTAssertEqual(listed[0].book.chapters.map(\.file), ["01 Úvod.m4a"])
    }

    func testNamesAreComposedAndOrderedAsTheMacOrdersThem() {
        let items = [item("Povesti/audiobook.json"), item("Povesti/02 So\u{6C}\u{30C}.m4a"), item("Povesti/01 Úvod.m4a")]
        let files = CloudIndex.books(from: items, in: library, manifest: manifest)[0].book.chapters.map(\.file)
        XCTAssertEqual(files.map { Array($0.unicodeScalars) }, ["01 Úvod.m4a", "02 So\u{13E}.m4a"].map { Array($0.unicodeScalars) })
    }

    func testACoverStillInICloudIsComing() {
        let cover = LibraryListing.coverNames[0]
        let items = [item("Povesti/audiobook.json"), item("Povesti/01 Úvod.m4a"), item("Povesti/02 Soľ.m4a"),
                     item("Povesti/\(cover)", here: false)]
        let book = CloudIndex.books(from: items, in: library, manifest: manifest)[0].book
        XCTAssertNil(book.cover)
        XCTAssertTrue(book.coverComing, "a picture is on its way: not the title tile yet")
    }

    func testABookWithoutACoverHasNoneComing() {
        let items = [item("Povesti/audiobook.json"), item("Povesti/01 Úvod.m4a"), item("Povesti/02 Soľ.m4a")]
        XCTAssertFalse(CloudIndex.books(from: items, in: library, manifest: manifest)[0].book.coverComing)
    }

    func testACoverHereIsNotComing() {
        let cover = LibraryListing.coverNames[0]
        let items = [item("Povesti/audiobook.json"), item("Povesti/01 Úvod.m4a"), item("Povesti/02 Soľ.m4a"), item("Povesti/\(cover)")]
        let book = CloudIndex.books(from: items, in: library, manifest: manifest)[0].book
        XCTAssertNotNil(book.cover)
        XCTAssertFalse(book.coverComing)
    }
}
