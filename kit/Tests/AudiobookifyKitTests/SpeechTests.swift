import XCTest
@testable import AudiobookifyKit

final class SpeechTests: XCTestCase {
    func testEveryRecordedTextIsSpokenAsPythonSpeaksIt() {
        for (i, c) in Parity.cases("speak").enumerated() {
            let language = c.args.count > 1 ? c.args[1].string! : c.kwargs["language"]?.string ?? "en"
            XCTAssertEqual(Speech.speak(c.args[0].string!, language: language), c.out?.string, "case \(i)")
        }
    }

    func testEveryChunkOfEveryBookIsSpokenAsPythonSpeaksIt() {
        for name in ["slovak-epub", "alice-epub", "slovak-notes-md", "ukazka-md", "slovak-classic-pdf"] {
            let book = Parity.book(name)
            for chapter in book.chapters {
                for chunk in chapter.chunks {
                    let text = chunk.text.replacingOccurrences(of: "\n", with: " ")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    XCTAssertEqual(Speech.speak(text, language: book.language), chunk.spoken, name)
                }
            }
        }
    }
}
