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
            // Both halves are already stripped, so joining them is all Python's
            // f"{pending} {piece}".strip() does; extended in place, because a
            // long run of initials would otherwise be copied at every piece.
            if pending.isEmpty { pending = piece } else { pending += " " + piece }
            if endsWithAbbreviation(pending, language: language) { continue }
            sentences.append(pending)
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

    /// Break one over-long sentence at the most natural point available:
    /// Python's recursive `_fit`, walked by position so a very long run is not
    /// copied again at every cut.
    static func fit(_ sentence: String, _ maxCharacters: Int) -> [String] {
        let scalars = Array(sentence.unicodeScalars)
        let separators = clauseBreaks.map { Array($0.unicodeScalars) }
        func text(_ range: Range<Int>) -> String { String(String.UnicodeScalarView(scalars[range])) }
        func stripped(_ range: Range<Int>) -> Range<Int> {
            var lower = range.lowerBound, upper = range.upperBound
            while lower < upper && PyText.isSpace(scalars[lower]) { lower += 1 }
            while upper > lower && PyText.isSpace(scalars[upper - 1]) { upper -= 1 }
            return lower..<upper
        }
        /// `rfind(needle, start, start + maxCharacters + 1)`, relative to `start`.
        func lastCut(_ needle: [Unicode.Scalar], from start: Int, to end: Int) -> Int? {
            let limit = min(end, start + maxCharacters + 1)
            guard limit - start >= needle.count else { return nil }
            return stride(from: limit - needle.count, through: start, by: -1).first { at in
                needle.indices.allSatisfy { scalars[at + $0] == needle[$0] }
            }.map { $0 - start }
        }

        var parts: [String] = []
        var current = 0..<scalars.count
        while current.count > maxCharacters {
            var advanced = false
            for separator in separators {
                guard let cut = lastCut(separator, from: current.lowerBound, to: current.upperBound), cut > 0 else { continue }
                let split = current.lowerBound + cut + separator.count
                let head = stripped(current.lowerBound..<split), tail = stripped(split..<current.upperBound)
                if !head.isEmpty && !tail.isEmpty {
                    parts.append(text(head))
                    current = tail
                    advanced = true
                    break
                }
            }
            if !advanced {
                parts.append(text(current.lowerBound..<current.lowerBound + maxCharacters))
                current = (current.lowerBound + maxCharacters)..<current.upperBound
            }
        }
        return parts + [text(current)]
    }

    private static func endsWithAbbreviation(_ text: String, language: String) -> Bool {
        guard text.hasSuffix(".") else { return false }
        // Only the last word matters, so only it is read -- from the end.
        let scalars = text.unicodeScalars.dropLast()
        guard let end = scalars.lastIndex(where: { !PyText.isSpace($0) }) else { return false }
        let start = scalars[..<end].lastIndex(where: PyText.isSpace).map { scalars.index(after: $0) } ?? scalars.startIndex
        let lastWord = String(scalars[start...end])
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
