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
}
