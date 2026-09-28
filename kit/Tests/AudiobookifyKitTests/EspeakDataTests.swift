import XCTest
@testable import AudiobookifyKit

final class EspeakDataTests: XCTestCase {
    func testAShortPathIsUsedAsItIs() throws {
        let bundled = URL(fileURLWithPath: "/tmp/abk/espeak-ng-data")
        XCTAssertEqual(try EspeakData.resolve(bundled: bundled, shortRoot: URL(fileURLWithPath: "/tmp/x")), bundled)
    }

    func testALongBundlePathIsMirroredToAShortOne() throws {
        let fm = FileManager.default
        let deep = fm.temporaryDirectory
            .appendingPathComponent(String(repeating: "very-long-folder-name/", count: 8))
            .appendingPathComponent("espeak-ng-data")
        try fm.createDirectory(at: deep, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: deep.appendingPathComponent("phontab"))
        let short = fm.temporaryDirectory.appendingPathComponent("abk-\(UUID().uuidString.prefix(6))")

        let resolved = try EspeakData.resolve(bundled: deep, shortRoot: short)

        XCTAssertLessThanOrEqual(resolved.path.utf8.count, EspeakData.maxPathBytes)
        XCTAssertTrue(fm.fileExists(atPath: resolved.appendingPathComponent("phontab").path))
    }
}
