import XCTest
import ZIPFoundation
@testable import AudiobookifyKit

final class EPUBTests: XCTestCase {
    private func sample(_ path: String) -> URL { VoiceReference.root.appendingPathComponent(path) }

    func testWholeBooksReadAsPythonReadsThem() throws {
        for name in ["slovak-epub", "alice-epub"] {
            let fixture = Parity.book(name)
            let book = try EPUB.read(sample(fixture.source))
            XCTAssertEqual(book.title, fixture.title, name)
            XCTAssertEqual(book.author, fixture.author, name)
            XCTAssertEqual(book.language, fixture.language, name)
            XCTAssertEqual(book.genre, fixture.genre, name)
            XCTAssertEqual(book.chapters.map(\.title), fixture.chapters.map(\.title), name)
            for (got, want) in zip(book.chapters, fixture.chapters) {
                XCTAssertEqual(got.text, want.text, "\(name)/\(want.title)")
            }
        }
    }

    func testAFileThatIsNotAnEPUBIsAPlainError() {
        let junk = FileManager.default.temporaryDirectory.appendingPathComponent("junk.epub")
        try? Data("not a zip".utf8).write(to: junk)
        XCTAssertThrowsError(try EPUB.read(junk)) { XCTAssertEqual($0 as? ReadingError, .unreadableFile) }
    }

    func testAnEncryptedEPUBIsAPlainError() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("drm.epub")
        try? FileManager.default.removeItem(at: url)
        let archive = try XCTUnwrap(Archive(url: url, accessMode: .create))
        for (path, body) in [("META-INF/container.xml", "<container/>"), ("META-INF/encryption.xml", "<encryption/>")] {
            let data = Data(body.utf8)
            try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(data.count)) { position, size in
                data.subdata(in: Int(position)..<Int(position) + size)
            }
        }
        XCTAssertThrowsError(try EPUB.read(url)) { XCTAssertEqual($0 as? ReadingError, .drmProtected) }
    }
}
