import Foundation

/// What the Mac converter does with the audio-side rules (fixtures/audio).
struct AudioReference: Decodable {
    struct Pause: Decodable {
        let text: String; let endsSentence, endsParagraph, isTitle: Bool; let seconds: Double
        enum CodingKeys: String, CodingKey {
            case text, seconds, endsSentence = "ends_sentence", endsParagraph = "ends_paragraph", isTitle = "is_title"
        }
    }
    struct TitleChunk: Decodable { let title, text: String }
    struct Slug: Decodable { let `in`, out: String }
    struct ProgressCase: Decodable { let done, total: Int; let elapsed, fraction: Double; let remaining: Double? }
    struct Humanise: Decodable { let seconds: Double?; let out: String }
    struct LoudnessCase: Decodable {
        let file: String; let integrated: Double
        /// Nil for silence, whose peak is minus infinity.
        let truePeak: Double?
        enum CodingKeys: String, CodingKey { case file, integrated, truePeak = "true_peak" }
    }
    struct ManifestCase: Decodable {
        struct Chapter: Decodable { let title: String; let seconds: Double }
        let version: Int; let id, title, author, language, kind, created: String
        let chapters: [Chapter]; let totalSeconds: Double
        enum CodingKeys: String, CodingKey {
            case version, id, title, author, language, kind, created, chapters, totalSeconds = "total_seconds"
        }
    }

    let speed: [String: Double]
    let pauses: [Pause]
    let titleChunks: [TitleChunk]
    let silenceSamples: [String: Int]
    let slug: [Slug]
    let progress: [ProgressCase]
    let humanise: [Humanise]
    let loudness: [LoudnessCase]
    let manifest: ManifestCase

    enum CodingKeys: String, CodingKey {
        case speed, pauses, slug, progress, humanise, loudness, manifest
        case titleChunks = "title_chunks", silenceSamples = "silence_samples"
    }

    static let folder = VoiceReference.root.appendingPathComponent("fixtures/audio")

    static func load() -> AudioReference {
        try! JSONDecoder().decode(AudioReference.self,
                                   from: Data(contentsOf: folder.appendingPathComponent("reference.json")))
    }

    static func signal(_ file: String) -> URL { folder.appendingPathComponent(file) }
}
