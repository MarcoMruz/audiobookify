import Foundation

/// Which voice reads the book, as she sees it. The engines' names never appear.
public enum ReadingVoice: String, Codable, CaseIterable, Sendable {
    case natural, quick, expressive

    public var label: String {
        switch self { case .natural: "Natural"; case .quick: "Quick"; case .expressive: "Expressive" }
    }

    public var blurb: String {
        switch self {
        case .natural: "Sounds like a person reading."
        case .quick: "Clear, a little machine-like."
        case .expressive: "The most lively reading, and the slowest."
        }
    }

    /// Made only by the Mac; the phone itself makes Quick.
    public var isMacOnly: Bool { self != .quick }
}

/// Which voices the phone offers for a book's language.
public enum VoiceOffers {
    public static func onPhone(language: String, macThere: Bool) -> [ReadingVoice] {
        guard macThere else { return [.quick] }
        return language == Language.english ? [.natural, .quick, .expressive] : [.natural, .quick]
    }
}

/// Her pick, per language, on this device. Quick until she chooses otherwise; a pick not
/// offered now is kept for when it is offered again.
public struct VoiceMemory {
    let defaults: UserDefaults

    public init(defaults: UserDefaults) { self.defaults = defaults }

    public func choice(for language: String, offered: [ReadingVoice]) -> ReadingVoice {
        let kept = defaults.string(forKey: key(language)).flatMap(ReadingVoice.init(rawValue:))
        return kept.flatMap { offered.contains($0) ? $0 : nil } ?? .quick
    }

    public func set(_ voice: ReadingVoice, for language: String) {
        defaults.set(voice.rawValue, forKey: key(language))
    }

    private func key(_ language: String) -> String { "voice.\(language)" }
}

/// What the Mac has of each voice, published beside `macSeen`.
public struct MacVoice: Codable, Equatable, Sendable {
    public let installed: Bool
    /// Seconds of work per character of book, once the Mac has measured it.
    public let secondsPerCharacter: Double?

    public init(installed: Bool, secondsPerCharacter: Double?) {
        (self.installed, self.secondsPerCharacter) = (installed, secondsPerCharacter)
    }
}

public enum MacVoices {
    public static let key = "macVoices"

    public static func key(_ voice: ReadingVoice, _ language: String) -> String { "\(voice.rawValue)-\(language)" }

    public static func decode(_ data: Data?) -> [String: MacVoice] {
        data.flatMap { try? JSONDecoder().decode([String: MacVoice].self, from: $0) } ?? [:]
    }

    public static func encode(_ voices: [String: MacVoice]) -> Data {
        (try? JSONEncoder().encode(voices)) ?? Data()
    }
}
