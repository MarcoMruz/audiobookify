import Foundation

/// Title pages, imprints and contents pages: the book's furniture, found page
/// by page or section by section (narrative.py, second half).
///
/// Every rule needs positive evidence. "This page has little prose on it" is
/// not evidence: a chapter's first page, a short last page, a poem and a line
/// of dialogue all look like that.
public enum BookMatter {
    private static let contentsHeadingWithin = 6
    private static let contentsPreambleMax = 300
    private static let contentsMinEntries = 3
    private static let contentsEntryMax = 70
    private static let contentsEntryShare = 0.8
    private static let contentsNumberedShare = 0.4
    private static let contentsMaxSentences = 2
    private static let contentsMaxDescents = 1
    private static let leaderShare = 0.6
    private static let continuationMaxJump = 3

    private static let trailingPage = PyRegex("(?:\\s*(?:[.·…]\\s*){3,}|\\s+)(\\d{1,4})$")
    private static let trailingLeader = PyRegex("[\\s.·…*]{3,}$")
    private static let leaderEntry = PyRegex("\\S.*?(?:[.·…]\\s*){3,}\\d{1,4}$")
    private static let bareNumber = PyRegex("^\\d{1,4}$")
    private static let numeralLine = PyRegex("^(?:[IVXLC]+|\\d{1,3})\\.$")
    private static let sentenceEndLine = PyRegex("[.!?…][\"'”“’»]*$")
    /// A full stop after a lower-case word, mid-line: wrapped prose, not a title.
    private static let sentenceInside = PyRegex(
        "[[\(PyText.letterClass)]--[A-ZÁÄČĎÉÍĹĽŇÓÔŔŠŤÚÝŽ]]{2}[.!?…]\\s+\\S")

    private static let titlePageLines = 8
    private static let titlePageLineMax = 50
    private static let titlePageMaxSentences = 1
    private static let frontMatterPages = 5
    private static let backMatterPages = 3
    private static let storySentences = 3
    private static let proseLine = 40
    private static let proseCharacters = 400

    private static let imprintAnchor = PyRegex(
        "©|\\bISBN[\\s:-]*\\d|\\bCIP\\b|catalogu?e record|library of congress"
        + "|all rights reserved|všetky práva vyhradené", .caseInsensitive)
    private static let imprintLabel = PyRegex("^([^:\\n]{1,30}):\\s*\\S")
    private static let imprintKeyword = PyRegex(
        "vydal|vydav|vydan|sadzb|tlač|zdroj|prekl|ilustr|obálk|redakt|korekt|grafi|"
        + "návrh|editor|publish|print|cover|translat|typeset|design", .caseInsensitive)
    private static let imprintStart = PyRegex(
        "^(?:vydal[oa]?|vydavateľstvo|\\S+ vydanie|tlačiareň|vytlačil[oa]?|"
        + "published|printed|first published|typeset)\\b", .caseInsensitive)
    private static let imprintMaxCharacters = 800
    private static let imprintOtherShare = 0.5

    private static func lines(_ text: String) -> [String] {
        PyText.lines(text).map(PyText.strip).filter { !$0.isEmpty }
    }

    private static func endsSentence(_ line: String) -> Bool {
        sentenceEndLine.matches(line) && numeralLine.match(line) == nil
    }

    private static func isSentence(_ line: String) -> Bool {
        sentenceInside.matches(line) || endsSentence(line)
    }

    /// A contents page: a heading, then a list of titles pointing at pages. A
    /// list with no page numbers only counts where the caller knows it is at
    /// the edge of the book: in the middle, a poem titled "Obsah" looks the same.
    public static func isContentsPage(_ text: String, allowUnnumbered: Bool = false) -> Bool {
        let lines = lines(text)
        let heading = lines.prefix(contentsHeadingWithin).firstIndex { line in
            Narrative.contentsTitles.contains(Narrative.normalisedTitle(line))
                && ![".", ",", ";", "?", "!", "…"].contains { line.hasSuffix($0) }
        }
        guard let heading else {
            let leaders = lines.filter { leaderEntry.match($0) != nil }.count
            return lines.count >= contentsMinEntries && Double(leaders) / Double(lines.count) >= leaderShare
        }
        guard lines[..<heading].reduce(0, { $0 + PyText.count($1) }) <= contentsPreambleMax else { return false }
        let entries = Array(lines[(heading + 1)...])
        guard entries.count >= contentsMinEntries else { return false }
        // Measured without the leaders and page: dot leaders run an entry to the
        // edge of the page, and a PDF reader may run two entries into one line.
        let short = entries.filter { PyText.count(entryTitle($0)) <= contentsEntryMax }.count
        guard Double(short) / Double(entries.count) >= contentsEntryShare else { return false }

        let numbered = entries.filter { trailingPage.matches($0) || bareNumber.match($0) != nil }.count
        if Double(numbered) >= max(2, contentsNumberedShare * Double(entries.count)) {
            // Old contents describe each chapter in a sentence; the ascending
            // page numbers are what make them a list.
            return pagesAscend(entries)
        }
        guard allowUnnumbered else { return false }
        let titles = entries.map { trailingLeader.sub($0, with: "") }
        return titles.filter(isSentence).count <= contentsMaxSentences
    }

