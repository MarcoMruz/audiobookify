import Foundation
import libxml2

/// A document as the reading rules see it: elements and text, nothing else.
/// Comments and processing instructions carry no words and are left out.
indirect enum HTMLNode {
    case element(name: String, attributes: [String: String], children: [HTMLNode])
    case text(String)

    var name: String? { if case .element(let name, _, _) = self { name } else { nil } }
    var attributes: [String: String] { if case .element(_, let a, _) = self { a } else { [:] } }
    var children: [HTMLNode] { if case .element(_, _, let children) = self { children } else { [] } }

    /// lxml's `text_content()`: every piece of text inside, in order.
    var textContent: String {
        switch self {
        case .text(let text): text
        case .element(_, _, let children): children.map(\.textContent).joined()
        }
    }

    /// The first element named `name` at any depth, in document order.
    func first(_ name: String) -> HTMLNode? {
        for child in children {
            if child.name == name { return child }
            if let found = child.first(name) { return found }
        }
        return nil
    }

    /// Every element named `name` at any depth, in document order.
    func all(_ name: String) -> [HTMLNode] {
        children.flatMap { ($0.name == name ? [$0] : []) + $0.all(name) }
    }

    func count(_ name: String) -> Int {
        children.reduce(0) { $0 + ($1.name == name ? 1 : 0) + $1.count(name) }
    }
}

/// Markup to words worth reading aloud, shared by EPUB and Markdown
/// (htmltext.py). Parsed by libxml2's HTML parser, the one lxml uses.
enum HTMLText {
    /// Never spoken: `nav` is a table of contents read out as a wall of names.
    static let stripTags: Set<String> = ["script", "style", "head", "nav", "svg"]
    /// Also never spoken, for Markdown: a code block read aloud is noise.
    static let codeTags: Set<String> = ["pre"]
    /// Elements that end a paragraph: the blank line after each is what the
    /// chunker reads as a paragraph end.
    static let paragraphTags: Set<String> = [
        "p", "div", "h1", "h2", "h3", "h4", "h5", "h6",
        "li", "tr", "blockquote", "section", "article", "pre", "dt", "dd",
        "figure", "figcaption", "hr", "header", "footer", "aside",
    ]
    /// Elements that end a line but not a paragraph.
    static let lineTags: Set<String> = ["br", "td", "th"]

    /// (readable text, first heading) for one HTML document.
    static func documentText(_ raw: Data, stripCode: Bool = false) -> (text: String, heading: String) {
        guard let root = parse(raw) else { return ("", "") }
        let prepared = prepare(root, strip: stripTags.union(stripCode ? codeTags : []))
        return (textOf(prepared), firstHeading(prepared))
    }

    /// A fragment, as `parse_fragment` wraps one: always a single `div`.
    static func fragment(_ html: String, strip: Set<String>) -> HTMLNode {
        let wrapped = Data("<div>\(html)</div>".utf8)
        let body = parse(wrapped)?.first("body")
        // Everything in the body, not just the wrapper: a stray </div> in the
        // source closes the wrapper early, and what follows is still the book.
        let content = body?.children ?? []
        let root: HTMLNode = content.count == 1 && content[0].name == "div"
            ? content[0] : .element(name: "div", attributes: [:], children: content)
        return prepare(root, strip: strip)
    }

    /// Composed (NFC): a letter stored as base plus accent would otherwise
    /// fail every comparison the reading rules make.
    static func textOf(_ node: HTMLNode) -> String {
        BookText.normaliseWhitespace(node.textContent).precomposedStringWithCanonicalMapping
    }

    static func firstHeading(_ root: HTMLNode) -> String {
        for tag in ["h1", "h2", "h3"] {
            if let found = root.first(tag) {
                let heading = PyText.words(textOf(found)).joined(separator: " ")
                if !heading.isEmpty { return heading }
            }
        }
        return ""
    }

    // MARK: - lxml's tree, rebuilt

    /// A charset the document names for itself.
    private static let declaredCharset = try! NSRegularExpression(
        pattern: "(?:encoding|charset)\\s*=\\s*[\"']?[A-Za-z0-9_.:-]+", options: .caseInsensitive)

