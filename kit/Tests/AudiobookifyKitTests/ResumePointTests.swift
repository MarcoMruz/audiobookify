import XCTest
@testable import AudiobookifyKit

final class ResumePointTests: XCTestCase {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let point = ResumePoint(finished: [12.5], chapter: 1, position: 3, samples: 4_410, characters: 220, shape: [4, 6])

    override func setUp() { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }

    func testACheckpointComesBackAsWritten() throws {
        try ResumeFile.write(point, to: folder)
        XCTAssertEqual(ResumeFile.read(folder, fitting: [4, 6]), point)
    }

    func testACheckpointFromAnotherPlanDoesNotFit() throws {
        try ResumeFile.write(point, to: folder)
        XCTAssertNil(ResumeFile.read(folder, fitting: [4, 7]))
        XCTAssertNil(ResumeFile.read(folder, fitting: [4]))
    }

    func testAFullySpokenChapterStillFits() throws {
        var done = point
        done.position = 6
        try ResumeFile.write(done, to: folder)
        XCTAssertEqual(ResumeFile.read(folder, fitting: [4, 6]), done)
    }

    func testACheckpointPointingPastTheBookDoesNotFit() throws {
        var wrong = point
        wrong.position = 7
        try ResumeFile.write(wrong, to: folder)
        XCTAssertNil(ResumeFile.read(folder, fitting: [4, 6]))
        wrong = point
        wrong.chapter = 2
        try ResumeFile.write(wrong, to: folder)
        XCTAssertNil(ResumeFile.read(folder, fitting: [4, 6]))
    }

    func testAnUnreadableCheckpointIsNoCheckpoint() throws {
        try Data("{".utf8).write(to: folder.appendingPathComponent("resume.json"))
        XCTAssertNil(ResumeFile.read(folder, fitting: [4, 6]))
        XCTAssertNil(ResumeFile.read(folder.appendingPathComponent("missing"), fitting: [4, 6]))
    }
}
