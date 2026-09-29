import XCTest
@testable import AudiobookifyKit

final class CoverTests: XCTestCase {
    private final class Quiet: Narrator {
        let sampleRate = 22050
        func say(_ text: String, lengthScale: Float) async throws -> [Float] { [Float](repeating: 0.1, count: 2205) }
    }
    private let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3])
    private func temp() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }

    func testTheBooksCoverIsKeptBesideItsChapters() async throws {
        var book = Book(title: "Povesti", author: "A", chapters: [Chapter(title: "Úvod", text: "Veta.")], language: "sk")
        book.cover = png; book.coverMime = "image/png"
        let result = try await Converter(library: temp(), narrator: { _ in Quiet() })
            .convert(ConversionRequest(book: book, chapters: nil, language: nil, speed: .normal, singleFile: false), progress: { _ in })
        XCTAssertEqual(try Data(contentsOf: result.folder.appendingPathComponent("cover.png")), png)
        XCTAssertEqual(LibraryListing.read(result.folder)?.cover?.lastPathComponent, "cover.png")
    }

    func testABookWithoutACoverHasNone() async throws {
        let book = Book(title: "Povesti", author: "A", chapters: [Chapter(title: "Úvod", text: "Veta.")], language: "sk")
        let result = try await Converter(library: temp(), narrator: { _ in Quiet() })
            .convert(ConversionRequest(book: book, chapters: nil, language: nil, speed: .normal, singleFile: false), progress: { _ in })
        XCTAssertNil(LibraryListing.read(result.folder)?.cover)
    }

    func testICloudListsTheCoverWhenItIsHere() {
        let library = URL(fileURLWithPath: "/tmp/Cloud/Documents")
        func item(_ path: String, here: Bool = true) -> CloudItem {
            CloudItem(url: library.appendingPathComponent(path), isDownloaded: here, isDownloading: false, percent: 0)
        }
        let listed = CloudIndex.books(from: [item("P/audiobook.json"), item("P/01 A.m4a"), item("P/cover.jpg")],
                                      in: library, manifest: { _ in [:] })
        XCTAssertEqual(listed.first?.book.cover?.lastPathComponent, "cover.jpg")
        XCTAssertEqual(CloudIndex.coversToFetch([item("P/cover.jpg", here: false), item("Q/cover.png")]).map(\.lastPathComponent), ["cover.jpg"])
    }
}
