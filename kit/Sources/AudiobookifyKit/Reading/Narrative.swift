import Foundation

/// Dropping the parts of a book that were never meant to be heard (narrative.py).
///
/// The bias is deliberate and one-directional: a page number read aloud is a
/// blemish; a dropped sentence is a hole in the story. Where a line is
/// ambiguous between prose and furniture, it stays.
public enum Narrative {
    // Page numbers and running lines.
    private static let pageNumber = PyRegex("^[\\s\\-–—|(\\[]*\\d{1,4}[\\s\\-–—|)\\]]*$")
    private static let romanPage = PyRegex(
        "^[\\s\\-–—|]*(?=[ivxl]{2,7}[\\s\\-–—|]*$)(?:xl|l?x{0,3})(?:ix|iv|v?i{0,3})[\\s\\-–—|]*$")
    private static let labelledPage = PyRegex("^\\s*(?:page|strana|str\\.?|s\\.)\\s*\\d{1,4}\\s*$",
                                              .caseInsensitive)
    private static let runningHeader = PyRegex(
        "^\\s*(?:\\d{1,4}\\s*[|·•]\\s*\\S.{0,60}|\\S.{0,60}?\\s*[|·•]\\s*\\d{1,4})\\s*$")
    static let runningLineMinPages = 4
    static let runningLineShare = 0.5

    // Footnotes, citations, links.
    private static let footnoteMarkers = "¹²³⁴⁵⁶⁷⁸⁹⁰†‡"
    private static let footnoteLine = PyRegex("^\\s*[\(footnoteMarkers)]+\\s*\\S")
    private static let inlineMarker = PyRegex("[\(footnoteMarkers)]+")
    private static let citation = PyRegex("\\[\\s*\\d{1,3}\\s*\\]")
    private static let link = PyRegex(
        "(?:https?://|www\\.)\\S+?(?=[.,;:!?)\\]'\"]*(?:\\s|$))|\\S+@\\S+\\.\\w{2,}", .caseInsensitive)
    private static let gapBeforePunctuation = PyRegex("\\s+([.,;:!?)\\]])")
    private static let doubleSpace = PyRegex(" {2,}")

    // Copyright pages.
    private static let legalAnywhere = ["©", "library of congress",
                                        "cataloguing-in-publication", "cataloging-in-publication"]
    private static let legalPattern = PyRegex(
        "no part of this \\w+ may|\\bis[bs]n\\b[\\s:-]*(?:\\d[\\s-]?){7,12}[\\dX]", .caseInsensitive)
    private static let rightsReserved = PyRegex(
        "(?:all rights reserved|všetky práva vyhradené)\\.?\\s*$", .caseInsensitive)
    private static let legalInShortLine = ["autorské práva", "vytlačené v"]
    private static let legalAtStart = ["first published", "published by", "translation copyright", "typeset",
                                       "printed in", "cover design", "prvé vydanie", "vydavateľstvo", "vydal"]
    static let legalAtStartMax = 120

    // Contents sections.
    static let contentsTitles: Set<String> = ["contents", "table of contents", "index", "obsah", "register"]
    private static let dotLeaders = PyRegex("(?:[.·…]\\s*){3,}\\d{1,4}\\s*$")
    private static let numberedEntry = PyRegex("^\\d{1,3}[.)]\\s+\\S[^.!?]{0,78}$")
    private static let contentsShapeRatio = 0.6
    private static let contentsMinLines = 3
    private static let titlePunctuation = PyRegex("[^\(PyText.wordClass)\\s]")

    private static let numeral = "(?:(?=[CLXVI])C{0,2}(?:XC|XL|L?X{0,3})(?:IX|IV|V?I{0,3})|\\d+)"
    private static let chapterNumber = PyRegex(
        "^(?:(?i:chapter|part|book|kapitola|časť|kniha|diel)\\s+\(numeral)\\.?|\(numeral)\\.)$")

    // Project Gutenberg wraps every book in a licence header and a licence of
    // about seventeen minutes read aloud, fenced by these marker lines.
    private static let gutenbergStart = PyRegex(
        "^\\*{3}\\s*START OF (?:THE|THIS) PROJECT GUTENBERG EBOOK\\b[^*\\n]*\\**\\s*",
        [.caseInsensitive, .anchorsMatchLines])
    private static let gutenbergEnd = PyRegex(
        "^\\*{3}\\s*END OF (?:THE|THIS) PROJECT GUTENBERG EBOOK\\b.*$",
        [.caseInsensitive, .anchorsMatchLines])

    /// Remove everything in `text` that is not meant to be read aloud.
    public static func stripNonNarrative(_ text: String) -> String {
        let raw = PyText.lines(stripGutenberg(text)).map(PyText.strip)
        let lines = raw.map(cleanLine)
        var dropped = raw.indices.map { !raw[$0].isEmpty && (isFurniture(raw[$0]) || lines[$0].isEmpty) }
        // A contents-shaped line is only furniture next to furniture.
        for index in lines.indices where !dropped[index] && numberedEntry.match(lines[index]) != nil {
            if droppedNeighbour(lines, dropped, index) { dropped[index] = true }
        }
        let kept = lines.indices.filter { !dropped[$0] }.map { lines[$0] }
        return BookText.normaliseWhitespace(kept.joined(separator: "\n"))
    }

