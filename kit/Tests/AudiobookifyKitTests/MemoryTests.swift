import Darwin
import XCTest
@testable import AudiobookifyKit

/// The process's physical footprint, as the system counts it against an app.
func footprintMB() -> Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let result = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
}

/// The highest footprint this process has reached.
func peakFootprintMB() -> Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let result = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    return result == KERN_SUCCESS ? Double(info.ledger_phys_footprint_peak) / 1_048_576 : 0
}

final class MemoryTests: XCTestCase {
    /// Three minutes of audio: 16 MB of samples on disk, so keeping them would show.
    private func longSpool() throws -> PCMSpool {
        let spool = try PCMSpool(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm"),
                                 sampleRate: 22050)
        let second = (0..<22050).map { Float(0.3 * sin(Double($0) * 0.1)) }
        try (0..<180).forEach { _ in try spool.append(second) }
        try spool.finish()
        return spool
    }

    func testWritingALongChapterKeepsMemoryFlat() async throws {
        let spool = try longSpool()
        defer { spool.remove() }
        let before = footprintMB()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        try await AudioFileWriter.write([spool], gain: 0.5, to: url, fileType: .m4a,
                                        tags: AudioTags(title: "T", album: "A", artist: "B", track: nil,
                                                        cover: nil, coverMime: nil), chapters: [])
        try? FileManager.default.removeItem(at: url)
        XCTAssertLessThan(footprintMB() - before, 8, "grew by \(footprintMB() - before) MB")
    }

    func testSpoolingALongChapterKeepsMemoryFlat() throws {
        let before = footprintMB()
        let spool = try longSpool()
        defer { spool.remove() }
        XCTAssertLessThan(footprintMB() - before, 8, "grew by \(footprintMB() - before) MB")
    }
}
