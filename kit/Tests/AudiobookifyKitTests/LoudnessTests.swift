import AVFoundation
import XCTest
@testable import AudiobookifyKit

func readSamples(_ url: URL) throws -> [Float] {
    let audio = try AVAudioFile(forReading: url)
    let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(audio.length))!
    try audio.read(into: buffer)
    return Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
}

final class LoudnessTests: XCTestCase {
    private func samples(_ file: String) throws -> [Float] { try readSamples(AudioReference.signal(file)) }

    func testMeasuresAsFfmpegDoes() throws {
        for c in AudioReference.load().loudness {
            var meter = LoudnessMeter(sampleRate: 22050)
            // Uneven pieces, as synthesis delivers them.
            let all = try samples(c.file)
            stride(from: 0, to: all.count, by: 7919).forEach { meter.add(Array(all[$0..<min($0 + 7919, all.count)])) }
            let m = meter.measurement
            if c.integrated <= -70 { XCTAssertLessThanOrEqual(m.integrated, -70, c.file) }
            else { XCTAssertEqual(m.integrated, c.integrated, accuracy: 0.1, c.file) }
            if c.file == "signals/quarter-rate.wav" {
                // ffmpeg resamples to 192 kHz for true peak and rings on this tone (-5.4);
                // the sine's real crest is 0.5, -6.02 dB.
                XCTAssertEqual(m.truePeakDB, 20 * log10(0.5), accuracy: 0.3, c.file)
            } else if let peak = c.truePeak { XCTAssertEqual(m.truePeakDB, peak, accuracy: 0.3, c.file) }
            else { XCTAssertEqual(m.truePeakDB, -.infinity, c.file) }
        }
    }

    func testCombinedMeasurementIsTheWholeStream() throws {
        let all = try samples("signals/voice-sk.wav")
        let half = all.count / 2
        var a = LoudnessMeter(sampleRate: 22050), b = LoudnessMeter(sampleRate: 22050), whole = LoudnessMeter(sampleRate: 22050)
        a.add(Array(all[..<half])); b.add(Array(all[half...])); whole.add(all)
        // Up to three blocks spanning the seam are lost; on a 12 s clip that is ~0.15 LU, on a book nothing.
        XCTAssertEqual(a.measurement.combined(with: b.measurement).integrated, whole.measurement.integrated, accuracy: 0.2)
        XCTAssertEqual(a.measurement.combined(with: b.measurement).truePeak,
                       max(a.measurement.truePeak, b.measurement.truePeak))
    }

    func testGainReachesTheTargetUnderTheCeiling() throws {
        var meter = LoudnessMeter(sampleRate: 22050)
        meter.add(try samples("signals/voice-sk.wav"))
        let m = meter.measurement
        let gainDB = 20 * log10(Double(Loudness.gain(for: m)))
        XCTAssertLessThanOrEqual(m.truePeakDB + gainDB, -3.0 + 1e-4)
        XCTAssertLessThanOrEqual(m.integrated + gainDB, -18.0 + 1e-4)
        XCTAssertTrue(abs(m.integrated + gainDB + 18) < 0.01 || abs(m.truePeakDB + gainDB + 3) < 0.01)
    }

    func testQuietSpeechIsRaised() throws {
        var meter = LoudnessMeter(sampleRate: 22050)
        meter.add(try samples("signals/voice-sk.wav").map { $0 * 0.1 })
        let m = meter.measurement
        XCTAssertEqual(m.integrated + 20 * log10(Double(Loudness.gain(for: m))), -18, accuracy: 0.01)
    }

    func testSilenceGetsNoGain() {
        var meter = LoudnessMeter(sampleRate: 22050)
        meter.add([Float](repeating: 0, count: 44100))
        XCTAssertEqual(Loudness.gain(for: meter.measurement), 1)
        XCTAssertEqual(Loudness.gain(for: .empty), 1)
    }
}
