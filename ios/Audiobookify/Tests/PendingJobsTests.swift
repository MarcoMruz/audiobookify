import XCTest
@testable import Audiobookify

final class PendingJobsTests: XCTestCase {
    let queue = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let job = PendingJob(file: "kniha.md", chapters: [0, 2], language: "sk", speed: "slower", singleFile: true)

    private func folder(_ name: String, job: PendingJob?, source: Bool) throws -> URL {
        let folder = queue.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let job { try JSONEncoder().encode(job).write(to: folder.appendingPathComponent("job.json")) }
        if source { try Data("# A".utf8).write(to: folder.appendingPathComponent(job?.file ?? "kniha.md")) }
        return folder
    }

    func testJobsComeBackOldestFirst() throws {
        _ = try folder("2000-b", job: job, source: true)
        _ = try folder("1000-a", job: job, source: true)
        let restored = PendingJobs.restore(from: queue)
        XCTAssertEqual(restored.map { $0.source.deletingLastPathComponent().lastPathComponent }, ["1000-a", "2000-b"])
        XCTAssertEqual(restored.first?.job, job)
    }

    func testAFolderWithoutItsJobIsRemoved() throws {
        let noJob = try folder("1000-a", job: nil, source: true)
        let noSource = try folder("2000-b", job: job, source: false)
        let broken = try folder("3000-c", job: nil, source: false)
        try Data("not json".utf8).write(to: broken.appendingPathComponent("job.json"))
        XCTAssertEqual(PendingJobs.restore(from: queue).count, 0)
        [noJob, noSource, broken].forEach { XCTAssertFalse(FileManager.default.fileExists(atPath: $0.path)) }
    }

    func testNoQueueFolderIsNoJobs() {
        XCTAssertEqual(PendingJobs.restore(from: queue).count, 0)
    }

    func testAnOldJobFileHasNoHandOff() throws {
        let folder = queue.appendingPathComponent("1-x")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("# K".utf8).write(to: folder.appendingPathComponent("k.md"))
        try Data(#"{"file":"k.md","chapters":[0],"language":"sk","speed":"normal","singleFile":false}"#.utf8)
            .write(to: folder.appendingPathComponent("job.json"))
        XCTAssertEqual(PendingJobs.restore(from: queue).first?.job.file, "k.md", "an old file still restores")
        XCTAssertNil(PendingJobs.restore(from: queue).first?.job.handOffID)
        XCTAssertNil(PendingJobs.restore(from: queue).first?.job.voice, "an old job is Quick")
    }
}
