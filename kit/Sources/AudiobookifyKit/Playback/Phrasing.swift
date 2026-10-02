import Foundation

/// How an audiobook is described in words.
///
/// The Mac's LibraryFormat, shared so both apps phrase a book the same way.
public enum Phrasing {
    public static func summary(chapterCount: Int, totalSeconds: Double, isSingleFile: Bool) -> String {
        let length = duration(totalSeconds)
        guard !isSingleFile else { return length }
        let chapters = chapterCount == 1 ? "1 chapter" : "\(chapterCount) chapters"
        return "\(chapters) · \(length)"
    }

    /// A shelf's audiobooks and their length together.
    public static func shelf(bookCount: Int, totalSeconds: Double) -> String {
        let books = bookCount == 1 ? "1 audiobook" : "\(bookCount) audiobooks"
        return totalSeconds > 0 ? "\(books) · \(duration(totalSeconds))" : books
    }

    /// How far she has listened. Rounded down, so only the end says 100%.
    public static func listened(_ fraction: Double) -> String {
        "\(Int((min(max(fraction, 0), 1) * 100).rounded(.down)))%"
    }

    /// Where a chapter sits in its audiobook, counted from one the way a
    /// person counts. A book of one is not "Chapter 1 of 1" — that invites the
    /// question "where are the others?".
    public static func chapterPlace(number: Int, of total: Int) -> String {
        total <= 1 ? "The whole audiobook" : "Chapter \(number) of \(total)"
    }

    /// A book or chapter row, saying first whether it has been listened to.
    public static func withFinished(_ description: String, isFinished: Bool) -> String {
        isFinished ? "\(Wording.listenedTo) · \(description)" : description
    }

    /// Where the listener is in the chapter playing. A clock rather than the
    /// rounded "12 minutes" above: the reader is watching it move.
    public static func position(elapsed: Double, length: Double) -> String {
        let here = clock(elapsed)
        return length.isFinite && length > 0 ? "\(here) of \(clock(length))" : here
    }

    /// What is left of the chapter, counting down: "-4:05". Nothing while the length is unknown.
    public static func remaining(elapsed: Double, length: Double) -> String {
        guard length.isFinite, elapsed.isFinite else { return "" }
        return "-" + clock(max(length - elapsed, 0))
    }

    /// A time on the clock: "4:05", or "1:02:05" past an hour.
    public static func clock(_ seconds: Double) -> String {
        let total = seconds.isFinite ? max(Int(seconds), 0) : 0
        let (hours, minutes, rest) = (total / 3600, total / 60 % 60, total % 60)
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest)
                         : String(format: "%d:%02d", minutes, rest)
    }

    public static func duration(_ seconds: Double) -> String {
        let minutes = Int(seconds / 60 + 0.5)
        if minutes < 1 { return "under a minute" }
        if minutes == 1 { return "1 minute" }
        if minutes < 60 { return "\(minutes) minutes" }

        let hours = minutes / 60
        let rest = minutes % 60
        let hourWord = hours == 1 ? "hour" : "hours"
        return rest < 5 ? "\(hours) \(hourWord)" : "\(hours) \(hourWord) \(rest) min"
    }

    /// The kit's estimate wording, without "left": it is a total, not a countdown.
    public static func workTime(_ seconds: Double) -> String {
        let text = Estimate.humanise(seconds)
        let total = text.hasSuffix(" left") ? String(text.dropLast(" left".count)) : text
        return total.prefix(1).lowercased() + total.dropFirst()
    }

    public static func readyAround(seconds: Double, now: Date, calendar: Calendar) -> String {
        let done = now.addingTimeInterval(seconds)
        let parts = calendar.dateComponents([.hour, .minute, .weekday], from: done)
        let clock = String(format: "%d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: done)).day ?? 0
        switch days {
        case ..<1: return "ready around \(clock)"
        case 1: return "ready tomorrow around \(clock)"
        default: return "ready on \(calendar.weekdaySymbols[(parts.weekday ?? 1) - 1])"
        }
    }
}
