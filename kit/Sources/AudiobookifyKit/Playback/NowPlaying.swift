import MediaPlayer

/// What the Lock Screen, Control Center, the Mac's menu bar and the car show.
public enum NowPlaying {
    public static func info(chapterTitle: String, bookTitle: String, author: String, elapsed: Double,
                            length: Double, isPlaying: Bool, rate: Float = 1) -> [String: Any] {
        [MPMediaItemPropertyTitle: chapterTitle,
         MPMediaItemPropertyAlbumTitle: bookTitle,
         MPMediaItemPropertyArtist: author,
         MPMediaItemPropertyPlaybackDuration: length,
         MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
         MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(rate) : 0.0,
         MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue]
    }
}