    private static let leaderRun = PyRegex("(?:\\s*[.·…]){3,}\\s*")

    /// The words of an entry: its page and every run of leaders taken out.
    private static func entryTitle(_ line: String) -> String {
        PyText.strip(leaderRun.sub(trailingPage.sub(line, with: ""), with: " "))
    }

    private static func pageNumbers(_ lines: [String]) -> [Int] {
        lines.compactMap { line -> Int? in
            if let found = trailingPage.search(line) { return found.group(1).flatMap { Int($0) } }
            return bareNumber.match(line)?.group().flatMap { Int($0) }
        }
    }

    /// A misread digit in a scan can put one page number out of order.
    private static func pagesAscend(_ lines: [String], after: Int = 0) -> Bool {
        let pages = [after] + pageNumbers(lines)
        return zip(pages, pages.dropFirst()).filter { $1 < $0 }.count <= contentsMaxDescents
    }

    /// The next page of a contents list: no heading, just more entries.
    private static func continuesContents(_ text: String, previous: String) -> Bool {
        let lines = lines(text)
        guard lines.count >= contentsMinEntries else { return false }
        func isEntry(_ line: String) -> Bool {
            PyText.count(line) <= contentsEntryMax && trailingPage.matches(line)
        }
        let earlier = pageNumbers(self.lines(previous)), later = pageNumbers(lines)
        guard let last = earlier.last, let first = later.first, isEntry(lines[0]) else { return false }
        return Double(lines.filter(isEntry).count) / Double(lines.count) >= contentsEntryShare
            && first <= last * continuationMaxJump
            && pagesAscend(lines, after: last)
    }

    private static func isTitlePage(_ text: String) -> Bool {
        let lines = lines(text)
        return !lines.isEmpty && lines.count <= titlePageLines
            && lines.allSatisfy { PyText.count($0) <= titlePageLineMax }
            && lines.filter(endsSentence).count <= titlePageMaxSentences
    }

    /// An anchor (©, an ISBN, a rights line) or two labelled lines of the
    /// "Sadzba: ..." kind. Loose words at a line's start are only weak evidence.
    private static func isImprint(_ text: String) -> Bool {
        guard PyText.count(text) <= imprintMaxCharacters else { return false }
        var anchors = 0, weak = 0, others = 0, otherSentences = 0
        var labels: Set<String> = []
        let lines = lines(text)
        for line in lines {
            if imprintAnchor.matches(line) {
                anchors += 1
            } else if let label = imprintLabel.match(line)?.group(1), imprintKeyword.matches(label) {
                labels.insert(PyText.casefold(label))
            } else if imprintStart.match(line) != nil {
                weak += 1
            } else {
                others += 1
                if isSentence(line) { otherSentences += 1 }
            }
        }
        if anchors > 0 {
            // An anthology prints a source and a © line under a poem; an
            // imprint is mostly lines like those.
            return anchors + labels.count + weak >= 2
                && Double(others) <= Double(lines.count) * imprintOtherShare
        }
        return labels.count >= 2 && otherSentences == 0
    }

    private static func isStory(_ text: String) -> Bool {
        let lines = lines(text)
        return lines.filter(isSentence).count >= storySentences
            || lines.filter { PyText.count($0) >= proseLine }.reduce(0, { $0 + PyText.count($1) }) >= proseCharacters
    }

    /// Which pages (or sections) are the book's furniture rather than the book.
    /// Positions are kept so a caller can blank pages without moving bookmarks.
    public static func matter(_ texts: [String]) -> [Bool] {
        let count = texts.count
        let contents = texts.map { isContentsPage($0) }
        let story = texts.indices.filter { isStory(texts[$0]) && !contents[$0] }
        let front = 0..<min(story.first ?? count, frontMatterPages)
        let back = story.last.map { max($0 + 1, count - backMatterPages)..<count } ?? 0..<0

        var matter = contents
        for index in texts.indices.dropFirst() where matter[index - 1] && !matter[index] {
            matter[index] = continuesContents(texts[index], previous: texts[index - 1])
        }
        let edges = Array(front) + Array(back)
        let imprints = edges.filter { isImprint(texts[$0]) }
        imprints.forEach { matter[$0] = true }

        // An unnumbered list under "Obsah" is a contents list only in a book
        // with a story in it; in a book of poems it may be a poem called "Obsah".
        if !story.isEmpty {
            edges.forEach { matter[$0] = matter[$0] || isContentsPage(texts[$0], allowUnnumbered: true) }
        }
        // A title page or dedication is recognised by standing ahead of the imprint.
        if let firstImprint = imprints.first(where: front.contains) {
            (0..<firstImprint).forEach { matter[$0] = matter[$0] || isTitlePage(texts[$0]) }
        }
        let allMatter = texts.indices.allSatisfy { PyText.strip(texts[$0]).isEmpty || matter[$0] }
        return allMatter ? Array(repeating: false, count: count) : matter
    }
}
