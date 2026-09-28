import Foundation

/// What the real Piper voice says for each fixture sentence (fixtures/voice).
struct VoiceReference: Decodable {
    struct Case: Decodable { let name, text: String; let phonemes: [[String]]; let ids: [[Int]]; let samples: [Int] }
    struct Voice: Decodable {
        let espeakVoice: String
        let cases: [Case]
        enum CodingKeys: String, CodingKey { case espeakVoice = "espeak_voice", cases }
    }
    let voices: [String: Voice]

    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    static func load() -> VoiceReference {
        let url = root.appendingPathComponent("fixtures/voice/reference.json")
        return try! JSONDecoder().decode(VoiceReference.self, from: Data(contentsOf: url))
    }

    static var voicesDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Audiobookify/voices")
    }
}
