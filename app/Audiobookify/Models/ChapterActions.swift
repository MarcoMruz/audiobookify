import Foundation
import AudiobookifyKit

/// The things the reader can do with an audiobook, or with one chapter of one.
/// Gathered here rather than typed into each view so the wording cannot drift
/// between the two panes, and so the no-jargon rule can be tested against them.
enum ChapterActions {
    static let sendToPhone = "Send to my phone"
    static let showInFinder = "Show me where it is"
    static let wholeAudiobook = "Whole audiobook"

    static let playChapter = "Play this chapter"
    static let playFromStart = "Play from the start"
    static let pause = "Pause"
    static let resume = "Continue"
    static let previous = "Previous chapter"
    static let next = "Next chapter"
    static let nowPlaying = "Now playing"
    static let whereYouAre = "Where you are in this chapter"
    static let chapters = "Chapters"
    static let volume = "Volume"
    static let back15 = "Back 15 seconds"
    static let forward15 = "Forward 15 seconds"
    static let speed = "Listening speed"
    static let more = "More"
    static let goToAudiobook = "Go to the audiobook"
    static let nothingPlaying = "Nothing is playing"

    static let favourites = "Favourites"
    static let addFavourite = "Add to favourites"
    static let removeFavourite = "Remove from favourites"
    /// Not "Finished": the sidebar already says "Just finished" of an
    /// audiobook that has just been made.
    static let listenedTo = "Listened to"
    static let markListened = "Mark as listened to"
    static let markNotListened = "Mark as not listened to"
    static let markChapterListened = "Mark this chapter as listened to"
    static let markChapterNotListened = "Mark this chapter as not listened to"
}
