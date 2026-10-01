import MediaPlayer
import XCTest
@testable import AudiobookifyKit

final class NowPlayingTests: XCTestCase {
    func testTheLockScreenShowsTheChapterAndTheBook() {
        let info = NowPlaying.info(chapterTitle: "Úvod", bookTitle: "Povesti", author: "Pavol Dobšinský",
                                   elapsed: 12, length: 600, isPlaying: true)
        XCTAssertEqual(info[MPMediaItemPropertyTitle] as? String, "Úvod")
        XCTAssertEqual(info[MPMediaItemPropertyAlbumTitle] as? String, "Povesti")
        XCTAssertEqual(info[MPMediaItemPropertyArtist] as? String, "Pavol Dobšinský")
        XCTAssertEqual(info[MPMediaItemPropertyPlaybackDuration] as? Double, 600)
        XCTAssertEqual(info[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? Double, 12)
        XCTAssertEqual(info[MPNowPlayingInfoPropertyPlaybackRate] as? Double, 1)
        XCTAssertEqual(info[MPNowPlayingInfoPropertyMediaType] as? UInt, MPNowPlayingInfoMediaType.audio.rawValue)
    }

    func testPausedShowsAStoppedClock() {
        let info = NowPlaying.info(chapterTitle: "Úvod", bookTitle: "Povesti", author: "A",
                                   elapsed: 12, length: 600, isPlaying: false)
        XCTAssertEqual(info[MPNowPlayingInfoPropertyPlaybackRate] as? Double, 0)
    }

    func testAFasterSpeedMovesTheClockFaster() {
        let info = NowPlaying.info(chapterTitle: "Úvod", bookTitle: "Povesti", author: "A",
                                   elapsed: 12, length: 600, isPlaying: true, rate: 1.5)
        XCTAssertEqual(info[MPNowPlayingInfoPropertyPlaybackRate] as? Double, 1.5)
    }
}
