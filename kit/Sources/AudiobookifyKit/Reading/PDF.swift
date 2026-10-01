import Foundation
import PDFKit

/// Whether a PDF is a scan of paper rather than a document with a text layer.
public struct PageAnalysis: Equatable, Sendable {
    public let pageCount: Int
    public let totalCharacters: Int
    public let isScanned: Bool
}

/// PDF reading from the text layer (pdf.py). A scanned book has no text
/// layer; the Mac reads those with OCR, the phone says to use the Mac.
public enum PDF {
    /// A typeset page carries well over a thousand characters; a scan only
    /// whatever stray text the scanner left.
    public static let scannedCharsPerPage = 100
    /// With no bookmarks there is nothing to find chapters from, so pages are
    /// grouped into listenable parts of about this length.
    public static let pagesPerPart = 25
    /// Bookmarks nest sections under chapters and chapters under parts. Children
    /// that start this many pages apart on average are chapters; closer ones are
    /// sections of the bookmark above them.
    public static let chapterPages = 8.0
    /// A bookmark this close to the top of its page (as a share of its height)
    /// starts with the page: above it are only the margin and the heading.
    public static let topOfPage = 0.2

    public struct Bookmark: Equatable {
        public let page: Int
        public let title: String
        public var children: [Bookmark]
        /// How far down its page it points, 0 at the top and 1 at the bottom.
        public let at: Double

        public init(page: Int, title: String, children: [Bookmark] = [], at: Double = 0) {
            self.page = page
            self.title = title
            self.children = children
            self.at = at
        }
    }

    public typealias Start = (page: Int, title: String, at: Double)

    public static func analysePages(_ pages: [String], threshold: Int = scannedCharsPerPage) -> PageAnalysis {
        let total = pages.reduce(0) { $0 + PyText.count(PyText.strip($1)) }
        let mean = pages.isEmpty ? 0 : Double(total) / Double(pages.count)
        return PageAnalysis(pageCount: pages.count, totalCharacters: total,
                            isScanned: !pages.isEmpty && mean < Double(threshold))
    }

    public static func read(_ url: URL) throws -> Book {
        guard let document = PDFDocument(url: url) else { throw ReadingError.unreadableFile }
        if document.isLocked && !document.unlock(withPassword: "") {
            // An empty owner password is the common "printing restricted" case;
            // anything else is real protection.
            throw ReadingError.drmProtected
        }
        let pages = (0..<document.pageCount).map { document.page(at: $0)?.string ?? "" }
        if analysePages(pages).isScanned { throw ReadingError.scannedNotSupported }

        let attributes = document.documentAttributes ?? [:]
        let title = (attributes[PDFDocumentAttribute.titleAttribute] as? String).map(BookText.normaliseWhitespace)
        let author = (attributes[PDFDocumentAttribute.authorAttribute] as? String).map(BookText.normaliseWhitespace)
        return try book(fromPages: pages, outline: outline(of: document),
                        metadata: (title, author, declaredLanguage(document)))
    }

    /// Everything after the text layer: running lines, book matter, language
    /// and chapters, as `extract_pdf` does them.
    public static func book(fromPages rawPages: [String], outline: [Start],
                            metadata: (title: String?, author: String?, language: String?)) throws -> Book {
        var pages = rawPages.map { BookText.normaliseWhitespace($0).precomposedStringWithCanonicalMapping }
        guard pages.contains(where: { !$0.isEmpty }) else { throw ReadingError.noTextFound }

        // Only a print layout repeats a line at the same edge of many pages,
        // so this happens while the pages are still separate.
        pages = Narrative.dropRunningLines(pages)
        // Blanked rather than removed, so bookmarks still point at the right page.
        pages = zip(pages, BookMatter.matter(pages)).map { $1 ? "" : $0 }

        let sample = pages.prefix(10).joined(separator: "\n")
        let language = Language.resolve(declared: metadata.language, sample: sample)
        let chapters = Narrative.cleanChapters(outline.isEmpty ? splitIntoParts(pages) : splitAt(pages, outline))
        guard !chapters.isEmpty else { throw ReadingError.noTextFound }

        let title = metadata.title.flatMap { $0.isEmpty ? nil : $0 } ?? "Audiobook"
        let author = metadata.author.flatMap { $0.isEmpty ? nil : $0 } ?? "Unknown"
        return Book(title: title, author: author,
                    chapters: BookText.localiseTitles(chapters, language: language), language: language)
    }

    /// Where the chapters start, from the PDF's bookmarks.
    public static func outline(of document: PDFDocument) -> [Start] {
        chapterStarts(bookmarks(of: document), pageCount: document.pageCount)
    }

    /// The bookmark tree. A bookmark that cannot be read hands its children up to its own level.
    static func bookmarks(of document: PDFDocument) -> [Bookmark] {
        func build(_ item: PDFOutline) -> [Bookmark] {
            (0..<item.numberOfChildren).compactMap { item.child(at: $0) }.flatMap { child -> [Bookmark] in
                let title = BookText.normaliseWhitespace(child.label ?? "")
                let children = build(child)
                guard !title.isEmpty, let destination = child.destination, let page = destination.page else { return children }
                return [Bookmark(page: document.index(for: page), title: title, children: children,
                                 at: howFarDown(destination, on: page))]
            }
        }
        return document.outlineRoot.map(build) ?? []
    }

