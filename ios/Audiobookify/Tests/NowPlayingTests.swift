import AudiobookifyKit
import MediaPlayer
import XCTest
@testable import Audiobookify

final class NowPlayingTests: XCTestCase {
    let book = LibraryBook.sample()

    func testTheLockScreenShowsTheChapterAndTheBook() {
        let info = NowPlaying.info(book: book, chapterTitle: "Úvod", elapsed: 12, length: 600, isPlaying: true)
        XCTAssertEqual(info[MPMediaItemPropertyTitle] as? String, "Úvod")
        XCTAssertEqual(info[MPMediaItemPropertyAlbumTitle] as? String, "Povesti")
        XCTAssertEqual(info[MPMediaItemPropertyArtist] as? String, "Pavol Dobšinský")
        XCTAssertEqual(info[MPMediaItemPropertyPlaybackDuration] as? Double, 600)
        XCTAssertEqual(info[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? Double, 12)
        XCTAssertEqual(info[MPNowPlayingInfoPropertyPlaybackRate] as? Double, 1)
        XCTAssertEqual(info[MPNowPlayingInfoPropertyMediaType] as? UInt, MPNowPlayingInfoMediaType.audio.rawValue)
    }

    func testPausedShowsAStoppedClock() {
        let info = NowPlaying.info(book: book, chapterTitle: "Úvod", elapsed: 12, length: 600, isPlaying: false)
        XCTAssertEqual(info[MPNowPlayingInfoPropertyPlaybackRate] as? Double, 0)
    }
}

extension LibraryBook {
    static func sample(folder: URL = URL(fileURLWithPath: "/tmp/Povesti"), files: [String] = ["01 Úvod.m4a"]) -> LibraryBook {
        LibraryBook(stableID: "66bd1f71168c42228e69bcd83c259edc", title: "Povesti", author: "Pavol Dobšinský", folder: folder,
                    kind: "chapters", chapterCount: files.count, totalSeconds: 600, created: "2026-09-29T07:00:00+00:00",
                    chapters: files.map { LibraryChapter(title: String($0.dropFirst(3).dropLast(4)), seconds: 10, file: $0) })
    }
}
