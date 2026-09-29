import Foundation

/// Text in, samples out: phonemes, then ids, then the model, for each sentence.
public final class Speaker {
    public let sampleRate: Int
    private let model: PiperModel
    private let config: VoiceConfig
    private let phonemizer: Phonemizer

    public init(modelURL: URL, phonemizer: Phonemizer, threads: Int = 2) async throws {
        config = try VoiceConfig.load(URL(fileURLWithPath: modelURL.path + ".json"))
        model = try PiperModel(modelURL: modelURL, config: config, threads: threads)
        sampleRate = config.sampleRate
        self.phonemizer = phonemizer
    }

    public func say(_ text: String, lengthScale: Float = 1.0) async throws -> [Float] {
        let sentences = try await phonemizer.phonemize(text, voice: config.espeakVoice)
        return try sentences.filter { !$0.isEmpty }.flatMap { phonemes in
            let raw = try model.samples(ids: PhonemeIDs.ids(for: phonemes, map: config.phonemeIDMap),
                                        lengthScale: lengthScale)
            return Self.normalised(raw)
        }
    }

    /// As Piper does with normalize_audio: scale to the loudest sample, silence
    /// if there is nothing there, then clip.
    static func normalised(_ samples: [Float]) -> [Float] {
        let peak = samples.map(abs).max() ?? 0
        guard peak >= 1e-8 else { return [Float](repeating: 0, count: samples.count) }
        return samples.map { min(max($0 / peak, -1), 1) }
    }
}

extension Speaker: Narrator {}
