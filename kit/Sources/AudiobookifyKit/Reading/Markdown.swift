import cmark_gfm
import cmark_gfm_extensions
import Foundation

/// Markdown reading: CommonMark with tables, then the shared markup-to-prose
/// rules (markdown.py). The file's own front matter names the book.
public enum Markdown {
    /// A short Markdown section is usually something the author meant to write,
    /// so this is far lower than EPUB's front-matter threshold.
    static let minChapterCharacters = 80
    private static let headings = ["h1", "h2", "h3", "h4", "h5", "h6"]

    public static func read(_ url: URL) throws -> Book {
        guard let data = try? Data(contentsOf: url) else { throw ReadingError.unreadableFile }
        // Python reads as UTF-8, replacing what does not decode, and in text
        // mode, which turns \r\n and \r into \n.
        let raw = String(decoding: data, as: UTF8.self)
            .replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            // Composed, so front matter and headings compare as the text does.
            .precomposedStringWithCanonicalMapping

        let (metadata, body) = splitFrontMatter(raw)
        let doc = render(body)
        let title = metadata["title"] ?? titleFrom(doc) ?? url.deletingPathExtension().lastPathComponent
        let chapters = Narrative.cleanChapters(chapters(doc))
        guard !chapters.isEmpty else { throw ReadingError.noTextFound }

        let sample = chapters.prefix(3).map { String(String.UnicodeScalarView($0.text.unicodeScalars.prefix(2000))) }
            .joined(separator: "\n")
        let language = Language.resolve(declared: metadata["language"], sample: sample)
        let author = BookText.normaliseWhitespace(metadata["author"] ?? "")
        let name = BookText.normaliseWhitespace(title)
        return Book(title: name.isEmpty ? "Audiobook" : name, author: author.isEmpty ? "Unknown" : author,
                    chapters: BookText.localiseTitles(chapters, language: language), language: language)
    }

    /// Peel off a leading `--- key: value ---` block. Only title, author and
    /// language are used; anything else is skipped, and never read aloud.
    public static func splitFrontMatter(_ raw: String) -> (metadata: [String: String], body: String) {
        let lines = splitLines(raw)
        guard let first = lines.first, ["---", "+++"].contains(PyText.strip(first)) else { return ([:], raw) }
        let fence = PyText.strip(first)
        guard let close = lines.indices.dropFirst().first(where: { PyText.strip(lines[$0]) == fence }) else {
            // An unterminated fence is not front matter; it is ordinary content.
            return ([:], raw)
        }
        let metadata = lines[1..<close].reduce(into: [String: String]()) { found, line in
            guard let colon = line.firstIndex(of: ":") else { return }
            let key = PyText.strip(String(line[..<colon])).lowercased()
            let value = strip(PyText.strip(String(line[line.index(after: colon)...])), quotes: "\"'")
            found[key] = value
        }
        return (metadata, lines[(close + 1)...].joined(separator: "\n"))
    }

    /// Which heading level starts a chapter; 0 means "do not split".
    public static func chapterLevel(html: String) -> Int {
        chapterLevel(HTMLText.fragment(html, strip: []))
    }

    static func chapterLevel(_ doc: HTMLNode) -> Int {
        let counts = Dictionary(uniqueKeysWithValues: headings.map { ($0, doc.count($0)) })
        if counts["h1"]! >= 2 { return 1 }
        if counts["h2"]! >= 2 { return 2 }
        if counts["h1"]! == 1 && counts["h2"]! <= 1 && counts["h3"]! >= 2 { return 3 }
        return 0
    }

    // MARK: -

