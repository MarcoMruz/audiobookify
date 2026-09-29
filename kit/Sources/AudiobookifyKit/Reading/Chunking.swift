import Foundation

/// One call to the voice, and what the silence after it should be (chunking.py).
public struct Chunk: Equatable, Sendable {
    public let text: String
    public let endsSentence: Bool
    public let endsParagraph: Bool

    public init(text: String, endsSentence: Bool = true, endsParagraph: Bool = false) {
        self.text = text
        self.endsSentence = endsSentence
        self.endsParagraph = endsParagraph
    }
}

/// Split a chapter into whole sentences, packed into chunks the voice reads
/// one at a time. Lengths are counted in code points, as Python counts them,
/// so the limits land in the same place on accented text.
public enum Chunking {
    public static let maxChunkCharacters = 400
    /// A sentence split across two calls arrives as two flat halves, so only a
    /// runaway with no sentence end at all is ever broken.
    public static let maxSentenceCharacters = 1000

    private static let sentenceEnd = PyRegex("(?<=[.!?])[\"')\\]]*\\s+|\\n\\s*\\n")
    private static let englishAbbreviations: Set<String> = [
        "mr", "mrs", "ms", "dr", "prof", "sr", "jr", "st", "mt",
        "vs", "etc", "eg", "ie", "no", "vol", "fig", "approx",
    ]
    /// Slovak abbreviates far more, and several of these end mid-clause.
    private static let slovakAbbreviations: Set<String> = [
        "napr", "atď", "tzv", "resp", "str", "č", "obr", "tab", "tj", "t", "j",
        "s", "r", "o", "a", "spol", "ul", "sv", "pozn", "prekl", "vyd", "hod",
        "min", "mil", "mld", "tis", "ks", "cca", "max",
    ]
    private static let clauseBreaks = ["; ", ": ", ", ", " — ", " - ", " "]
    private static let paragraph = PyRegex("\\n\\s*\\n")
    private static let paragraphEnd = PyRegex("[.!?…:\"'”“’‘»«›‹)\\]–—]\\s*$")

    private static func abbreviations(_ language: String) -> Set<String> {
        language == "sk" ? englishAbbreviations.union(slovakAbbreviations) : englishAbbreviations
    }

    public static func splitSentences(_ text: String, language: String = "en") -> [String] {
        var sentences: [String] = []
        var pending = ""
        for raw in sentenceEnd.split(text) {
            let piece = PyText.strip(raw)
            guard !piece.isEmpty else { continue }
            let candidate = pending.isEmpty ? piece : PyText.strip("\(pending) \(piece)")
            if endsWithAbbreviation(candidate, language: language) {
                pending = candidate
                continue
            }
            sentences.append(candidate)
            pending = ""
        }
        if !pending.isEmpty { sentences.append(pending) }
        return sentences
    }

    /// Whole sentences packed into chunks of roughly `maxCharacters`. A
    /// paragraph always ends its chunk, so its pause is never lost inside one.
    public static func chunkText(_ text: String, maxCharacters: Int = maxChunkCharacters,
                                 language: String = "en",
                                 maxSentence: Int = maxSentenceCharacters) -> [Chunk] {
        var chunks: [Chunk] = []
        var current = ""
        var currentLength = 0

        func flush(_ endsParagraph: Bool) {
            guard !current.isEmpty else { return }
            chunks.append(Chunk(text: current, endsSentence: true, endsParagraph: endsParagraph))
            current = ""
            currentLength = 0
        }

        for (sentence, endsParagraph) in sentencesWithParagraphs(text, language: language) {
            let parts = fit(sentence, maxSentence)
            for (position, part) in parts.enumerated() {
                let length = PyText.count(part)
                // Only the last piece of a broken sentence finishes it.
                if position < parts.count - 1 {
                    flush(false)
                    chunks.append(Chunk(text: part, endsSentence: false))
                    continue
                }
                if current.isEmpty {
                    current = part
                    currentLength = length
                } else if currentLength + 1 + length <= maxCharacters {
                    current += " " + part
                    currentLength += 1 + length
                } else {
                    flush(false)
                    current = part
                    currentLength = length
                }
                if endsParagraph { flush(true) }
            }
        }
        flush(false)
        return chunks
    }

