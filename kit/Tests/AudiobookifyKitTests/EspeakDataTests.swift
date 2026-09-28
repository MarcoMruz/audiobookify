import XCTest
@testable import AudiobookifyKit

final class EspeakDataTests: XCTestCase {
    private let fm = FileManager.default

    private func deepData() throws -> URL {
        let deep = fm.temporaryDirectory
            .appendingPathComponent(String(repeating: "very-long-folder-name/", count: 8))
            .appendingPathComponent("espeak-ng-data")
        try fm.createDirectory(at: deep, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: deep.appendingPathComponent("phontab"))
        return deep
    }

    private func shortRoot() -> URL {
        URL(fileURLWithPath: "/tmp/abk-\(UUID().uuidString.prefix(6))")
    }

    func testAShortPathIsUsedAsItIs() throws {
        let bundled = URL(fileURLWithPath: "/tmp/abk/espeak-ng-data")
        XCTAssertEqual(try EspeakData.resolve(bundled: bundled, shortRoots: [shortRoot()]), bundled)
    }

    func testALongBundlePathIsMirroredToAShortOne() throws {
        let resolved = try EspeakData.resolve(bundled: try deepData(), shortRoots: [shortRoot()])
        XCTAssertLessThanOrEqual(resolved.path.utf8.count, EspeakData.maxPathBytes)
        XCTAssertTrue(fm.fileExists(atPath: resolved.appendingPathComponent("phontab").path))
    }

    /// The simulator's own temporary folder is itself too long for espeak-ng.
    func testAPlaceThatIsStillTooLongIsPassedOverForTheNext() throws {
        let tooLong = fm.temporaryDirectory
            .appendingPathComponent(String(repeating: "x", count: 160))
        let short = shortRoot()
        let resolved = try EspeakData.resolve(bundled: try deepData(), shortRoots: [tooLong, short])
        XCTAssertTrue(resolved.path.hasPrefix(short.path))
    }

    func testNoShortEnoughPlaceIsAnErrorNotSilence() throws {
        let tooLong = fm.temporaryDirectory.appendingPathComponent(String(repeating: "x", count: 160))
        XCTAssertThrowsError(try EspeakData.resolve(bundled: try deepData(), shortRoots: [tooLong]))
    }
}
