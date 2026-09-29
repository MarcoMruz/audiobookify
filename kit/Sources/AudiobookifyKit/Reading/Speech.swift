import Foundation

/// Text as it should be said, rather than as it was written (speech.py).
///
/// espeak-ng already expands numbers, decimals and roman numerals; these are
/// only the places it is confidently wrong, each found by phonemising real text.
public enum Speech {
    // Roman numerals are only converted next to a word that announces a
    // division of a book: a bare `I` is a pronoun and `MIX` is a word.
    private static let headingWords = [
        "chapter", "part", "book", "volume", "act", "scene", "canto",
        "kapitola", "časť", "diel", "kniha", "zväzok", "dejstvo", "spev",
    ]
    private static let roman = PyRegex(
        "\\b(\(headingWords.joined(separator: "|")))\\s+"
        + "(?=[IVXLCDM]{1,7}\\b)(M{0,3})(CM|CD|D?C{0,3})(XC|XL|L?X{0,3})(IX|IV|V?I{0,3})\\b",
        .caseInsensitive)
    private static let romanValues: [Character: Int] = ["M": 1000, "D": 500, "C": 100, "L": 50,
                                                        "X": 10, "V": 5, "I": 1]

    static func romanToInt(_ value: String) -> Int {
        value.uppercased().reversed().reduce((total: 0, previous: 0)) { state, character in
            let digit = romanValues[character] ?? 0
            return (state.total + (digit >= state.previous ? digit : -digit), max(state.previous, digit))
        }.total
    }

    private static func spellRoman(_ match: PyRegex.Match) -> String {
        let numeral = (2...5).compactMap { match.group($0) }.joined()
        guard !numeral.isEmpty, let word = match.group(1) else { return match.group() ?? "" }
        return "\(word) \(romanToInt(numeral))"
    }

    // English. Expanded here because espeak keeps the full stop, which lands a
    // sentence-ending fall in the middle of a name.
    private static let englishTitlePairs: [(String, String)] = [
        ("Mr.", "Mister"), ("Mrs.", "Missus"), ("Ms.", "Miz"), ("Dr.", "Doctor"),
        ("Prof.", "Professor"), ("Rev.", "Reverend"), ("Lt.", "Lieutenant"),
        ("Capt.", "Captain"), ("Sgt.", "Sergeant"),
    ]
    private static let englishTitles = Dictionary(uniqueKeysWithValues: englishTitlePairs)
    private static let englishTitle = PyRegex(
        "\\b(" + englishTitlePairs.map { PyRegex.escape($0.0) }.joined(separator: "|") + ")(?=\\s)")
    /// `No.` is only "number" in front of a figure.
    private static let numberSign = PyRegex("\\bNo\\.(?=\\s+\\d)")
    private static let currencies: [String: (plural: String, singular: String)] = [
        "$": ("dollars", "dollar"), "£": ("pounds", "pound"), "€": ("euros", "euro"),
    ]
    private static let money = PyRegex("([$£€])\\s?(\\d[\\d,]*)(?:\\.(\\d{2}))?")
    /// Both sides must be figures: `well-known` is a word, `1939-1945` a range.
    private static let range = PyRegex("(?<=\\d)\\s?[-–—]\\s?(?=\\d)")

