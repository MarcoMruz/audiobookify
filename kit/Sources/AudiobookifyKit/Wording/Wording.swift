import Foundation

/// Everything the reader is told, in one place, in the Mac's words
/// (app/Audiobookify: ConversionModel, ConversionJob, ChapterActions, BookReadyView).
public enum OutputChoice: String, CaseIterable, Sendable {
    case separateChapters, singleFile

    public var label: String {
        switch self {
        case .separateChapters: return "One file per chapter"
        case .singleFile: return "Join into one file"
        }
    }

    public var explanation: String {
        switch self {
        case .separateChapters: return "One audio file for each chapter you chose. Works on any phone or music player."
        case .singleFile: return "Everything you chose in one file that remembers your place."
        }
    }

    public var isSingleFile: Bool { self == .singleFile }
}

public enum Wording {
    // Library
    public static let libraryTitle = "Audiobooks"
    public static let makeAnAudiobook = "Make an audiobook"
    public static let makingNow = "Making now"
    public static let waitingSection = "Waiting"
    public static let myAudiobooks = "My audiobooks"
    public static let nothingYet = "Nothing here yet."
    public static let nothingYetHint = "Tap Make an audiobook and choose a book from Files."
    public static let stop = "Stop"
    public static let clear = "Clear"
    public static let justFinished = "Just finished"

    // First run
    public static let gettingSlovakVoice = "Getting the Slovak voice ready"
    public static let gettingVoice = "Getting the voice ready"
    public static let tryAgain = "Try again"
    public static let allRight = "All right"

    // Confirm
    public static let whatToRead = "What to read"
    public static let allChapters = "All"
    public static let none = "None"
    public static let bookIsIn = "This book is in"
    public static let changeIfWrong = "Change this if it doesn't sound right."
    public static let readingSpeed = "Reading speed"
    public static let saveAs = "Save as"
    public static let makeTheAudiobook = "Make the audiobook"
    public static let chooseDifferentBook = "Choose a different book"
    public static let openingTheBook = "Opening the book"

    // Jobs
    public static let starting = "Starting"
    public static let readyToListen = "Ready to listen to"
    public static let stopped = "Stopped"

    // Player
    public static let play = "Play"
    public static let playFromStart = "Play from the start"
    public static let pause = "Pause"
    public static let resume = "Continue"
    public static let previous = "Previous chapter"
    public static let next = "Next chapter"
    public static let nowPlaying = "Now playing"
    public static let whereYouAre = "Where you are in this chapter"

    // Marks (the Mac's ChapterActions)
    public static let favourites = "Favourites"
    public static let addFavourite = "Add to favourites"
    public static let removeFavourite = "Remove from favourites"
    /// Not "Finished": "Just finished" already means an audiobook that has just been made.
    public static let listenedTo = "Listened to"
    public static let markListened = "Mark as listened to"
    public static let markNotListened = "Mark as not listened to"
    public static let markChapterListened = "Mark this chapter as listened to"
    public static let markChapterNotListened = "Mark this chapter as not listened to"
    public static let send = "Send"

    // Book page and player
    public static let chapters = "Chapters"
    public static let more = "More"
    public static let close = "Close"
    public static let back15 = "Back 15 seconds"
    public static let forward15 = "Forward 15 seconds"
    public static let speedChip = "Listening speed"

    // Tabs
    /// The first tab's label: short, so the four labels do not crowd each other.
    public static let allTab = "All"
    public static let notFinished = "Not finished"
    public static let nothingNotFinished = "Nothing left to listen to."
    public static let nothingNotFinishedHint = "Audiobooks you start or make show up here until you finish them."
    public static let nothingListened = "Nothing listened to yet."
    public static let nothingListenedHint = "Audiobooks you listen to the end show up here."
    public static let noFavourites = "No favourites yet."
    public static let noFavouritesHint = "Tap Add to favourites on an audiobook to keep it here."
    public static let searchPrompt = "Title or author"

    // Shelves
    /// The shelf for books whose genre is not known.
    public static let otherGenre = "Other"
    public static let genre = "Genre"
    public static let newGenre = "New genre…"
    public static let nameTheGenre = "Name the genre"
    public static let genreName = "Genre name"
    public static let booksOwnGenre = "The book's own genre"
    public static let save = "Save"
    public static let cancel = "Cancel"

    // Search
    public static let authors = "Authors"
    public static let seeAllAuthors = "See all authors"

    // iCloud
    public static let inICloud = "In iCloud"
    public static let downloading = "Downloading"
    public static let keepOnPhone = "Keep on this iPhone"
    public static let removeDownload = "Remove download"
    public static let iCloudOffPhone = "iCloud Drive is off, so your audiobooks are kept on this iPhone only."
    public static let iCloudOffMac = "iCloud Drive is off, so your audiobooks are kept on this Mac only."
    public static let movedToICloud = "Your audiobooks are now in iCloud Drive, in the Audiobookify folder."
    public static let someStayedBehind = "Some audiobooks couldn't be moved into iCloud Drive yet, so they are not shown. The app will try again the next time it opens."

    public static func speed(_ preset: SpeedPreset) -> String {
        switch preset {
        case .slower: return "Slower"
        case .normal: return "Normal"
        case .faster: return "Faster"
        }
    }

    public static func language(_ code: String) -> String { code == Language.slovak ? "Slovak" : "English" }

