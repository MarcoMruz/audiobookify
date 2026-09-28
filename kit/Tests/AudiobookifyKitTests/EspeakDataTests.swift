import XCTest
@testable import AudiobookifyKit

final class EspeakDataTests: XCTestCase {
    private let fm = FileManager.default

    private func deepData(_ tag: String = UUID().uuidString) throws -> URL {
        let deep = fm.temporaryDirectory
            .appendingPathComponent(tag)
            .appendingPathComponent(String(repeating: "very-long-folder-name/", count: 8))
            .appendingPathComponent("espeak-ng-data")
        try fm.createDirectory(at: deep, withIntermediateDirectories: true)
        for name in EspeakData.requiredFiles {
            try Data("data for \(name)".utf8).write(to: deep.appendingPathComponent(name))
        }
        return deep
    }

    private func shortRoot() -> URL {
        URL(fileURLWithPath: "/tmp/abk-\(UUID().uuidString.prefix(6))")
    }

    func testAShortPathIsUsedAsItIs() throws {
        let bundled = shortRoot().appendingPathComponent("espeak-ng-data")
        try fm.createDirectory(at: bundled, withIntermediateDirectories: true)
        for name in EspeakData.requiredFiles {
            try Data("x".utf8).write(to: bundled.appendingPathComponent(name))
        }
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

    func testAHalfCopiedMirrorIsReplacedNotReused() throws {
        let root = shortRoot()
        let half = root.appendingPathComponent("espeak-ng-data")
        try fm.createDirectory(at: half, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: half.appendingPathComponent("phontab"))

        let resolved = try EspeakData.resolve(bundled: try deepData(), shortRoots: [root])
        XCTAssertTrue(EspeakData.isComplete(resolved))
        XCTAssertTrue(fm.fileExists(atPath: resolved.appendingPathComponent("sk_dict").path))
    }

    func testAMirrorOfOlderDataIsReplaced() throws {
        let root = shortRoot()
        let old = try EspeakData.resolve(bundled: try deepData(), shortRoots: [root])
        let newer = try deepData()
        try Data("a newer phondata".utf8).write(to: newer.appendingPathComponent("phondata"))

        let resolved = try EspeakData.resolve(bundled: newer, shortRoots: [root])
        XCTAssertEqual(resolved.path, old.path)
        XCTAssertEqual(try Data(contentsOf: resolved.appendingPathComponent("phondata")),
                       Data("a newer phondata".utf8))
    }

    func testIncompleteVoiceDataIsAPlainErrorBeforeEspeakSeesIt() throws {
        let broken = try deepData()
        try fm.removeItem(at: broken.appendingPathComponent("phondata"))
        XCTAssertThrowsError(try EspeakData.resolve(bundled: broken, shortRoots: [shortRoot()])) {
            XCTAssertEqual($0 as? EspeakDataError, .incomplete)
        }
    }

    func testTheBundledDataIsComplete() {
        XCTAssertTrue(EspeakData.isComplete(Phonemizer.bundledData))
    }

    func testNoShortEnoughPlaceIsAnErrorNotSilence() throws {
        let tooLong = fm.temporaryDirectory.appendingPathComponent(String(repeating: "x", count: 160))
        XCTAssertThrowsError(try EspeakData.resolve(bundled: try deepData(), shortRoots: [tooLong]))
    }
}
