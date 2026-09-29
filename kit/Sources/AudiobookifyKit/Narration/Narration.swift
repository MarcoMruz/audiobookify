import Foundation

/// How fast the book is read. Piper's length scale is a duration multiplier,
/// so a larger number is slower (synth.py SPEED_PRESETS).
public enum SpeedPreset: String, CaseIterable, Sendable {
    case slower, normal, faster

    public var lengthScale: Float {
        switch self {
        case .slower: return 1.30
        case .normal: return 1.15
        case .faster: return 1.00
        }
    }

    public static func resolve(_ name: String) -> SpeedPreset {
        SpeedPreset(rawValue: PyText.strip(name).lowercased()) ?? .normal
    }
}

/// The silences between spoken chunks, and the spoken title (synth.py).
public enum Narration {
    public static let pauseAfterTitle = 0.45
    public static let pauseAfterParagraph = 0.55
    public static let pauseAfterSentence = 0.30
    public static let pauseMidSentence = 0.05

    public static func pauseAfter(_ chunk: Chunk, isTitle: Bool) -> Double {
        if isTitle { return pauseAfterTitle }
        if !chunk.endsSentence { return pauseMidSentence }
        return chunk.endsParagraph ? pauseAfterParagraph : pauseAfterSentence
    }

    /// Every chapter opens with its title, read as one sentence.
    public static func titleChunk(_ title: String) -> Chunk {
        let scalars = title.unicodeScalars
        let kept = scalars[..<(scalars.lastIndex { $0 != "." }.map(scalars.index(after:)) ?? scalars.startIndex)]
        return Chunk(text: String(String.UnicodeScalarView(kept)) + ".")
    }

    public static func silence(seconds: Double, sampleRate: Int) -> Int {
        Int(Double(sampleRate) * seconds)
    }
}
