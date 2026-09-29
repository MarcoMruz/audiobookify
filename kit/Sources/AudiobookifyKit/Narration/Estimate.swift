import Foundation

/// How far along a conversion is, and how long is left (estimate.py).
public struct ReadingProgress: Equatable, Sendable {
    /// Below this fraction the rate so far is mostly warm-up.
    public static let minFractionForEstimate = 0.04
    /// ...and a floor in time too, for very short books.
    public static let minSecondsForEstimate = 1.5

    public let charactersDone: Int
    public let charactersTotal: Int
    public let elapsedSeconds: Double

    public init(charactersDone: Int, charactersTotal: Int, elapsedSeconds: Double) {
        self.charactersDone = charactersDone
        self.charactersTotal = charactersTotal
        self.elapsedSeconds = elapsedSeconds
    }

    public var fraction: Double {
        guard charactersTotal > 0 else { return 0 }
        return min(1, max(0, Double(charactersDone) / Double(charactersTotal)))
    }

    /// Nil until there is enough evidence for an honest guess.
    public var secondsRemaining: Double? {
        guard charactersDone > 0, charactersTotal > 0,
              elapsedSeconds >= Self.minSecondsForEstimate,
              fraction >= Self.minFractionForEstimate else { return nil }
        let rate = Double(charactersDone) / elapsedSeconds
        guard rate > 0 else { return nil }
        return max(0, Double(charactersTotal - charactersDone) / rate)
    }
}

public enum Estimate {
    /// Deliberately coarse, as the Mac words it.
    public static func humanise(_ seconds: Double?) -> String {
        guard let seconds else { return "Working out how long this will take" }
        if seconds < 45 { return "Less than a minute left" }
        // Half up, as estimate.py rounds.
        let minutes = Int(seconds / 60 + 0.5)
        if minutes <= 1 { return "About a minute left" }
        if minutes < 60 { return "About \(minutes) minutes left" }
        let hours = minutes / 60, remainder = minutes % 60
        if remainder < 8 { return hours == 1 ? "About an hour left" : "About \(hours) hours left" }
        if hours == 1 { return "About an hour and \(remainder) minutes left" }
        return "About \(hours) hours and \(remainder) minutes left"
    }
}
