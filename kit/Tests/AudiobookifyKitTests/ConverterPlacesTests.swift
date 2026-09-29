import XCTest
@testable import AudiobookifyKit

private final class QuietNarrator: Narrator {
    let sampleRate = 22050
    func say(_ text: String, lengthScale: Float) async throws -> [Float] { [Float](repeating: 0.1, count: 2205) }
}

final class ConverterPlacesTests: XCTestCase {
    func testALibraryThatDoesNotExistYetIsMade() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let converter = Converter(library: root.appendingPathComponent("Library"),
                                  workingRoot: root.appendingPathComponent("Working"), narrator: { _ in QuietNarrator() })
        let book = Book(title: "Kniha", author: "A", chapters: [Chapter(title: "Úvod", text: "Veta.")], language: "sk")
        let result = try await converter.convert(ConversionRequest(book: book, chapters: nil, language: nil, speed: .normal,
                                                                   singleFile: false), progress: { _ in })
        XCTAssertEqual(result.folder.deletingLastPathComponent().lastPathComponent, "Library")
    }
}
