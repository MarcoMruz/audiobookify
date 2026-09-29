import Foundation

/// What language a book is in, so the right voice reads it (language.py).
///
/// Metadata is used when the file supplies it, but ebook metadata is often
/// wrong or missing, so the text is the fallback -- and it has to work on
/// Slovak prose that happens to contain none of the obviously Slovak letters.
public enum Language {
    public static let slovak = "sk"
    public static let english = "en"
    public static let fallback = english

    /// Letters that decide the question on sight: carons and Slovak's own vowels
    /// never occur in English, not even in its borrowed words.
    static let strongCharacters = Set("äčďĺľňôŕšťž".unicodeScalars)
    /// Acute accents only ever support a verdict: English writes "café".
    static let weakCharacters = Set("áéíóúý".unicodeScalars)

    static let slovakStopwords: Set<String> = [
        "a", "aby", "ak", "ale", "alebo", "ako", "aj", "bol", "bola", "boli", "byť",
        "do", "ho", "i", "iba", "ja", "je", "jeho", "jej", "keď", "ktorá", "ktoré",
        "ktorý", "len", "má", "me", "mu", "my", "na", "nie", "no", "od", "on", "ona",
        "po", "pod", "pre", "pri", "sa", "si", "so", "sme", "sú", "tak", "takže",
        "to", "tu", "už", "v", "vo", "však", "vy", "za", "zo", "že",
    ]
    static let englishStopwords: Set<String> = [
        "a", "about", "all", "an", "and", "are", "as", "at", "be", "been", "but",
        "by", "for", "from", "had", "has", "have", "he", "her", "his", "i", "in",
        "is", "it", "its", "not", "of", "on", "or", "she", "so", "that", "the",
        "their", "them", "there", "they", "this", "to", "was", "were", "what",
        "which", "with", "would", "you",
    ]
    // Words in both lists ("a", "i", "no", "to") carry no information.
    private static let slovakMarkers = slovakStopwords.subtracting(englishStopwords)
    private static let englishMarkers = englishStopwords.subtracting(slovakStopwords)

    private static let word = PyRegex("[\(PyText.letterClass)]+")

    static let minWordsForDetection = 12
    static let clearWinMargin = 3
    static let minSlovakMarkedWords = 3
    static let minSlovakMarkedRatio = 0.02
    static let minSlovakMarkedForRatio = 2

    /// 'sk-SK', 'slk', 'en_GB' become 'sk' / 'en'; anything else is nil.
    public static func normaliseCode(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        let code = PyRegex("[-_]").split(PyText.strip(value).lowercased())[0]
        if ["sk", "slk", "slo"].contains(code) { return slovak }
        if ["en", "eng"].contains(code) { return english }
        return nil
    }

    /// Best guess at the language of a block of prose.
    public static func detect(_ text: String) -> String {
        let words = word.finditer(text).compactMap { $0.group() }.map { $0.lowercased() }
        guard !words.isEmpty else { return fallback }

        let marked = words.filter { $0.unicodeScalars.contains(where: strongCharacters.contains) }.count
        if marked >= minSlovakMarkedWords
            || (marked >= minSlovakMarkedForRatio
                && Double(marked) / Double(words.count) >= minSlovakMarkedRatio) {
            return slovak
        }

        let counts = words.reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
        let slovakHits = slovakMarkers.reduce(0) { $0 + counts[$1, default: 0] }
        let englishHits = englishMarkers.reduce(0) { $0 + counts[$1, default: 0] }

        if slovakHits + englishHits < minWordsForDetection {
            if slovakHits >= clearWinMargin && englishHits == 0 { return slovak }
            if englishHits >= clearWinMargin && slovakHits == 0 { return english }
            return fallback
        }
        // Acute accents break a tie but never overturn a clear verdict.
        if slovakHits == englishHits {
            let weak = text.lowercased().unicodeScalars.contains(where: weakCharacters.contains)
            return weak ? slovak : english
        }
        return slovakHits > englishHits ? slovak : english
    }

    /// An explicit choice first, then the file's metadata, then the words.
    public static func resolve(declared: String?, sample: String, override: String? = nil) -> String {
        normaliseCode(override) ?? normaliseCode(declared) ?? detect(sample)
    }
}
