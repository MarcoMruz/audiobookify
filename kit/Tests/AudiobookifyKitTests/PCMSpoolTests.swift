import XCTest
@testable import AudiobookifyKit

final class PCMSpoolTests: XCTestCase {
    private func spool() throws -> PCMSpool {
        try PCMSpool(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm"),
                     sampleRate: 22050)
    }

    func testSamplesComeBackInOrderAndInBlocks() throws {
        let s = try spool()
        try s.append([0.25, 0.5, -0.75]); try s.appendSilence(2); try s.append([1])
        try s.finish()
        XCTAssertEqual(s.sampleCount, 6)
        let blocks = Array(s.blocks(of: 4))
        XCTAssertEqual(blocks.map(\.count), [4, 2])
        zip(blocks.flatMap { $0 }, [0.25, 0.5, -0.75, 0, 0, 1] as [Float])
            .forEach { XCTAssertEqual($0, $1, accuracy: 1.0 / 32767) }
        s.remove()
    }

    func testDurationIsSamplesOverRate() throws {
        let s = try spool()
        try s.appendSilence(22050 + 11025)
        XCTAssertEqual(s.seconds, 1.5)
        s.remove()
    }

    func testLoudnessIsMeasuredOnTheWayIn() throws {
        let s = try spool()
        let tone = (0..<(22050 * 3)).map { Float(0.1 * sin(2 * Double.pi * 1000 * Double($0) / 22050)) }
        try s.append(tone)
        var meter = LoudnessMeter(sampleRate: 22050); meter.add(tone)
        XCTAssertEqual(s.loudness, meter.measurement)
        s.remove()
    }

    func testRemoveDeletesTheFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm")
        let s = try PCMSpool(url: url, sampleRate: 22050)
        try s.append([1]); try s.finish(); s.remove()
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    private func tone(_ count: Int) -> [Float] { (0..<count).map { Float(0.6 * sin(Double($0) * 0.11)) } }
    private func url() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm") }

    func testReopeningKeepsTheSamplesAndTheLoudness() throws {
        let file = url()
        let whole = try PCMSpool(url: file, sampleRate: 22050)
        try whole.append(tone(44_100))
        try whole.finish()
        let expected = whole.loudness.integrated
        let reopened = try PCMSpool.reopen(url: file, sampleRate: 22050, keeping: 44_100)
        XCTAssertEqual(reopened.sampleCount, 44_100)
        XCTAssertEqual(reopened.loudness.integrated, expected, accuracy: 0.1)
        try reopened.append(tone(100))
        try reopened.finish()
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int, (44_100 + 100) * 2)
    }

    func testReopeningCutsBackToTheCheckpoint() throws {
        let file = url()
        let spool = try PCMSpool(url: file, sampleRate: 22050)
        try spool.append(tone(1_000))
        try spool.finish()
        let reopened = try PCMSpool.reopen(url: file, sampleRate: 22050, keeping: 600)
        try reopened.finish()
        XCTAssertEqual(reopened.sampleCount, 600)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int, 1_200)
    }

    func testReopeningPastTheEndIsRefused() throws {
        let file = url()
        let spool = try PCMSpool(url: file, sampleRate: 22050)
        try spool.append(tone(10))
        try spool.finish()
        XCTAssertThrowsError(try PCMSpool.reopen(url: file, sampleRate: 22050, keeping: 11))
    }
}