    /// A destination that fits the whole page has no height: it points at the top.
    private static func howFarDown(_ destination: PDFDestination, on page: PDFPage) -> Double {
        let height = Double(page.bounds(for: .mediaBox).height)
        let top = Double(destination.point.y)
        guard height > 0, top != Double(kPDFDestinationUnspecifiedValue) else { return 0 }
        return min(max(1 - top / height, 0), 1)
    }

    /// Each chapter's start, in page order: a bookmark gives way to its children when
    /// they are chapters, and its own opening page (a part's title page) joins the first.
    public static func chapterStarts(_ bookmarks: [Bookmark], pageCount: Int) -> [Start] {
        let ordered = bookmarks.enumerated().sorted { ($0.element.page, $0.offset) < ($1.element.page, $1.offset) }.map(\.element)
        let ends = ordered.dropFirst().map(\.page) + [pageCount]
        return zip(ordered, ends).flatMap { mark, end -> [Start] in
            guard holdsChapters(mark) else { return [(mark.page, mark.title, mark.at)] }
            let inner = chapterStarts(mark.children, pageCount: end)
            return [(mark.page, inner[0].title, mark.at)] + inner.dropFirst()
        }
    }

    private static func holdsChapters(_ mark: Bookmark) -> Bool {
        let pages = mark.children.map(\.page).sorted()
        let gaps = zip(pages, pages.dropFirst()).map { Double($1 - $0) }
        return !gaps.isEmpty && gaps.reduce(0, +) / Double(gaps.count) >= chapterPages
    }

    /// Where the title is printed on its page, across line breaks and case: of its
    /// appearances, the one nearest the bookmark's height. Offsets are UTF-16.
    private static func headingAt(_ page: String, _ title: String, after: Int, at: Double) -> Int? {
        let words = title.split(whereSeparator: \.isWhitespace).map { NSRegularExpression.escapedPattern(for: String($0)) }
        guard !words.isEmpty,
              let pattern = try? NSRegularExpression(pattern: words.joined(separator: "\\s+"), options: .caseInsensitive) else { return nil }
        let length = (page as NSString).length
        let found = pattern.matches(in: page, range: NSRange(location: after, length: max(length - after, 0))).map(\.range.location)
        let expected = at * Double(PyText.count(page))
        return found.min { abs(Double($0) - expected) < abs(Double($1) - expected) }
    }

    /// Chapters cut where each heading is printed: at the top of its page when the
    /// bookmark points there or the heading is not found on it.
    static func splitAt(_ pages: [String], _ starts: [Start]) -> [Chapter] {
        let cuts = starts.reduce(into: [(page: Int, offset: Int, title: String)]()) { cuts, start in
            let samePage = cuts.last?.page == start.page
            if !samePage && start.at <= topOfPage {
                cuts.append((start.page, 0, start.title))
                return
            }
            let offset = start.page < pages.count
                ? headingAt(pages[start.page], start.title, after: samePage ? cuts.last!.offset : 0, at: start.at) : nil
            if offset == nil && samePage { return }
            cuts.append((start.page, offset ?? 0, start.title))
        }
        guard let first = cuts.first else { return [] }
        let front = (first.page, first.offset) > (0, 0) ? text(pages, from: (0, 0), to: (first.page, first.offset)) : ""
        let ends = cuts.dropFirst().map { ($0.page, $0.offset) } + [(pages.count, 0)]
        let chapters = zip(cuts, ends).compactMap { cut, end -> Chapter? in
            let body = text(pages, from: (cut.page, cut.offset), to: end)
            return body.isEmpty ? nil : Chapter(title: cut.title, text: body)
        }
        return (front.isEmpty ? [] : [Chapter(title: "Beginning", text: front)]) + chapters
    }

    private static func text(_ pages: [String], from start: (Int, Int), to end: (Int, Int)) -> String {
        func slice(_ page: String, _ from: Int, _ to: Int?) -> String {
            let utf16 = page as NSString
            let until = min(to ?? utf16.length, utf16.length)
            return from < until ? utf16.substring(with: NSRange(location: from, length: until - from)) : ""
        }
        let ((first, offset), (last, until)) = (start, end)
        guard first < pages.count else { return "" }
        if first == last { return PyText.strip(slice(pages[first], offset, until)) }
        let pieces = [slice(pages[first], offset, nil)] + pages[(first + 1)..<min(last, pages.count)]
            + (last < pages.count ? [slice(pages[last], 0, until)] : [])
        return PyText.strip(pieces.joined(separator: "\n\n"))
    }

    private static func splitIntoParts(_ pages: [String]) -> [Chapter] {
        stride(from: 0, to: pages.count, by: pagesPerPart).reduce(into: [Chapter]()) { chapters, start in
            let text = PyText.strip(pages[start..<min(start + pagesPerPart, pages.count)].joined(separator: "\n\n"))
            if !text.isEmpty { chapters.append(Chapter(title: "Part \(chapters.count + 1)", text: text)) }
        }
    }

    /// PDFs may declare /Lang in the catalog. Most do not.
    private static func declaredLanguage(_ document: PDFDocument) -> String? {
        guard let catalog = document.documentRef?.catalog else { return nil }
        var value: CGPDFStringRef?
        guard CGPDFDictionaryGetString(catalog, "Lang", &value), let value,
              let text = CGPDFStringCopyTextString(value) as String? else { return nil }
        return Language.normaliseCode(text)
    }
}
