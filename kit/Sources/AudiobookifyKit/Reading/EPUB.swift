import Foundation
import ZIPFoundation

/// EPUB reading off the package's spine (epub.py).
public enum EPUB {
    private static let container = "META-INF/container.xml"
    private static let encryption = "META-INF/encryption.xml"
    private static let containerNS = "urn:oasis:names:tc:opendocument:xmlns:container"
    private static let opfNS = "http://www.idpf.org/2007/opf"
    private static let dcNS = "http://purl.org/dc/elements/1.1/"
    private static let ncxNS = "http://www.daisy.org/z3986/2005/ncx/"

    /// Spine entries shorter than this are almost always dividers, half-title
    /// pages or blank separators rather than chapters.
    static let minChapterCharacters = 500

    private struct Item { let href: String; let mediaType: String; let properties: String }

    /// The manifest as Python's dict holds it: by id, iterated in first-seen
    /// order, with a repeated id's later entry winning.
    private struct Manifest {
        private var order: [String] = []
        private var items: [String: Item] = [:]

        init(_ entries: [(id: String, item: Item)]) {
            for (id, item) in entries {
                if items[id] == nil { order.append(id) }
                items[id] = item
            }
        }

        subscript(id: String) -> Item? { items[id] }
        var values: [Item] { order.compactMap { items[$0] } }
    }

    public static func read(_ url: URL) throws -> Book {
        guard let data = try? Data(contentsOf: url),
              let archive = try? Archive(data: data, accessMode: .read) else { throw ReadingError.unreadableFile }
        let names = Set(archive.map(\.path))
        if names.contains(encryption) { throw ReadingError.drmProtected }
        guard names.contains(container) else { throw ReadingError.unreadableFile }
        return try read(archive)
    }

    /// A missing entry is `nil`, and the spine simply skips it; one that is
    /// there but will not read -- a failed checksum, broken compression -- is
    /// a damaged file, and the reader is told so rather than handed a gap.
    private static func entry(_ archive: Archive, _ path: String) throws -> Data? {
        guard let entry = archive[path] else { return nil }
        var data = Data()
        do {
            _ = try archive.extract(entry) { data.append($0) }
        } catch {
            throw ReadingError.unreadableFile
        }
        return data
    }

    private static func required(_ archive: Archive, _ path: String) throws -> Data {
        guard let data = try entry(archive, path) else { throw ReadingError.unreadableFile }
        return data
    }

    private static func read(_ archive: Archive) throws -> Book {
        let opfPath = try packagePath(archive)
        let opf = try XMLElement.parse(try required(archive, opfPath))
        let base = (opfPath as NSString).deletingLastPathComponent

        // In file order, and a repeated id keeps its last entry: Python's dict
        // does both, and the cover and navigation lookups depend on the order.
        let ordered: [(id: String, item: Item)] = opf.descendants(opfNS, "manifest")
            .flatMap { $0.children(opfNS, "item") }
            .compactMap { item in
                guard let id = item["id"], !id.isEmpty, let href = item["href"], !href.isEmpty else { return nil }
                return (id, Item(href: join(base, href), mediaType: item["media-type"] ?? "",
                                 properties: item["properties"] ?? ""))
            }
        let manifest = Manifest(ordered)

        let titles = navTitles(archive, opf, manifest)
        var chapters: [Chapter] = []
        for idref in spineIDs(opf) {
            guard let item = manifest[idref] else { continue }
            guard item.mediaType.contains("html")
                    || [".xhtml", ".html", ".htm"].contains(where: item.href.hasSuffix) else { continue }
            guard let raw = try entry(archive, item.href) else { continue }

            let (text, heading) = HTMLText.documentText(raw)
            let title = titles[item.href] ?? (heading.isEmpty ? "Chapter \(chapters.count + 1)" : heading)
            if Narrative.isContentsChapter(title: title, text: text) { continue }
            // The length test runs after the filter: a copyright page is long
            // enough to look like a chapter until its small print is gone.
            let cleaned = Narrative.dropRepeatedTitle(title, Narrative.stripNonNarrative(text))
            guard PyText.count(cleaned) >= minChapterCharacters else { continue }
            chapters.append(Chapter(title: title, text: cleaned))
        }

        let matter = BookMatter.matter(chapters.map(\.text))
        chapters = zip(chapters, matter).filter { !$0.1 }.map(\.0)
        guard !chapters.isEmpty else { throw ReadingError.noTextFound }

        let (cover, coverMime) = cover(archive, opf, manifest)
        // Publishers get dc:language wrong often enough that the text is
        // consulted whenever the declared value is missing or unsupported.
        let sample = chapters.prefix(3).map { String(String.UnicodeScalarView($0.text.unicodeScalars.prefix(2000))) }
            .joined(separator: "\n")
        let language = Language.resolve(declared: meta(opf, "language"), sample: sample)
        return Book(title: meta(opf, "title") ?? "Audiobook", author: meta(opf, "creator") ?? "Unknown",
                    chapters: BookText.localiseTitles(chapters, language: language), language: language,
                    cover: cover, coverMime: coverMime,
                    genre: Genre.fromSubjects(opf.descendants(dcNS, "subject").map { $0.text ?? "" }))
    }

