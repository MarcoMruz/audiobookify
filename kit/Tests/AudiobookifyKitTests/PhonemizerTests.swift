import XCTest
@testable import AudiobookifyKit

final class PhonemizerTests: XCTestCase {
    private func makePhonemizer() throws -> Phonemizer {
        try Phonemizer.shared()
    }

    /// espeak-ng's state belongs to the whole app: initialising it a second
    /// time frees the tables the first is still reading.
    func testThereIsOnePhonemizerForTheWholeApp() async throws {
        let first = try Phonemizer.shared()
        let second = try Phonemizer.shared()
        XCTAssertTrue(first === second)
        let reference = VoiceReference.load().voices["sk_SK-lili-medium"]!.cases[0]
        let got = try await first.phonemize(reference.text, voice: "sk")
        XCTAssertEqual(got, reference.phonemes)
    }

    func testEverySentenceMatchesPython() async throws {
        let phonemizer = try makePhonemizer()
        for (_, voice) in VoiceReference.load().voices {
            for c in voice.cases {
                let got = try await phonemizer.phonemize(c.text, voice: voice.espeakVoice)
                XCTAssertEqual(got, c.phonemes, "\(voice.espeakVoice)/\(c.name)")
            }
        }
    }

    func testAlternatingVoicesMatchPython() async throws {
        let phonemizer = try makePhonemizer()
        let ref = VoiceReference.load()
        let sk = ref.voices["sk_SK-lili-medium"]!, en = ref.voices["en_US-lessac-medium"]!
        for (a, b) in zip(sk.cases, en.cases) {
            let gotSk = try await phonemizer.phonemize(a.text, voice: sk.espeakVoice)
            let gotEn = try await phonemizer.phonemize(b.text, voice: en.espeakVoice)
            XCTAssertEqual(gotSk, a.phonemes, "sk/\(a.name) after English")
            XCTAssertEqual(gotEn, b.phonemes, "en/\(b.name) after Slovak")
        }
    }

    func testEmptyTextHasNoPhonemes() async throws {
        let phonemizer = try makePhonemizer()
        let empty = try await phonemizer.phonemize("", voice: "sk")
        let spaces = try await phonemizer.phonemize("   \n ", voice: "sk")
        XCTAssertEqual(empty, [])
        XCTAssertEqual(spaces, [])
    }

    func testAnUnknownVoiceIsAPlainError() async throws {
        let phonemizer = try makePhonemizer()
        do {
            _ = try await phonemizer.phonemize("x", voice: "no-such-voice")
            XCTFail("expected an error")
        } catch PhonemizerError.voiceNotFound(let name) {
            XCTAssertEqual(name, "no-such-voice")
        }
    }
}