    // Slovak.
    private static let slovakAbbreviationPairs: [(String, String)] = [
        ("napr.", "napríklad"), ("atď.", "a tak ďalej"), ("tzv.", "takzvaný"),
        ("resp.", "respektíve"), ("tj.", "to jest"), ("t. j.", "to jest"),
        ("č.", "číslo"), ("str.", "strana"), ("hod.", "hodín"), ("obr.", "obrázok"),
        ("napr", "napríklad"),
    ]
    private static let slovakAbbreviations = Dictionary(uniqueKeysWithValues: slovakAbbreviationPairs)
    /// Longest first, and among equals in the order written, as Python's
    /// stable sort leaves them.
    private static let slovakAbbreviation: PyRegex = {
        let ordered = slovakAbbreviationPairs.map(\.0).enumerated()
            .sorted { ($0.element.unicodeScalars.count, -$0.offset) > ($1.element.unicodeScalars.count, -$1.offset) }
            .map { PyRegex.escape($0.element) }
        return PyRegex("(?<![\\w])(" + ordered.joined(separator: "|") + ")", .caseInsensitive)
    }()
    /// A comma between two figures is a decimal point in Slovak.
    private static let decimalComma = PyRegex("(?<=\\d),(?=\\d)")
    private static let slovakMonths = [
        "januára", "februára", "marca", "apríla", "mája", "júna",
        "júla", "augusta", "septembra", "októbra", "novembra", "decembra",
    ]
    private static let slovakDate = PyRegex(
        "\\b(\\d{1,2})\\.\\s+(\(slovakMonths.joined(separator: "|")))\\b", .caseInsensitive)
    /// Genitive, the case a spoken date takes: "desiateho mája".
    private static let slovakOrdinals: [Int: String] = [
        1: "prvého", 2: "druhého", 3: "tretieho", 4: "štvrtého", 5: "piateho",
        6: "šiesteho", 7: "siedmeho", 8: "ôsmeho", 9: "deviateho", 10: "desiateho",
        11: "jedenásteho", 12: "dvanásteho", 13: "trinásteho", 14: "štrnásteho",
        15: "pätnásteho", 16: "šestnásteho", 17: "sedemnásteho",
        18: "osemnásteho", 19: "devätnásteho", 20: "dvadsiateho",
        30: "tridsiateho",
    ]

    static func slovakOrdinal(_ day: Int) -> String? {
        if let word = slovakOrdinals[day] { return word }
        let (tens, units) = day.quotientAndRemainder(dividingBy: 10)
        guard [2, 3].contains(tens), units > 0,
              let first = slovakOrdinals[tens * 10], let second = slovakOrdinals[units] else { return nil }
        return "\(first) \(second)"
    }

    private static func spellSlovakDate(_ match: PyRegex.Match) -> String {
        guard let day = match.group(1).flatMap(Int.init), let ordinal = slovakOrdinal(day),
              let month = match.group(2) else { return match.group() ?? "" }
        return "\(ordinal) \(month)"
    }

    /// The abbreviation's full stop sometimes also ends the sentence, and
    /// expanding it away would take the sentence's falling intonation with it.
    private static let sentenceFollows = PyRegex("\\s*$|\\s+[\"'“(]?[A-ZÁÄČĎÉÍĽĹŇÓÔŔŠŤÚÝŽ]")

    private static func spellSlovakAbbreviation(_ match: PyRegex.Match) -> String {
        guard let found = match.group(1), let word = slovakAbbreviations[found.lowercased()] else {
            return match.group() ?? ""
        }
        guard found.hasSuffix(".") else { return word }
        return sentenceFollows.match(match.rest) != nil ? "\(word)." : word
    }

    private static func spellMoney(_ match: PyRegex.Match) -> String {
        guard let symbol = match.group(1), let whole = match.group(2),
              let unit = currencies[symbol] else { return match.group() ?? "" }
        let name = whole.replacingOccurrences(of: ",", with: "") == "1" ? unit.singular : unit.plural
        return match.group(3).map { "\(whole) \(name) \($0)" } ?? "\(whole) \(name)"
    }

    /// Rewrite `text` into the words the voice should actually say.
    public static func speak(_ text: String, language: String = "en") -> String {
        guard !text.isEmpty else { return text }
        var out = roman.sub(text, spellRoman)
        out = range.sub(out, with: language == "sk" ? " až " : " to ")
        if language == "sk" {
            out = slovakDate.sub(out, spellSlovakDate)
            out = decimalComma.sub(out, with: " celá ")
            out = slovakAbbreviation.sub(out, spellSlovakAbbreviation)
        } else {
            out = money.sub(out, spellMoney)
            out = numberSign.sub(out, with: "Number")
            out = englishTitle.sub(out) { englishTitles[$0.group(1) ?? ""] ?? ($0.group() ?? "") }
        }
        return out
    }
}
