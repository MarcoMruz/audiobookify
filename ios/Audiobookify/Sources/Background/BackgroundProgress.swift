import AudiobookifyKit

/// What iOS's own progress for the batch says.
struct BackgroundStatus: Equatable {
    /// Fine enough that every report moves it: iOS ends a task whose progress stands still,
    /// and in the background a long book moves about 0.07 % a report.
    static let total: Int64 = 1_000_000
    let title: String
    let subtitle: String
    let completed: Int64
    /// iOS's title once it has ended the task: a pause, not a failure.
    var paused = ""
}

enum BackgroundProgress {
    /// Nothing making and nothing waiting: the task is over.
    static func status(making title: String?, fraction: Double?, nextTitle: String?, waitingAfter: Int) -> BackgroundStatus? {
        guard let name = title ?? nextTitle else { return nil }
        let share = min(max(title == nil ? 0 : fraction ?? 0, 0), 1)
        return BackgroundStatus(title: Wording.makingBook(name), subtitle: Wording.moreWaiting(waitingAfter),
                                completed: Int64((share * Double(BackgroundStatus.total)).rounded()),
                                paused: Wording.pausedMaking(name))
    }
}
