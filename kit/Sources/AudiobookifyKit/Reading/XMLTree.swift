import Foundation
import libxml2

/// A well-formed XML document -- an EPUB's container, package and NCX files --
/// as elements with their namespace, attributes and text.
struct XMLElement {
    let namespace: String?
    let name: String
    let attributes: [String: String]
    /// The text before the first child element, as lxml's `.text`.
    let text: String?
    let children: [XMLElement]

    subscript(attribute: String) -> String? { attributes[attribute] }

    /// `.iterfind(".//ns:name")`: every descendant, in document order.
    func descendants(_ namespace: String, _ name: String) -> [XMLElement] {
        children.flatMap { ($0.namespace == namespace && $0.name == name ? [$0] : [])
            + $0.descendants(namespace, name) }
    }

    func first(_ namespace: String, _ name: String) -> XMLElement? {
        descendants(namespace, name).first
    }

    func children(_ namespace: String, _ name: String) -> [XMLElement] {
        children.filter { $0.namespace == namespace && $0.name == name }
    }

    static func parse(_ data: Data) throws -> XMLElement {
        let doc: xmlDocPtr? = data.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return nil }
            return xmlReadMemory(base.assumingMemoryBound(to: CChar.self), Int32(bytes.count), nil, nil,
                                 Int32(XML_PARSE_NONET.rawValue | XML_PARSE_NOERROR.rawValue
                                       | XML_PARSE_NOWARNING.rawValue))
        }
        guard let doc else { throw ReadingError.unreadableFile }
        defer { xmlFreeDoc(doc) }
        guard let root = xmlDocGetRootElement(doc) else { throw ReadingError.unreadableFile }
        return convert(root)
    }

    private static func convert(_ node: xmlNodePtr) -> XMLElement {
        var attributes: [String: String] = [:]
        var attribute = node.pointee.properties
        while let current = attribute {
            if let value = xmlNodeGetContent(current.pointee.children.map { UnsafeMutablePointer($0) }) {
                attributes[String(cString: current.pointee.name)] = String(cString: value)
                xmlFree(value)
            } else {
                attributes[String(cString: current.pointee.name)] = ""
            }
            attribute = current.pointee.next
        }
        var children: [XMLElement] = []
        var leading = ""
        var seenElement = false
        var child = node.pointee.children
        while let current = child {
            if current.pointee.type == XML_ELEMENT_NODE {
                children.append(convert(current))
                seenElement = true
            } else if !seenElement,
                      current.pointee.type == XML_TEXT_NODE || current.pointee.type == XML_CDATA_SECTION_NODE,
                      let content = xmlNodeGetContent(current) {
                leading += String(cString: content)
                xmlFree(content)
            }
            child = current.pointee.next
        }
        return XMLElement(
            namespace: node.pointee.ns.flatMap { $0.pointee.href }.map { String(cString: $0) },
            name: String(cString: node.pointee.name), attributes: attributes,
            text: leading.isEmpty && !seenElement && node.pointee.children == nil ? nil : leading,
            children: children)
    }
}
