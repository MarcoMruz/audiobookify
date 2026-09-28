import Foundation

/// The `.onnx.json` that sits beside every Piper voice.
struct VoiceConfig: Decodable {
    let sampleRate: Int
    let espeakVoice: String
    let noiseScale: Float
    let lengthScale: Float
    let noiseW: Float
    let phonemeIDMap: [String: [Int]]

    private struct Raw: Decodable {
        struct Audio: Decodable { let sample_rate: Int }
        struct Espeak: Decodable { let voice: String }
        struct Inference: Decodable { let noise_scale: Float; let length_scale: Float; let noise_w: Float }
        let audio: Audio; let espeak: Espeak; let inference: Inference
        let phoneme_id_map: [String: [Int]]
    }

    init(from decoder: Decoder) throws {
        let raw = try Raw(from: decoder)
        sampleRate = raw.audio.sample_rate
        espeakVoice = raw.espeak.voice
        noiseScale = raw.inference.noise_scale
        lengthScale = raw.inference.length_scale
        noiseW = raw.inference.noise_w
        phonemeIDMap = raw.phoneme_id_map
    }

    static func load(_ url: URL) throws -> VoiceConfig {
        try JSONDecoder().decode(VoiceConfig.self, from: Data(contentsOf: url))
    }
}
