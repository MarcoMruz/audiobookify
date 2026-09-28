import XCTest
@testable import AudiobookifyKit

final class SpeakerTests: XCTestCase {
    private func speaker(_ name: String) async throws -> Speaker {
        let phonemizer = try Phonemizer(dataDirectory: Phonemizer.bundledData)
        return try await Speaker(
            modelURL: VoiceReference.voicesDirectory.appendingPathComponent("\(name).onnx"),
            phonemizer: phonemizer)
    }

    func testASlovakSentenceIsSpokenAtAboutPipersLength() async throws {
        let reference = VoiceReference.load().voices["sk_SK-lili-medium"]!.cases
            .first { $0.name == "diacritics" }!
        let s = try await speaker("sk_SK-lili-medium")
        let audio = try await s.say(reference.text)

        let expected = Double(reference.samples.reduce(0, +))
        // Piper adds random noise to durations, so this is a loose check that
        // the model is being fed the right thing, not an exact match.
        XCTAssertEqual(Double(audio.count), expected, accuracy: expected * 0.15)
        XCTAssertGreaterThan(audio.map(abs).max() ?? 0, 0.5, "peak-normalised speech")
        XCTAssertLessThanOrEqual(audio.map(abs).max() ?? 0, 1.0)
    }

    func testSlowerReadingIsLonger() async throws {
        let s = try await speaker("sk_SK-lili-medium")
        let normal = try await s.say("Starý mlyn pri rieke už dávno nemlel.", lengthScale: 1.0)
        let slower = try await s.say("Starý mlyn pri rieke už dávno nemlel.", lengthScale: 1.3)
        XCTAssertGreaterThan(slower.count, normal.count)
    }

    func testUnspeakableTextGivesSilenceNotACrash() async throws {
        let s = try await speaker("sk_SK-lili-medium")
        let blank = try await s.say("   ")
        XCTAssertEqual(blank.count, 0)
        let emojiOnly = try await s.say("🙂")
        XCTAssertLessThanOrEqual(emojiOnly.map(abs).max() ?? 0, 1.0)
    }

    func testEnglishSpeaksToo() async throws {
        let s = try await speaker("en_US-lessac-medium")
        XCTAssertEqual(s.sampleRate, 22050)
        let audio = try await s.say("The rain fell.")
        XCTAssertGreaterThan(audio.count, 5000)
    }
}
