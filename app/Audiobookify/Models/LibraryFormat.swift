import Foundation

/// How an audiobook is described in words.
///
/// Its own file rather than living beside the sidebar: it is pure formatting
/// with no view attached, which means it can be compiled into the test binary
/// without dragging SwiftUI along, and the sidebar and the detail pane cannot
/// drift apart in how they phrase the same book.
enum LibraryFormat {
    static func summary(_ book: SidecarEvent.Library.Book) -> String {
        let length = duration(book.totalSeconds)
        guard !book.isSingleFile else { return length }
        let chapters = book.chapterCount == 1 ? "1 chapter" : "\(book.chapterCount) chapters"
        return "\(chapters) · \(length)"
    }

    /// Where a chapter sits in its audiobook, counted from one the way a
    /// person counts. A book of one is not "Chapter 1 of 1" — that invites the
    /// question "where are the others?".
    static func chapterPlace(number: Int, of total: Int) -> String {
        total <= 1 ? "The whole audiobook" : "Chapter \(number) of \(total)"
    }

    /// A book or chapter row, saying first whether it has been listened to.
    static func withFinished(_ description: String, isFinished: Bool) -> String {
        isFinished ? "\(ChapterActions.listenedTo) · \(description)" : description
    }

    /// Where the listener is in the chapter playing. A clock rather than the
    /// rounded "12 minutes" above: the reader is watching it move.
    static func position(elapsed: Double, length: Double) -> String {
        let here = clock(elapsed)
        return length.isFinite && length > 0 ? "\(here) of \(clock(length))" : here
    }

    private static func clock(_ seconds: Double) -> String {
        let total = seconds.isFinite ? max(Int(seconds), 0) : 0
        let (hours, minutes, rest) = (total / 3600, total / 60 % 60, total % 60)
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest)
                         : String(format: "%d:%02d", minutes, rest)
    }

    static func duration(_ seconds: Double) -> String {
        let minutes = Int(seconds / 60 + 0.5)
        if minutes < 1 { return "under a minute" }
        if minutes == 1 { return "1 minute" }
        if minutes < 60 { return "\(minutes) minutes" }

        let hours = minutes / 60
        let rest = minutes % 60
        let hourWord = hours == 1 ? "hour" : "hours"
        return rest < 5 ? "\(hours) \(hourWord)" : "\(hours) \(hourWord) \(rest) min"
    }
}
