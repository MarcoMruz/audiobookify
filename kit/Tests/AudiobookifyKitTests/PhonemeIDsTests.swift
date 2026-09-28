import XCTest
@testable import AudiobookifyKit

final class PhonemeIDsTests: XCTestCase {
    private func config(_ name: String) throws -> VoiceConfig {
        try VoiceConfig.load(VoiceReference.voicesDirectory.appendingPathComponent("\(name).onnx.json"))
    }

    func testTheVoiceConfigIsRead() throws {
        let sk = try config("sk_SK-lili-medium")
        XCTAssertEqual(sk.sampleRate, 22050)
        XCTAssertEqual(sk.espeakVoice, "sk")
        XCTAssertEqual(sk.noiseScale, 0.667, accuracy: 0.0001)
        XCTAssertEqual(sk.noiseW, 0.8, accuracy: 0.0001)
        XCTAssertEqual(sk.phonemeIDMap["^"], [1])
    }

    func testIdsMatchPythonForEverySentence() throws {
        for (name, voice) in VoiceReference.load().voices {
            let map = try config(name).phonemeIDMap
            for c in voice.cases {
                XCTAssertEqual(c.phonemes.map { PhonemeIDs.ids(for: $0, map: map) }, c.ids,
                               "\(name)/\(c.name)")
            }
        }
    }

    func testUnknownPhonemeIsSkipped() {
        let map = ["^": [1], "$": [2], "_": [0], "a": [14]]
        XCTAssertEqual(PhonemeIDs.ids(for: ["a", "🙂", "a"], map: map), [1, 0, 14, 0, 14, 0, 2])
    }
}
