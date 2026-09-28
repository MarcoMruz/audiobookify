import AudiobookifyKit
import AVFoundation
import Darwin
import Observation

struct ProbeResult {
    let loadSeconds, audioSeconds, synthSeconds, peakMemoryMB: Double
    var realtimeFactor: Double { synthSeconds > 0 ? audioSeconds / synthSeconds : 0 }
}

@MainActor @Observable
final class ProbeModel {
    var result: ProbeResult?
    var status = "Ready"
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()

    /// A real paragraph from the sample book: long enough to time honestly.
    static let text = """
    Ráno sme vyrazili skoro, ešte pred svitaním. Cesta viedla popri rieke a vzduch \
    bol chladný. Na kopcoch ležala hmla, ktorá sa pomaly dvíhala nad lesom. Zastavili \
    sme sa v malej dedine, kde nás privítali veľmi srdečne. Ľudia tam hovorili pomaly \
    a s úsmevom. Kúpili sme si chlieb a syr na trhu.
    """

    func measure() async {
        status = "Loading the voice"
        do {
            let started = Date()
            let model = Bundle.main.url(forResource: "sk_SK-lili-medium", withExtension: "onnx")!
            let speaker = try await Speaker(modelURL: model, phonemizer: try Phonemizer.shared())
            let loaded = Date().timeIntervalSince(started)

            status = "Speaking"
            let synthStart = Date()
            let samples = try await speaker.say(Self.text)
            let synth = Date().timeIntervalSince(synthStart)

            result = ProbeResult(loadSeconds: loaded,
                                 audioSeconds: Double(samples.count) / Double(speaker.sampleRate),
                                 synthSeconds: synth, peakMemoryMB: Self.footprintMB())
            status = "Done"
            try play(samples, rate: speaker.sampleRate)
        } catch {
            status = "Failed: \(error)"
        }
    }

    private func play(_ samples: [Float], rate: Int) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: Double(rate), channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        buffer.frameLength = buffer.frameCapacity
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        try AVAudioSession.sharedInstance().setCategory(.playback)
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        try engine.start()
        node.scheduleBuffer(buffer)
        node.play()
    }

    /// The most memory the app has used so far, as iOS counts it against the
    /// app's limit. The peak, not the current figure: inference buffers are
    /// freed before a later reading would see them.
    private static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Double(info.ledger_phys_footprint_peak) / 1_048_576 : 0
    }
}
