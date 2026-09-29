import AudiobookifyKit
import MediaPlayer

/// What the Lock Screen, Control Center and the car show.
enum NowPlaying {
    static func info(book: LibraryBook, chapterTitle: String, elapsed: Double, length: Double,
                     isPlaying: Bool, rate: Float = 1) -> [String: Any] {
        [MPMediaItemPropertyTitle: chapterTitle,
         MPMediaItemPropertyAlbumTitle: book.title,
         MPMediaItemPropertyArtist: book.author,
         MPMediaItemPropertyPlaybackDuration: length,
         MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
         MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(rate) : 0.0,
         MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue]
    }
}
