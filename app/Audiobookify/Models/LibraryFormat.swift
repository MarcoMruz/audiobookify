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
