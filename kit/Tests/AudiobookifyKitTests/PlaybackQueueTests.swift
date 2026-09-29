import XCTest
@testable import AudiobookifyKit

final class PlaybackQueueTests: XCTestCase {
    let folder = URL(fileURLWithPath: "/tmp/Audiobookify/Kniha")
    var files: [URL] { (1...3).map { folder.appendingPathComponent("0\($0).m4a") } }
    var chapters: PlaybackQueue {
        PlaybackQueue(marks: files.enumerated().map { .init(file: $0.element, start: 0, title: "Kapitola \($0.offset + 1)") },
                      current: 1)
    }
    var joined: URL { folder.appendingPathComponent("Kniha.m4b") }
    var markers: PlaybackQueue {
        PlaybackQueue(marks: [0.0, 300, 900].enumerated().map { .init(file: joined, start: $0.element, title: "Kapitola \($0.offset + 1)") },
                      current: 0)
    }

    func testNextAndPrevious() {
        XCTAssertEqual(chapters.next(), 2)
        XCTAssertNil(PlaybackQueue(marks: chapters.marks, current: 2).next())
        XCTAssertEqual(chapters.previous(elapsedInMark: PlaybackQueue.restartThreshold), 0)
        XCTAssertEqual(chapters.previous(elapsedInMark: PlaybackQueue.restartThreshold + 0.1), 1)
        XCTAssertEqual(chapters.previous(elapsedInMark: 1), 0)
        XCTAssertEqual(chapters.previous(elapsedInMark: 40), 1)
        XCTAssertEqual(PlaybackQueue(marks: chapters.marks, current: 0).previous(elapsedInMark: 1), 0)
    }

    func testChaptersAreFoundByFileAndTime() {
        XCTAssertNil(chapters.mark(in: folder.appendingPathComponent("elsewhere.m4a"), at: 5))
        XCTAssertEqual(chapters.mark(in: files[2], at: 12), 2)
        XCTAssertEqual(markers.mark(in: joined, at: 450), 1)
        XCTAssertEqual(markers.mark(in: joined, at: 299.9), 1)
        XCTAssertEqual(markers.mark(in: joined, at: 299), 0)
        XCTAssertEqual(markers.mark(in: joined, at: 5000), 2)
    }

    func testTimesInsideChapters() {
        XCTAssertEqual(markers.elapsed(inMark: 1, at: 450), 150)
        XCTAssertEqual(markers.duration(ofMark: 1, fileDuration: 1200), 600)
        XCTAssertEqual(markers.duration(ofMark: 2, fileDuration: 1200), 300)
        XCTAssertEqual(PlaybackQueue(marks: markers.marks, current: 9).current, 2)
        XCTAssertEqual(markers.time(inMark: 1, elapsed: 100, fileDuration: 1200), 400)
        XCTAssertLessThan(markers.time(inMark: 1, elapsed: 9999, fileDuration: 1200), 900)
        XCTAssertEqual(markers.mark(in: joined, at: markers.time(inMark: 1, elapsed: 600, fileDuration: 1200)), 1)
        XCTAssertEqual(markers.time(inMark: 1, elapsed: -5, fileDuration: 1200), 300)
        XCTAssertEqual(markers.time(inMark: 2, elapsed: 50, fileDuration: 0), 950)
    }

    func testTheEndOfAJoinedFileIsTheEndOfTheBook() {
        XCTAssertFalse(markers.nextStartsNewFile)
        XCTAssertTrue(chapters.nextStartsNewFile)
        XCTAssertNil(PlaybackQueue(marks: [], current: 0).next())
    }

    func testPlaybackProblemsArePlain() {
        XCTAssertEqual(PlaybackError.audioFileMissing.message, "This chapter's file is no longer there.")
        XCTAssertEqual(PlaybackError.nothingToPlay.suggestion, "Try making it again from the book.")
    }
}
