import Foundation
import AudiobookifyKit

/// Which voice reads the book, as she sees it. The engines' names never appear.
enum VoiceChoice: String, CaseIterable, Identifiable, Sendable {
    case natural, quick, expressive
    var id: String { rawValue }

    var label: String {
        switch self { case .natural: "Natural"; case .quick: "Quick"; case .expressive: "Expressive" }
    }

    var blurb: String {
        switch self {
        case .natural: "Sounds like a person reading."
        case .quick: "Clear, a little machine-like."
        case .expressive: "The most lively reading, and the slowest."
        }
    }

    /// `reason` is the sidecar's: "measured", "not_installed", "failed" or "busy"
    /// (the GPU is making a Natural book, so the time is the last known pace).
    /// Only "not_installed" promises an exact time later.
    func costLine(workSeconds: Double, measured: Bool, reason: String, now: Date, calendar: Calendar) -> String {
        let time = "\(VoiceText.cost) \(Phrasing.workTime(workSeconds)) · "
            + Phrasing.readyAround(seconds: workSeconds, now: now, calendar: calendar)
        return !measured && reason == "not_installed" ? time + ". " + VoiceText.exactAfterDownload : time
    }
}

/// A voice the sidecar offers for a language, and whether it is on this Mac yet.
struct VoiceOffer: Equatable, Sendable {
    let choice: VoiceChoice
    let installed: Bool
    let downloadMB: Int
}

/// The sidecar's answer for one voice and the book as chosen.
struct VoiceEstimate: Equatable, Sendable {
    let seconds: Double
    let measured: Bool
    let reason: String
}

/// Her pick, per language. Natural until she chooses otherwise.
struct VoiceMemory {
    let defaults: UserDefaults

    func choice(for language: BookLanguage, offered: [VoiceChoice]) -> VoiceChoice {
        let kept = defaults.string(forKey: key(language)).flatMap(VoiceChoice.init(rawValue:))
        return kept.flatMap { offered.contains($0) ? $0 : nil } ?? .natural
    }

    func set(_ choice: VoiceChoice, for language: BookLanguage) {
        defaults.set(choice.rawValue, forKey: key(language))
    }

    private func key(_ language: BookLanguage) -> String { "voice.\(language.rawValue)" }
}

/// The words of the Voice sheet that are not a voice's own.
enum VoiceText {
    static let title = "Choose a voice"
    static let done = "Done"
    static let listen = "Listen"
    static let cost = "This book:"
    static let working = "Working out how long…"
    static let keepPowered = "Leave the Mac on and plugged in."
    static let exactAfterDownload = "Exact time after the download."
    static let noEstimate = "The time couldn't be worked out."

    static let all = [title, done, listen, cost, working, keepPowered, exactAfterDownload, noEstimate,
                      "Voice", firstTime(megabytes: 3000)]

    static func firstTime(megabytes: Int) -> String {
        "First time: a \(Phrasing.size(megabytes: megabytes)) download."
    }

    static func needsPower(workSeconds: Double) -> Bool { workSeconds > 3600 }

    /// The sample's file name inside the app, without its extension.
    static func listenFile(_ choice: VoiceChoice, _ language: BookLanguage) -> String {
        "\(choice.rawValue)-\(language.rawValue)"
    }
}

extension Phrasing {
    /// The kit's estimate wording, without "left": it is a total, not a countdown.
    static func workTime(_ seconds: Double) -> String {
        let text = Estimate.humanise(seconds)
        let total = text.hasSuffix(" left") ? String(text.dropLast(" left".count)) : text
        return total.prefix(1).lowercased() + total.dropFirst()
    }

    static func readyAround(seconds: Double, now: Date, calendar: Calendar) -> String {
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

    /// A download's size, coarse: tens of megabytes, or gigabytes to a tenth.
    static func size(megabytes: Int) -> String {
        guard megabytes < 1000 else {
            let gigabytes = (Double(megabytes) / 100).rounded() / 10
            return gigabytes == gigabytes.rounded() ? "\(Int(gigabytes)) GB" : "\(gigabytes) GB"
        }
        return "\(max(10, Int((Double(megabytes) / 10).rounded()) * 10)) MB"
    }
}
