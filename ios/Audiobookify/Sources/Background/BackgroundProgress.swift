import AudiobookifyKit

/// What iOS's own progress for the batch says.
struct BackgroundStatus: Equatable {
    static let total: Int64 = 1000
    let title: String
    let subtitle: String
    let completed: Int64
}

enum BackgroundProgress {
    /// Nothing making and nothing waiting: the task is over.
    static func status(making title: String?, fraction: Double?, nextTitle: String?, waitingAfter: Int) -> BackgroundStatus? {
        guard let name = title ?? nextTitle else { return nil }
        let share = min(max(title == nil ? 0 : fraction ?? 0, 0), 1)
        return BackgroundStatus(title: Wording.makingBook(name), subtitle: Wording.moreWaiting(waitingAfter),
                                completed: Int64((share * Double(BackgroundStatus.total)).rounded()))
    }
}
