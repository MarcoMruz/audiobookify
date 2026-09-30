import AudiobookifyKit
import XCTest
@testable import Audiobookify

/// The whole path on the simulator with the real voice: open, make, list.
@MainActor
final class RealConversionTests: XCTestCase {
    /// The Mac's installed voices; the simulator can read them in place.
    static let macVoices = URL(fileURLWithPath: NSHomeDirectory().components(separatedBy: "/Library/Developer").first!)
        .appendingPathComponent("Library/Application Support/Audiobookify/voices")

    func testARealBookIsMadeOnThePhone() async throws {
        // As the kit's voice tests, this needs the Slovak voice installed on this Mac.
        XCTAssertTrue(FileManager.default.fileExists(atPath: Self.macVoices.appendingPathComponent("sk_SK-lili-medium.onnx").path))
        let temporary = AppPaths.temporary()
        let paths = AppPaths(library: temporary.library, working: temporary.working, inbox: temporary.inbox, voices: Self.macVoices, queue: temporary.queue)
        let model = AppModel(paths: paths, installer: VoiceInstaller(directory: paths.voices))
        await model.prepare()
        XCTAssertEqual(model.setup, .ready)
        await model.open(AppModelBookTests.fixtures.appendingPathComponent("ukazka.md"))
        await model.make()
        let deadline = Date().addingTimeInterval(120)
        while model.library.isEmpty && model.queue.finished.isEmpty && Date() < deadline { try await Task.sleep(for: .milliseconds(200)) }
        let book = try XCTUnwrap(model.library.first, model.queue.finished.map { model.queue.status(of: $0) }.joined())
        XCTAssertEqual(book.title, "Ukážka novej verzie")
        XCTAssertEqual(book.chapters.count, 2)
        XCTAssertGreaterThan(book.totalSeconds, 10)
        XCTAssertTrue(book.chapters.allSatisfy { FileManager.default.fileExists(atPath: book.url(of: $0).path) })
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: paths.inbox.path), [])
    }
}