    private static func render(_ body: String) -> HTMLNode {
        cmark_gfm_core_extensions_ensure_registered()
        // CommonMark with tables, raw HTML passed through: markdown-it's
        // "commonmark" preset with "table" enabled, as the Mac uses.
        let options = CMARK_OPT_DEFAULT | CMARK_OPT_UNSAFE
        guard let parser = cmark_parser_new(options) else { return HTMLText.fragment("", strip: []) }
        defer { cmark_parser_free(parser) }
        if let table = cmark_find_syntax_extension("table") {
            cmark_parser_attach_syntax_extension(parser, table)
        }
        // Fed by byte count, not as a C string: a NUL in the file would end it.
        let bytes = Array(body.utf8)
        bytes.withUnsafeBufferPointer { buffer in
            buffer.baseAddress.map { base in
                base.withMemoryRebound(to: CChar.self, capacity: buffer.count) {
                    cmark_parser_feed(parser, $0, buffer.count)
                }
            }
        }
        guard let document = cmark_parser_finish(parser) else { return HTMLText.fragment("", strip: []) }
        defer { cmark_node_free(document) }
        guard let html = cmark_render_html(document, options, cmark_parser_get_syntax_extensions(parser)) else {
            return HTMLText.fragment("", strip: [])
        }
        defer { free(html) }
        // Code blocks are unreadable aloud and images have no spoken form;
        // link text survives, the address does not.
        return HTMLText.fragment(String(cString: html),
                                 strip: HTMLText.stripTags.union(HTMLText.codeTags).union(["img"]))
    }

    /// A single leading h1 is the document's title, not a chapter.
    private static func titleFrom(_ doc: HTMLNode) -> String? {
        let found = doc.all("h1")
        guard found.count == 1 else { return nil }
        let title = HTMLText.textOf(found[0])
        return title.isEmpty ? nil : title
    }

    private static func chapters(_ doc: HTMLNode) -> [Chapter] {
        let level = chapterLevel(doc)
        guard level > 0 else {
            let text = HTMLText.textOf(doc)
            let heading = HTMLText.firstHeading(doc)
            return text.isEmpty ? [] : [Chapter(title: heading.isEmpty ? "Beginning" : heading, text: text)]
        }

        let marker = "h\(level)"
        var sections: [(heading: String, elements: [HTMLNode])] = []
        var preamble: [HTMLNode] = []
        for element in doc.children where element.name != nil {
            if element.name == marker {
                sections.append((HTMLText.textOf(element), []))
            } else if !sections.isEmpty {
                sections[sections.count - 1].elements.append(element)
            } else {
                preamble.append(element)
            }
        }

        var chapters: [Chapter] = []
        let front = BookText.normaliseWhitespace(preamble.map(HTMLText.textOf).joined(separator: "\n\n"))
        if PyText.count(front) >= minChapterCharacters { chapters.append(Chapter(title: "Beginning", text: front)) }

        for (heading, elements) in sections {
            let text = BookText.normaliseWhitespace(elements.map(HTMLText.textOf).joined(separator: "\n\n"))
            guard !text.isEmpty else { continue }
            // A heading with almost nothing under it belongs to the section above.
            if PyText.count(text) < minChapterCharacters, let previous = chapters.last {
                chapters[chapters.count - 1] = Chapter(title: previous.title,
                                                       text: "\(previous.text)\n\n\(heading)\n\n\(text)")
                continue
            }
            chapters.append(Chapter(title: heading.isEmpty ? "Chapter \(chapters.count + 1)" : heading, text: text))
        }
        return chapters
    }

    /// `str.splitlines()`: every line boundary Python knows, and no empty last line.
    static func splitLines(_ text: String) -> [String] {
        let breaks: Set<Unicode.Scalar> = ["\n", "\r", "\u{0B}", "\u{0C}", "\u{1C}", "\u{1D}", "\u{1E}",
                                           "\u{85}", "\u{2028}", "\u{2029}"]
        var lines: [String] = []
        var current = String.UnicodeScalarView()
        var previous: Unicode.Scalar?
        for scalar in text.unicodeScalars {
            if scalar == "\n" && previous == "\r" { previous = scalar; continue }
            if breaks.contains(scalar) {
                lines.append(String(current))
                current = String.UnicodeScalarView()
            } else {
                current.append(scalar)
            }
            previous = scalar
        }
        if !current.isEmpty { lines.append(String(current)) }
        return lines
    }

    private static func strip(_ text: String, quotes: String) -> String {
        let set = Set(quotes.unicodeScalars)
        let scalars = text.unicodeScalars
        guard let first = scalars.firstIndex(where: { !set.contains($0) }),
              let last = scalars.lastIndex(where: { !set.contains($0) }) else { return "" }
        return String(scalars[first...last])
    }
}
