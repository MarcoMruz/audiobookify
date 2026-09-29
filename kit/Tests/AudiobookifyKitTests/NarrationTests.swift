import XCTest
@testable import AudiobookifyKit

final class NarrationTests: XCTestCase {
    let ref = AudioReference.load()

    func testSpeedPresetsMatchTheMac() {
        for (name, scale) in ref.speed {
            XCTAssertEqual(SpeedPreset.resolve(name).lengthScale, Float(scale), name)
        }
    }

    func testPausesMatchTheMac() {
        for c in ref.pauses {
            let chunk = Chunk(text: c.text, endsSentence: c.endsSentence, endsParagraph: c.endsParagraph)
            XCTAssertEqual(Narration.pauseAfter(chunk, isTitle: c.isTitle), c.seconds, c.text)
        }
    }

    func testSilenceLengthsMatchTheMac() {
        for (seconds, samples) in ref.silenceSamples {
            XCTAssertEqual(Narration.silence(seconds: Double(seconds)!, sampleRate: 22050), samples, seconds)
        }
    }

    func testTheTitleIsSpokenAsOneSentence() {
        for c in ref.titleChunks {
            let chunk = Narration.titleChunk(c.title)
            XCTAssertEqual(chunk.text, c.text, c.title)
            XCTAssertTrue(chunk.endsSentence)
            XCTAssertFalse(chunk.endsParagraph)
        }
    }
}
