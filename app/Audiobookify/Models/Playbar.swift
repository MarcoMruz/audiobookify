import Foundation
import AudiobookifyKit

/// What the player bar shows and offers, worked out apart from drawing it.
enum Playbar {
    static func volumeSymbol(_ volume: Float) -> String {
        switch volume {
        case ..<0.01: "speaker.slash.fill"
        case ..<0.34: "speaker.wave.1.fill"
        case ..<0.67: "speaker.wave.2.fill"
        default: "speaker.wave.3.fill"
        }
    }

    /// Under the book's title: who wrote it and the chapter playing, whichever
    /// are worth saying. A joined file with no chapters inside is headed by its
    /// own title, so that is not said twice.
    static func subtitle(author: String, chapter: String?, book: String) -> String? {
        let parts = [author.isEmpty || author == "Unknown" ? nil : author,
                     chapter == book ? nil : chapter].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Where on the chapter a click or drag along the line lands.
    static func seconds(atX x: Double, width: Double, length: Double) -> Double {
        guard width > 0 else { return 0 }
        return min(max(x / width, 0), 1) * length
    }

    static func fraction(elapsed: Double, length: Double) -> Double {
        guard length > 0, elapsed.isFinite else { return 0 }
        return min(max(elapsed / length, 0), 1)
    }

    static func showsChapters(_ queue: PlaybackQueue) -> Bool { queue.marks.count > 1 }

    static func canGoNext(_ queue: PlaybackQueue) -> Bool { queue.next() != nil }

    static func favouriteAction(isFavourite: Bool) -> String {
        isFavourite ? ChapterActions.removeFavourite : ChapterActions.addFavourite
    }
}
