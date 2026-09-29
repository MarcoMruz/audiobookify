import Foundation

/// Python's string and `re` behaviour, where Swift's differs.
///
/// The reading code is a port of the Python converter, and the parity tests
/// hold it to Python's exact output. These are the few places the two
/// languages disagree: what counts as whitespace, and how regular expressions
/// are called.
enum PyText {
    /// `str.isspace()`: Python counts the ASCII file separators and U+0085 as
    /// whitespace; Foundation's character sets do not.
    static func isSpace(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x09...0x0D, 0x1C...0x20, 0x85, 0xA0, 0x1680, 0x2000...0x200A,
             0x2028, 0x2029, 0x202F, 0x205F, 0x3000:
            return true
        default:
            return false
        }
    }

    /// `str.strip()` with no argument.
    static func strip(_ text: String) -> String {
        let scalars = text.unicodeScalars
        guard let first = scalars.firstIndex(where: { !isSpace($0) }),
              let last = scalars.lastIndex(where: { !isSpace($0) }) else { return "" }
        return String(scalars[first...last])
    }

    /// `str.split("\n")`.
    static func lines(_ text: String) -> [String] {
        text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    /// `len(s)`: Python counts code points, not grapheme clusters.
    static func count(_ text: String) -> Int { text.unicodeScalars.count }

    /// `str.split()` with no argument: runs of whitespace, no empty pieces.
    static func words(_ text: String) -> [String] {
        text.unicodeScalars.split(whereSeparator: isSpace).map { String(String.UnicodeScalarView($0)) }
    }

    /// `str.casefold()` for the scripts books here are written in: lower case,
    /// plus the one common letter whose fold is longer than its lower case.
    static func casefold(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "ß", with: "ss")
    }

    /// Python's `\w` in a pattern: letters, numbers and `_`. ICU's also counts
    /// combining marks, which would treat an accent stored separately as part
    /// of a word where Python does not.
    static let wordClass = "\\p{L}\\p{N}_"
    /// Python's `[^\\W\\d_]`: letters, and numbers that are not digits.
    static let letterClass = "\\p{L}\\p{Nl}\\p{No}"
}

/// One compiled Python-style pattern on top of ICU.
///
/// Patterns are copied from the Python source, with one known difference to
/// translate by hand: Python's `\v` is U+000B alone, ICU's is every vertical
/// space including `\n`. Write `\x{0B}` instead.
struct PyRegex {
    struct Match {
        let result: NSTextCheckingResult
        let string: NSString

        func group(_ index: Int = 0) -> String? {
            guard index < result.numberOfRanges else { return nil }
            let range = result.range(at: index)
            return range.location == NSNotFound ? nil : string.substring(with: range)
        }

        /// Where the match ends, as the rest of the string after it.
        var rest: String { string.substring(from: NSMaxRange(result.range)) }
        var start: Int { result.range.location }
        var end: Int { NSMaxRange(result.range) }
    }

    let regex: NSRegularExpression

    init(_ pattern: String, _ options: NSRegularExpression.Options = []) {
        // Patterns are fixed in the source; a bad one is a programming error.
        regex = try! NSRegularExpression(pattern: pattern, options: options)
    }

    private func all(_ text: String) -> (NSString, [NSTextCheckingResult]) {
        let ns = text as NSString
        return (ns, regex.matches(in: text, range: NSRange(location: 0, length: ns.length)))
    }

    /// `re.search`.
    func search(_ text: String) -> Match? {
        let ns = text as NSString
        return regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length))
            .map { Match(result: $0, string: ns) }
    }

    /// `re.match`: anchored at the start.
    func match(_ text: String) -> Match? {
        let ns = text as NSString
        return regex.firstMatch(in: text, options: .anchored, range: NSRange(location: 0, length: ns.length))
            .map { Match(result: $0, string: ns) }
    }

    /// `re.fullmatch`.
    func fullMatch(_ text: String) -> Match? {
        guard let found = match(text), found.end == (text as NSString).length else { return nil }
        return found
    }

    func matches(_ text: String) -> Bool { search(text) != nil }

    /// `re.finditer`.
    func finditer(_ text: String) -> [Match] {
        let (ns, found) = all(text)
        return found.map { Match(result: $0, string: ns) }
    }

    /// `re.sub` with a function.
    func sub(_ text: String, _ replace: (Match) -> String) -> String {
        let (ns, found) = all(text)
        guard !found.isEmpty else { return text }
        var out = ""
        var cursor = 0
        for result in found {
            out += ns.substring(with: NSRange(location: cursor, length: result.range.location - cursor))
            out += replace(Match(result: result, string: ns))
            cursor = NSMaxRange(result.range)
        }
        return out + ns.substring(from: cursor)
    }

    /// `re.sub` with a plain replacement (no group references).
    func sub(_ text: String, with replacement: String) -> String {
        sub(text) { _ in replacement }
    }

    /// `re.split`: groups in the pattern are kept between the pieces, as Python does.
    func split(_ text: String) -> [String] {
        let (ns, found) = all(text)
        var pieces: [String] = []
        var cursor = 0
        for result in found {
            pieces.append(ns.substring(with: NSRange(location: cursor, length: result.range.location - cursor)))
            for index in stride(from: 1, to: result.numberOfRanges, by: 1) {
                let range = result.range(at: index)
                pieces.append(range.location == NSNotFound ? "" : ns.substring(with: range))
            }
            cursor = NSMaxRange(result.range)
        }
        pieces.append(ns.substring(from: cursor))
        return pieces
    }

    /// `re.escape`.
    static func escape(_ text: String) -> String { NSRegularExpression.escapedPattern(for: text) }
}