    private static func packagePath(_ archive: Archive) throws -> String {
        let root = try XMLElement.parse(try required(archive, container))
        guard let path = root.first(containerNS, "rootfile")?["full-path"], !path.isEmpty else {
            throw ReadingError.unreadableFile
        }
        return path
    }

    private static func spineIDs(_ opf: XMLElement) -> [String] {
        opf.descendants(opfNS, "spine").flatMap { $0.children(opfNS, "itemref") }
            .compactMap { ref in
                guard let id = ref["idref"], !id.isEmpty, (ref["linear"] ?? "yes") != "no" else { return nil }
                return id
            }
    }

    private static func meta(_ opf: XMLElement, _ name: String) -> String? {
        guard let text = opf.first(dcNS, name)?.text, !text.isEmpty else { return nil }
        let value = BookText.normaliseWhitespace(text)
        return value.isEmpty ? nil : value
    }

    /// Document href to its title, from the EPUB 3 navigation document, or
    /// the EPUB 2 NCX when there is none.
    private static func navTitles(_ archive: Archive, _ opf: XMLElement, _ manifest: Manifest) -> [String: String] {
        var titles: [String: String] = [:]
        for item in manifest.values where item.properties.split(separator: " ").contains("nav") {
            guard let raw = (try? entry(archive, item.href)) ?? nil, let nav = HTMLText.parse(raw) else { continue }
            let navBase = (item.href as NSString).deletingLastPathComponent
            for anchor in nav.all("a") {
                guard let href = anchor.attributes["href"] else { continue }
                let target = join(navBase, String(href.split(separator: "#", omittingEmptySubsequences: false)[0]))
                let label = BookText.normaliseWhitespace(anchor.textContent)
                if !target.isEmpty && !label.isEmpty && titles[target] == nil { titles[target] = label }
            }
        }
        if !titles.isEmpty { return titles }

        guard let tocID = opf.first(opfNS, "spine")?["toc"], let ncxItem = manifest[tocID],
              let raw = (try? entry(archive, ncxItem.href)) ?? nil, let ncx = try? XMLElement.parse(raw) else { return titles }
        let ncxBase = (ncxItem.href as NSString).deletingLastPathComponent
        for point in ncx.descendants(ncxNS, "navPoint") {
            guard let label = point.first(ncxNS, "navLabel")?.first(ncxNS, "text"),
                  let src = point.children(ncxNS, "content").first?["src"], !src.isEmpty else { continue }
            let target = join(ncxBase, String(src.split(separator: "#", omittingEmptySubsequences: false)[0]))
            let text = BookText.normaliseWhitespace(label.text ?? "")
            if !text.isEmpty && titles[target] == nil { titles[target] = text }
        }
        return titles
    }

    private static func cover(_ archive: Archive, _ opf: XMLElement, _ manifest: Manifest) -> (Data?, String?) {
        var found = manifest.values.first { $0.properties.split(separator: " ").contains("cover-image") }
        if found == nil,
           let id = opf.descendants(opfNS, "metadata").flatMap({ $0.children(opfNS, "meta") })
               .first(where: { $0["name"] == "cover" })?["content"] {
            found = manifest[id]
        }
        guard let item = found, let data = (try? entry(archive, item.href)) ?? nil else { return (nil, nil) }
        return (data, item.mediaType.isEmpty ? "image/jpeg" : item.mediaType)
    }

    /// `posixpath.normpath(posixpath.join(base, href))`, or `href` alone at the root.
    static func join(_ base: String, _ href: String) -> String {
        guard !base.isEmpty else { return href }
        let joined = href.hasPrefix("/") ? href : base + "/" + href
        var parts: [String] = []
        for part in joined.split(separator: "/", omittingEmptySubsequences: true).map(String.init) {
            switch part {
            case ".": continue
            case "..": if !parts.isEmpty && parts.last != ".." { parts.removeLast() } else if !joined.hasPrefix("/") { parts.append("..") }
            default: parts.append(part)
            }
        }
        let path = parts.joined(separator: "/")
        return joined.hasPrefix("/") ? "/" + path : (path.isEmpty ? "." : path)
    }
}
