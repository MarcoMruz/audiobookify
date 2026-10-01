import Foundation
import XCTest
@testable import AudiobookifyKit

/// Recorded calls to the Python reading pipeline (fixtures/reading).
enum JSONValue: Decodable, Equatable {
    case string(String), number(Double), bool(Bool), array([JSONValue]), object([String: JSONValue]), null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    var string: String? { if case .string(let s) = self { s } else { nil } }
    var bool: Bool? { if case .bool(let b) = self { b } else { nil } }
    var int: Int? { if case .number(let n) = self { Int(n) } else { nil } }
    var number: Double? { if case .number(let n) = self { n } else { nil } }
    var array: [JSONValue]? { if case .array(let a) = self { a } else { nil } }
    var object: [String: JSONValue]? { if case .object(let o) = self { o } else { nil } }
    var strings: [String]? { array?.compactMap(\.string) }
}

enum Parity {
    struct Case: Decodable {
        let args: [JSONValue]
        let kwargs: [String: JSONValue]
        let out: JSONValue?
        let raises: String?
    }

    struct BookFixture: Decodable {
        struct Chunk: Decodable { let text: String; let ends_sentence, ends_paragraph: Bool; let spoken: String }
        struct Chapter: Decodable { let title, text: String; let chunks: [Chunk] }
        let source, title, author, language: String
        let genre: String?
        let chapters: [Chapter]
        let pages: [String]?
    }

    static let root = VoiceReference.root.appendingPathComponent("fixtures/reading")
    private static let units: [String: [Case]] = {
        let data = try! Data(contentsOf: root.appendingPathComponent("units.json"))
        return try! JSONDecoder().decode([String: [Case]].self, from: data)
    }()

    static func cases(_ name: String, file: StaticString = #filePath, line: UInt = #line) -> [Case] {
        let found = units[name] ?? []
        XCTAssertFalse(found.isEmpty, "no recorded cases for \(name)", file: file, line: line)
        return found
    }

    static func book(_ name: String) -> BookFixture {
        let data = try! Data(contentsOf: root.appendingPathComponent("books/\(name).json"))
        return try! JSONDecoder().decode(BookFixture.self, from: data)
    }

    /// `Chapter` here is the kit's: the fixture's own lives inside `BookFixture`.
    static func chapters(_ value: JSONValue?) -> [Chapter] {
        (value?.array ?? []).compactMap { $0.object }.map {
            Chapter(title: $0["title"]?.string ?? "", text: $0["text"]?.string ?? "")
        }
    }
}