    static func parse(_ raw: Data) -> HTMLNode? {
        // A document naming no charset is UTF-8, as EPUB requires; left to
        // itself the parser assumes Latin-1.
        let head = String(decoding: raw.prefix(1024), as: UTF8.self)
        // A byte-order mark names the encoding without any declaration.
        let bom = [[0xEF, 0xBB, 0xBF], [0xFF, 0xFE], [0xFE, 0xFF]].contains { raw.starts(with: $0) }
        let declared = bom || declaredCharset.firstMatch(in: head, range: NSRange(head.startIndex..., in: head)) != nil
        // HUGE (the XML flag; libxml2 2.9's HTML parser honours it): old HTML
        // with unclosed inline tags nests past the default
        // depth, and everything below it would be silently lost.
        let options = Int32(HTML_PARSE_RECOVER.rawValue | HTML_PARSE_NONET.rawValue
                            | HTML_PARSE_COMPACT.rawValue | HTML_PARSE_NOERROR.rawValue
                            | HTML_PARSE_NOWARNING.rawValue | XML_PARSE_HUGE.rawValue)
        let doc: htmlDocPtr? = raw.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return nil }
            return htmlReadMemory(base.assumingMemoryBound(to: CChar.self), Int32(bytes.count),
                                  nil, declared ? nil : "UTF-8", options)
        }
        guard let doc else { return nil }
        defer { xmlFreeDoc(doc) }
        guard let root = xmlDocGetRootElement(doc) else { return nil }
        return convert(root)
    }

    private static func convert(_ node: xmlNodePtr) -> HTMLNode? {
        switch node.pointee.type {
        case XML_ELEMENT_NODE:
            let name = String(cString: node.pointee.name).lowercased()
            var attributes: [String: String] = [:]
            var attribute = node.pointee.properties
            while let current = attribute {
                if let value = xmlGetProp(node, current.pointee.name) {
                    attributes[String(cString: current.pointee.name).lowercased()] = String(cString: value)
                    xmlFree(value)
                }
                attribute = current.pointee.next
            }
            var children: [HTMLNode] = []
            var child = node.pointee.children
            while let current = child {
                if let converted = convert(current) { children.append(converted) }
                child = current.pointee.next
            }
            return .element(name: name, attributes: attributes, children: children)
        case XML_TEXT_NODE, XML_CDATA_SECTION_NODE:
            guard let content = xmlNodeGetContent(node) else { return .text("") }
            defer { xmlFree(content) }
            return .text(String(cString: content))
        default:
            return nil
        }
    }

    /// strip, then mark_block_breaks, as htmltext.py does them.
    private static func prepare(_ root: HTMLNode, strip: Set<String>) -> HTMLNode {
        breaks(joiningNewlines(stripped(root, strip), insidePre: false), isRoot: true).first!
    }

    /// Removed with everything inside -- but the text that follows stays,
    /// because it belongs to the parent, not to the removed element.
    private static func stripped(_ node: HTMLNode, _ names: Set<String>) -> HTMLNode {
        guard case .element(let name, let attributes, let children) = node else { return node }
        return .element(name: name, attributes: attributes, children: children
            .filter { $0.name.map { !names.contains($0) } ?? true }
            .map { stripped($0, names) })
    }

    /// A newline in the source is layout, not a paragraph: joined into a space
    /// everywhere except inside `pre`.
    private static func joiningNewlines(_ node: HTMLNode, insidePre: Bool) -> HTMLNode {
        switch node {
        case .text(let text):
            return .text(insidePre ? text : text.replacingOccurrences(of: "\n", with: " "))
        case .element(let name, let attributes, let children):
            let inPre = insidePre || name == "pre"
            return .element(name: name, attributes: attributes,
                            children: children.map { joiningNewlines($0, insidePre: inPre) })
        }
    }

    /// A paragraph element gets a blank line on both sides, a line element a
    /// newline after it. The root's own outside is not part of its text.
    private static func breaks(_ node: HTMLNode, isRoot: Bool = false) -> [HTMLNode] {
        guard case .element(let name, let attributes, let children) = node else { return [node] }
        let inner = HTMLNode.element(name: name, attributes: attributes, children: children.flatMap { breaks($0) })
        if isRoot { return [inner] }
        if paragraphTags.contains(name) { return [.text("\n\n"), inner, .text("\n\n")] }
        if lineTags.contains(name) { return [inner, .text("\n")] }
        return [inner]
    }
}
