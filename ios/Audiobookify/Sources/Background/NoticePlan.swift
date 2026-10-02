import AudiobookifyKit
import Foundation

enum Notice: Equatable {
    case ready(title: String, folder: String), failed(title: String, message: String, suggestion: String), paused(title: String)

    var heading: String {
        switch self {
        case .ready(let title, _): return Wording.bookReady(title)
        case .failed(let title, _, _): return Wording.couldNotMake(title)
        case .paused(let title): return Wording.pausedMaking(title)
        }
    }

    var body: String {
        switch self {
        case .ready: return Wording.tapToListen
        case .failed(_, let message, _): return message
        case .paused: return Wording.openToCarryOn
        }
    }

    /// One per book and kind: a book paused again replaces its notice rather than adding one.
    var id: String {
        switch self {
        case .ready(_, let folder): return "ready-\(folder)"
        case .failed(let title, _, _): return "failed-\(title)"
        case .paused(let title): return "paused-\(title)"
        }
    }

    /// What a tap needs: the book to play, or the words to explain it with.
    var userInfo: [String: String] {
        switch self {
        case .ready(_, let folder): return ["kind": "ready", "folder": folder]
        case .failed(let title, let message, let suggestion):
            return ["kind": "failed", "title": title, "message": message, "suggestion": suggestion]
        case .paused(let title): return ["kind": "paused", "title": title]
        }
    }
}

/// Where a tapped notice takes her.
enum NoticeTarget: Equatable {
    case play(folder: String), failed(title: String, message: String, suggestion: String), paused(title: String)

    init?(userInfo: [AnyHashable: Any]) {
        let value = { (key: String) in userInfo[key] as? String }
        switch value("kind") {
        case "ready":
            guard let folder = value("folder") else { return nil }
            self = .play(folder: folder)
        case "failed":
            guard let title = value("title"), let message = value("message"), let suggestion = value("suggestion") else { return nil }
            self = .failed(title: title, message: message, suggestion: suggestion)
        case "paused":
            guard let title = value("title") else { return nil }
            self = .paused(title: title)
        default: return nil
        }
    }
}

/// An alert after a tapped notice: what happened, where it stands, what comes next.
struct Explanation: PlainError, Identifiable, Equatable {
    let id = UUID()
    let message: String
    let suggestion: String

    static func == (a: Explanation, b: Explanation) -> Bool { a.message == b.message && a.suggestion == b.suggestion }
}

enum NoticeExplanation {
    /// A pause that has since finished needs no words: the book is in the library.
    static func explain(_ target: NoticeTarget, othersMaking: Int, stillMaking: Bool) -> Explanation? {
        let others = Wording.othersStillMaking(othersMaking)
        let joined = { (parts: [String]) in parts.filter { !$0.isEmpty }.joined(separator: "\n\n") }
        switch target {
        case .play: return nil
        case .failed(let title, let message, let suggestion):
            return Explanation(message: Wording.couldNotBeMade(title),
                               suggestion: joined(["\(message) \(suggestion)", Wording.nothingAdded, others]))
        case .paused(let title):
            guard stillMaking else { return nil }
            return Explanation(message: Wording.makingAgain(title), suggestion: joined([Wording.pausedExplained, others]))
        }
    }
}

/// In the app the rows already say it; away from it, a notice does.
enum NoticePlan {
    static func notice(after state: ConversionQueue.State, title: String, appActive: Bool) -> Notice? {
        guard !appActive else { return nil }
        switch state {
        case .done(let folder): return .ready(title: title, folder: folder.lastPathComponent)
        case .failed(let message, let suggestion): return .failed(title: title, message: message, suggestion: suggestion)
        case .waiting, .converting, .onMac, .stopped: return nil
        }
    }
}