    private static func stripGutenberg(_ text: String) -> String {
        var out = text as NSString
        if let end = gutenbergEnd.search(out as String) {
            out = out.substring(to: end.start) as NSString
        }
        guard let start = gutenbergStart.search(out as String) else { return out as String }
        return out.substring(from: start.end)
    }

    /// Drop the heading at the top of `text` when it is the announced title.
    /// A printed heading often breaks over two lines, so leading lines are
    /// joined until they spell the title; stopping short of it only counts for
    /// a chapter number, because prose often starts with the title's words.
    public static func dropRepeatedTitle(_ title: String, _ text: String) -> String {
        let wanted = comparable(title)
        guard !wanted.isEmpty else { return text }
        let lines = PyText.lines(text)
        var heard = ""
        var lastHeadingLine: Int?
        for (index, line) in lines.enumerated() {
            if PyText.strip(line).isEmpty { continue }
            let candidate = PyText.strip("\(heard) \(comparable(line))")
            if candidate != wanted && !wanted.hasPrefix("\(candidate) ") { break }
            heard = candidate
            lastHeadingLine = index
            if heard == wanted { break }
        }
        guard let last = lastHeadingLine else { return text }
        let heading = lines[...last].map(PyText.strip).filter { !$0.isEmpty }.joined(separator: " ")
        if heard != wanted && chapterNumber.match(heading) == nil { return text }
        return BookText.normaliseWhitespace(lines[(last + 1)...].joined(separator: "\n"))
    }

    static func comparable(_ text: String) -> String {
        PyText.words(normalisedTitle(text)).joined(separator: " ")
    }

    /// Remove the header or footer a print layout repeats on most pages,
    /// wherever on the page it turns up.
    public static func dropRunningLines(_ pages: [String]) -> [String] {
        guard pages.count >= runningLineMinPages else { return pages }
        let edges = pages.flatMap(edgeLines).reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
        let threshold = Double(pages.count) * runningLineShare
        let repeated = Set(edges.filter { Double($0.value) >= threshold }.keys)
        guard !repeated.isEmpty else { return pages }
        return pages.map { page in
            PyText.lines(page).filter { !repeated.contains(PyText.casefold(PyText.strip($0))) }
                .joined(separator: "\n")
        }
    }

    /// Whether a whole section is a contents list rather than a chapter.
    public static func isContentsChapter(title: String, text: String) -> Bool {
        if contentsTitles.contains(normalisedTitle(title)) { return true }
        let lines = PyText.lines(text).map(PyText.strip).filter { !$0.isEmpty }
        guard lines.count >= contentsMinLines else { return false }
        let entries = lines.filter { dotLeaders.matches($0) || numberedEntry.match($0) != nil }.count
        return Double(entries) / Double(lines.count) >= contentsShapeRatio
    }

    /// Every reader's last step: chapters with nothing unspeakable left in them.
    public static func cleanChapters(_ chapters: [Chapter]) -> [Chapter] {
        chapters.compactMap { chapter in
            guard !isContentsChapter(title: chapter.title, text: chapter.text) else { return nil }
            let text = dropRepeatedTitle(chapter.title, stripNonNarrative(chapter.text))
            return text.isEmpty ? nil : Chapter(title: chapter.title, text: text)
        }
    }

    // MARK: - lines

    /// Remove the things that ride along inside an otherwise good sentence.
    private static func cleanLine(_ line: String) -> String {
        var out = link.sub(line, with: "")
        out = citation.sub(out, with: "")
        out = inlineMarker.sub(out, with: "")
        // A removal leaves a hole before a full stop, an audible stumble.
        out = gapBeforePunctuation.sub(out) { $0.group(1) ?? "" }
        return PyText.strip(doubleSpace.sub(out, with: " "))
    }

    private static func isFurniture(_ line: String) -> Bool {
        guard !line.isEmpty else { return false }
        if pageNumber.match(line) != nil || romanPage.match(line) != nil
            || labelledPage.match(line) != nil || runningHeader.match(line) != nil { return true }
        if footnoteLine.match(line) != nil { return true }
        let lowered = PyText.casefold(line)
        if legalAnywhere.contains(where: lowered.contains) { return true }
        if legalPattern.matches(line) { return true }
        let short = PyText.count(line) <= legalAtStartMax
        if short && rightsReserved.matches(line) { return true }
        if short && legalInShortLine.contains(where: lowered.contains) { return true }
        if short && legalAtStart.contains(where: lowered.hasPrefix) { return true }
        return false
    }

    /// Whether the nearest real line on either side was dropped; a blank line
    /// between paragraphs is not a neighbour.
    private static func droppedNeighbour(_ lines: [String], _ dropped: [Bool], _ index: Int) -> Bool {
        let before = lines.indices.reversed().filter { $0 < index }.first { !lines[$0].isEmpty }
        let after = lines.indices.filter { $0 > index }.first { !lines[$0].isEmpty }
        return (before.map { dropped[$0] } ?? false) || (after.map { dropped[$0] } ?? false)
    }

    /// The first and last real lines of a page, where furniture lives.
    private static func edgeLines(_ page: String) -> Set<String> {
        let lines = PyText.lines(page).map(PyText.strip).filter { !$0.isEmpty }.map(PyText.casefold)
        guard let first = lines.first, let last = lines.last else { return [] }
        return [first, last]
    }

    static func normalisedTitle(_ title: String) -> String {
        PyText.casefold(PyText.strip(titlePunctuation.sub(title, with: "")))
    }
}