    /// The point is that it has not started; a position tells her how long.
    public static func waiting(position: Int) -> String {
        switch position {
        case ..<1: return "Waiting"
        case 1: return "Next to be made"
        case 2: return "Waiting — 2nd in line"
        case 3: return "Waiting — 3rd in line"
        default: return "Waiting — \(position)th in line"
        }
    }

    /// "18 MB of 63 MB": how big the job is, not just how far along.
    public static func downloadDetail(done: Int64, total: Int64?) -> String {
        guard let total, total > 0 else { return "This happens once. It can be used offline afterwards." }
        return "\(megabytes(done)) of \(megabytes(total))"
    }

    public static func chaptersChosen(_ chosen: Int, of total: Int) -> String {
        guard chosen == total else { return "\(chosen) of \(total)" }
        return total == 1 ? "All" : "All \(total)"
    }

    public static func progress(message: String, secondsRemaining: Double?) -> String {
        guard let secondsRemaining else { return message }
        return "\(message) · \(Estimate.humanise(secondsRemaining))"
    }

    public static let loadingLibrary = "Loading your audiobooks…"

    // Voices
    public static let voice = "Voice"
    public static let chooseVoice = "Choose a voice"
    public static let listen = "Listen"
    public static let madeOnMac = "Made on your Mac"
    public static let waitingForMac = "Waiting for your Mac"
    public static let macCouldNotMake = "Your Mac couldn't make it."
    public static let macCouldNotMakeSuggestion = "Open the book again to try once more."
    public static func thisBook(seconds: Double, now: Date, calendar: Calendar) -> String {
        "This book: \(Phrasing.workTime(seconds)) · \(Phrasing.readyAround(seconds: seconds, now: now, calendar: calendar))"
    }

    // Made on the Mac
    public static let beingMadeOnMac = "Being made on your Mac"
    public static func onMac(fraction: Double?) -> String {
        fraction.map { "\(beingMadeOnMac) · \(Int((min(max($0, 0), 1) * 100).rounded(.down))) %" } ?? beingMadeOnMac
    }
    public static let fromIPhone = "From iPhone"
    public static let stoppedOnMac = "Stopped on your Mac."
    public static let stoppedOnMacSuggestion = "To make it, open the book again."

    // The background work, as iOS shows it, and the notices away from the app.
    public static let tapToListen = "Tap to listen."
    public static let openToCarryOn = "Open Audiobookify to carry on."
    public static func makingBook(_ title: String) -> String { "Making “\(title)”" }
    public static func moreWaiting(_ count: Int) -> String { count == 0 ? "" : "\(count) more waiting" }
    public static func bookReady(_ title: String) -> String { "“\(title)” is ready." }
    public static func couldNotMake(_ title: String) -> String { "Couldn't make “\(title)”." }
    public static func pausedMaking(_ title: String) -> String { "Paused making “\(title)”." }
    // What a tapped notice explains: what happened, where it stands, what comes next.
    public static let nothingAdded = "Nothing was added to your library. To try again, open the book once more."
    public static let pausedExplained = "Your iPhone paused it while you were away. It carries on from where it stopped "
        + "and will be in your library when it's done. Stay in the app or leave it; it carries on."
    public static func couldNotBeMade(_ title: String) -> String { "“\(title)” couldn't be made" }
    public static func makingAgain(_ title: String) -> String { "Making “\(title)” again" }
    public static func othersStillMaking(_ count: Int) -> String {
        switch count {
        case 0: return ""
        case 1: return "The other book is still being made."
        default: return "The other \(count) books are still being made."
        }
    }

    private static func megabytes(_ bytes: Int64) -> String { String(format: "%.0f MB", Double(bytes) / 1_000_000) }

    /// Every fixed string, for the no-jargon test.
    public static let all = [tapToListen, openToCarryOn, nothingAdded, pausedExplained, libraryTitle, makeAnAudiobook, makingNow, waitingSection, myAudiobooks, nothingYet,
                             nothingYetHint, stop, clear, justFinished, gettingSlovakVoice, gettingVoice, tryAgain,
                             allRight, whatToRead, allChapters, none, bookIsIn, changeIfWrong, readingSpeed, saveAs,
                             makeTheAudiobook, chooseDifferentBook, openingTheBook, starting, readyToListen, stopped,
                             play, playFromStart, pause, resume, previous, next, nowPlaying, whereYouAre,
                             inICloud, downloading, keepOnPhone, removeDownload, iCloudOffPhone, iCloudOffMac, movedToICloud, someStayedBehind,
                             favourites, addFavourite, removeFavourite, listenedTo, allTab, chapters, more, close, back15, forward15, speedChip, notFinished, nothingNotFinished,
                             nothingNotFinishedHint, nothingListened, nothingListenedHint, noFavourites, noFavouritesHint, searchPrompt, markListened, markNotListened,
                             markChapterListened, markChapterNotListened, send, otherGenre, genre, newGenre, nameTheGenre,
                             genreName, booksOwnGenre, save, cancel, authors, seeAllAuthors, beingMadeOnMac, fromIPhone,
                             stoppedOnMac, loadingLibrary, stoppedOnMacSuggestion, voice, chooseVoice, listen, madeOnMac,
                             waitingForMac, macCouldNotMake, macCouldNotMakeSuggestion]
}

/// What can go wrong with iCloud, in plain words.
public enum CloudProblem: PlainError, Equatable {
    case downloadFailed

    public var message: String { "This audiobook couldn't be downloaded from iCloud." }
    public var suggestion: String { "Check the internet connection, then try again." }
}
