import AudiobookifyKit
import Foundation

enum Notice: Equatable {
    case ready(title: String, folder: String), failed(title: String, message: String), paused(title: String)

    var heading: String {
        switch self {
        case .ready(let title, _): return Wording.bookReady(title)
        case .failed(let title, _): return Wording.couldNotMake(title)
        case .paused(let title): return Wording.pausedMaking(title)
        }
    }

    var body: String {
        switch self {
        case .ready: return Wording.tapToListen
        case .failed(_, let message): return message
        case .paused: return Wording.openToCarryOn
        }
    }

    /// The finished book's folder, so a tap can play it.
    var folder: String? {
        if case .ready(_, let folder) = self { return folder }
        return nil
    }
}

/// In the app the rows already say it; away from it, a notice does.
enum NoticePlan {
    static func notice(after state: ConversionQueue.State, title: String, appActive: Bool) -> Notice? {
        guard !appActive else { return nil }
        switch state {
        case .done(let folder): return .ready(title: title, folder: folder.lastPathComponent)
        case .failed(let message, _): return .failed(title: title, message: message)
        case .waiting, .converting, .stopped: return nil
        }
    }
}
