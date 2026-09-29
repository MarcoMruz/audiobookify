import XCTest
@testable import AudiobookifyKit

final class ComposedNamesTests: XCTestCase {
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func testANameIsWrittenComposed() throws {
        let dir = try folder()
        let source = dir.appendingPathComponent("tmp-1")
        try Data().write(to: source)
        let moved = try ComposedNames.move(source, to: dir, named: "02 So\u{13E} nad zlato.m4a")
        let names = ComposedNames.namesOnDisk(in: dir)
        XCTAssertEqual(names.map { Array($0.unicodeScalars) }, [Array("02 So\u{13E} nad zlato.m4a".unicodeScalars)])
        XCTAssertTrue(FileManager.default.fileExists(atPath: moved.path))
    }

    func testADecomposedNameIsComposedToo() throws {
        let dir = try folder()
        let source = dir.appendingPathComponent("tmp-2")
        try Data().write(to: source)
        _ = try ComposedNames.move(source, to: dir, named: "Sol\u{30C}.m4a")
        XCTAssertEqual(ComposedNames.namesOnDisk(in: dir).first.map { Array($0.unicodeScalars) }, Array("So\u{13E}.m4a".unicodeScalars))
    }

    func testAConvertedBookHasComposedNames() async throws {
        let library = try folder()
        final class Quiet: Narrator { let sampleRate = 22050; func say(_ t: String, lengthScale: Float) async throws -> [Float] { [Float](repeating: 0.1, count: 2205) } }
        let book = Book(title: "Soľ nad zlato", author: "A", chapters: [Chapter(title: "Úvod", text: "Veta.")], language: "sk")
        let result = try await Converter(library: library, narrator: { _ in Quiet() })
            .convert(ConversionRequest(book: book, chapters: nil, language: nil, speed: .normal, singleFile: false), progress: { _ in })
        XCTAssertEqual(ComposedNames.namesOnDisk(in: library).map { Array($0.unicodeScalars) }, [Array("Soľ nad zlato".unicodeScalars)])
        XCTAssertTrue(ComposedNames.namesOnDisk(in: result.folder).contains { Array($0.unicodeScalars) == Array("01 Úvod.m4a".unicodeScalars) })
    }
}