    private static func sentencesWithParagraphs(_ text: String, language: String) -> [(String, Bool)] {
        paragraphs(text).flatMap { block -> [(String, Bool)] in
            let sentences = splitSentences(block, language: language)
            return sentences.enumerated().map { ($0.element, $0.offset == sentences.count - 1) }
        }
    }

    /// Paragraphs, with the false breaks of a badly converted book mended: a
    /// break with no sentence end before it and a lower-case letter after it.
    static func paragraphs(_ text: String) -> [String] {
        paragraph.split(text).map(PyText.strip).filter { !$0.isEmpty }
            .reduce(into: [String]()) { blocks, block in
                if let last = blocks.last, runsOn(last, block) {
                    blocks[blocks.count - 1] = "\(last) \(block)"
                } else {
                    blocks.append(block)
                }
            }
    }

    private static func runsOn(_ before: String, _ after: String) -> Bool {
        guard !paragraphEnd.matches(before), let first = after.unicodeScalars.first else { return false }
        return first.properties.isLowercase
    }

    /// Break one over-long sentence at the most natural point available.
    static func fit(_ sentence: String, _ maxCharacters: Int) -> [String] {
        let scalars = Array(sentence.unicodeScalars)
        guard scalars.count > maxCharacters else { return [sentence] }
        let window = String(String.UnicodeScalarView(scalars[0..<min(scalars.count, maxCharacters + 1)]))
        for separator in clauseBreaks {
            if let cut = lastIndex(of: separator, in: window), cut > 0 {
                let split = cut + PyText.count(separator)
                let head = PyText.strip(String(String.UnicodeScalarView(scalars[0..<split])))
                let tail = PyText.strip(String(String.UnicodeScalarView(scalars[split...])))
                if !head.isEmpty && !tail.isEmpty { return [head] + fit(tail, maxCharacters) }
            }
        }
        return [String(String.UnicodeScalarView(scalars[0..<maxCharacters]))]
            + fit(String(String.UnicodeScalarView(scalars[maxCharacters...])), maxCharacters)
    }

    /// `str.rfind`, as a code-point offset.
    private static func lastIndex(of needle: String, in text: String) -> Int? {
        let hay = Array(text.unicodeScalars), pin = Array(needle.unicodeScalars)
        guard pin.count <= hay.count else { return nil }
        return stride(from: hay.count - pin.count, through: 0, by: -1)
            .first { Array(hay[$0..<$0 + pin.count]) == pin }
    }

    private static func endsWithAbbreviation(_ text: String, language: String) -> Bool {
        guard text.hasSuffix(".") else { return false }
        let words = String(text.dropLast()).unicodeScalars
            .split(whereSeparator: PyText.isSpace).map { String(String.UnicodeScalarView($0)) }
        guard let lastWord = words.last else { return false }
        let last = strip(lastWord.lowercased(), characters: "(\"'[")
        if !last.isEmpty && last.unicodeScalars.allSatisfy({ [.decimal, .digit].contains($0.properties.numericType) }) {
            return language == "sk"
        }
        return abbreviations(language).contains(last)
            || (last.unicodeScalars.count == 1 && last.unicodeScalars.first!.properties.isAlphabetic)
    }

    /// `str.strip(chars)`.
    private static func strip(_ text: String, characters: String) -> String {
        let set = Set(characters.unicodeScalars)
        let scalars = text.unicodeScalars
        guard let first = scalars.firstIndex(where: { !set.contains($0) }),
              let last = scalars.lastIndex(where: { !set.contains($0) }) else { return "" }
        return String(scalars[first...last])
    }
}
