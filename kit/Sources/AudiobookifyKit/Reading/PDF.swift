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
    public static func book(fromPages rawPages: [String], outline: [(page: Int, title: String)],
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

    /// The first bookmark landing on each page, in page order, so nested
    /// sub-headings do not shatter a chapter into fragments.
    public static func outline(of document: PDFDocument) -> [(page: Int, title: String)] {
        func walk(_ item: PDFOutline) -> [(page: Int, title: String)] {
            (0..<item.numberOfChildren).compactMap { item.child(at: $0) }.flatMap { child -> [(page: Int, title: String)] in
                let title = BookText.normaliseWhitespace(child.label ?? "")
                let here: [(page: Int, title: String)]
                if !title.isEmpty, let page = child.destination?.page {
                    here = [(document.index(for: page), title)]
                } else {
                    here = []
                }
                return here + walk(child)
            }
        }
        guard let root = document.outlineRoot else { return [] }
        let starts = walk(root).enumerated().sorted { ($0.element.page, $0.offset) < ($1.element.page, $1.offset) }
            .map(\.element)
        return starts.reduce(into: [(page: Int, title: String)]()) { kept, start in
            if kept.last?.page != start.page { kept.append(start) }
        }
    }

    private static func splitAt(_ pages: [String], _ starts: [(page: Int, title: String)]) -> [Chapter] {
        let boundaries = starts.map(\.page) + [pages.count]
        var chapters: [Chapter] = []
        if let first = boundaries.first, first > 0 {
            let front = PyText.strip(pages[..<min(first, pages.count)].joined(separator: "\n\n"))
            if !front.isEmpty { chapters.append(Chapter(title: "Beginning", text: front)) }
        }
        for (position, start) in starts.enumerated() {
            let from = min(boundaries[position], pages.count), to = min(boundaries[position + 1], pages.count)
            guard from < to else { continue }
            let text = PyText.strip(pages[from..<to].joined(separator: "\n\n"))
            if !text.isEmpty { chapters.append(Chapter(title: start.title, text: text)) }
        }
        return chapters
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
