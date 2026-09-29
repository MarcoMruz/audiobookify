import XCTest
@testable import AudiobookifyKit

final class ChunkingTests: XCTestCase {
    private func chunks(_ value: JSONValue?) -> [Chunk] {
        (value?.array ?? []).compactMap(\.object).map {
            Chunk(text: $0["text"]!.string!, endsSentence: $0["ends_sentence"]!.bool!,
                  endsParagraph: $0["ends_paragraph"]!.bool!)
        }
    }

    func testSentencesSplitAsPythonSplitsThem() {
        for (i, c) in Parity.cases("split_sentences").enumerated() {
            let language = c.args.count > 1 ? c.args[1].string! : c.kwargs["language"]?.string ?? "en"
            XCTAssertEqual(Chunking.splitSentences(c.args[0].string!, language: language), c.out?.strings, "case \(i)")
        }
    }

    func testChunksMatchPython() {
        for (i, c) in Parity.cases("chunk_text").enumerated() {
            let got = Chunking.chunkText(
                c.args[0].string!,
                maxCharacters: c.kwargs["max_characters"]?.int ?? (c.args.count > 1 ? c.args[1].int! : 400),
                language: c.kwargs["language"]?.string ?? (c.args.count > 2 ? c.args[2].string! : "en"),
                maxSentence: c.kwargs["max_sentence"]?.int ?? 1000)
            XCTAssertEqual(got, chunks(c.out), "case \(i)")
        }
    }

    func testEveryBookChunksAsPythonChunkedIt() {
        for name in ["slovak-epub", "alice-epub", "slovak-notes-md", "ukazka-md", "slovak-classic-pdf"] {
            let book = Parity.book(name)
            for chapter in book.chapters {
                let got = Chunking.chunkText(chapter.text, language: book.language)
                XCTAssertEqual(got.map(\.text), chapter.chunks.map(\.text), "\(name)/\(chapter.title)")
                XCTAssertEqual(got.map(\.endsParagraph), chapter.chunks.map(\.ends_paragraph), name)
            }
        }
    }

    func testAWholeLongBookChunksQuickly() {
        let alice = Parity.book("alice-epub").chapters.map(\.text).joined(separator: "\n\n")
        let book = String(repeating: alice + "\n\n", count: 4)   // ≈ 570 000 characters
        measure { _ = Chunking.chunkText(book, language: "en") }
        let started = Date()
        _ = Chunking.chunkText(book, language: "en")
        XCTAssertLessThan(Date().timeIntervalSince(started), 5, "chunking must not be quadratic")
    }
}
