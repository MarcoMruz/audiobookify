import Foundation

/// What a loudness meter saw: enough to gate, combine and pick a gain.
public struct LoudnessMeasurement: Equatable, Sendable {
    /// Mean square of each 400 ms block (after K-weighting), one per 100 ms.
    public var blockPowers: [Double]
    /// Largest absolute value between samples, from 4x oversampling.
    public var truePeak: Float

    public static let empty = LoudnessMeasurement(blockPowers: [], truePeak: 0)

    /// BS.1770-4 integrated loudness in LUFS; minus infinity when nothing passes the gates.
    public var integrated: Double {
        let audible = blockPowers.filter { Self.lufs($0) > -70 }
        guard !audible.isEmpty else { return -.infinity }
        let threshold = Self.lufs(audible.reduce(0, +) / Double(audible.count)) - 10
        let gated = audible.filter { Self.lufs($0) > threshold }
        guard !gated.isEmpty else { return -.infinity }
        return Self.lufs(gated.reduce(0, +) / Double(gated.count))
    }

    public var truePeakDB: Double { truePeak > 0 ? 20 * log10(Double(truePeak)) : -.infinity }

    /// The measurement of this stream followed by another, as one.
    public func combined(with other: LoudnessMeasurement) -> LoudnessMeasurement {
        LoudnessMeasurement(blockPowers: blockPowers + other.blockPowers, truePeak: max(truePeak, other.truePeak))
    }

    static func lufs(_ power: Double) -> Double { power > 0 ? -0.691 + 10 * log10(power) : -.infinity }
}

/// The one gain that replaces the Mac's `loudnorm`.
public enum Loudness {
    public static let targetLUFS = -18.0
    public static let truePeakCeilingDB = -3.0

    /// Linear gain toward the target, capped so the true peak stays under the ceiling.
    public static func gain(for measurement: LoudnessMeasurement) -> Float {
        let integrated = measurement.integrated
        guard integrated.isFinite else { return 1 }
        let db = min(targetLUFS - integrated, truePeakCeilingDB - measurement.truePeakDB)
        return Float(pow(10, db / 20))
    }
}

/// A streaming BS.1770-4 meter: K-weighting, 400 ms blocks every 100 ms, true peak.
public struct LoudnessMeter {
    private var shelf: Biquad
    private var highPass: Biquad
    private let stepLength: Int
    private var stepEnergy = 0.0
    private var stepFill = 0
    private var recentSteps: [Double] = []
    private var blockPowers: [Double] = []
    private var peak = TruePeak()

    public init(sampleRate: Int) {
        let fs = Double(sampleRate)
        shelf = .shelf(sampleRate: fs)
        highPass = .highPass(sampleRate: fs)
        stepLength = sampleRate / 10
    }

    public mutating func add(_ samples: [Float]) {
        peak.add(samples)
        // A hot per-sample path over millions of samples: a plain loop, no allocations.
        for sample in samples {
            let weighted = highPass.process(shelf.process(Double(sample)))
            stepEnergy += weighted * weighted
            stepFill += 1
            if stepFill == stepLength { closeStep() }
        }
    }

    public var measurement: LoudnessMeasurement {
        LoudnessMeasurement(blockPowers: blockPowers, truePeak: peak.value)
    }

    private mutating func closeStep() {
        recentSteps = Array((recentSteps + [stepEnergy]).suffix(4))
        stepEnergy = 0
        stepFill = 0
        if recentSteps.count == 4 {
            blockPowers.append(recentSteps.reduce(0, +) / Double(4 * stepLength))
        }
    }
}

/// One second-order section, direct form I, with its state.
struct Biquad {
    let b0, b1, b2, a1, a2: Double
    private var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

    init(b0: Double, b1: Double, b2: Double, a1: Double, a2: Double) {
        (self.b0, self.b1, self.b2, self.a1, self.a2) = (b0, b1, b2, a1, a2)
    }

    mutating func process(_ x: Double) -> Double {
        let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        (x2, x1, y2, y1) = (x1, x, y1, y)
        return y
    }

    /// The BS.1770 head-response shelf, derived for any rate as libebur128 does.
    static func shelf(sampleRate fs: Double) -> Biquad {
        let f0 = 1681.974450955533, gain = 3.999843853973347, q = 0.7071752369554196
        let k = tan(Double.pi * f0 / fs)
        let vh = pow(10, gain / 20), vb = pow(vh, 0.4996667741545416)
        let a0 = 1 + k / q + k * k
        return Biquad(b0: (vh + vb * k / q + k * k) / a0, b1: 2 * (k * k - vh) / a0,
                      b2: (vh - vb * k / q + k * k) / a0, a1: 2 * (k * k - 1) / a0, a2: (1 - k / q + k * k) / a0)
    }

    /// The BS.1770 RLB high-pass.
    static func highPass(sampleRate fs: Double) -> Biquad {
        let f0 = 38.13547087602444, q = 0.5003270373238773
        let k = tan(Double.pi * f0 / fs)
        let a0 = 1 + k / q + k * k
        return Biquad(b0: 1, b1: -2, b2: 1, a1: 2 * (k * k - 1) / a0, a2: (1 - k / q + k * k) / a0)
    }
}

/// Peak between samples, from 4x oversampling through a windowed-sinc filter.
struct TruePeak {
    static let factor = 4
    static let tapsPerPhase = 12
    /// phases[p][k] weighs the k-th most recent sample for output phase p.
    static let phases: [[Double]] = {
        let length = factor * tapsPerPhase
        let centre = Double(length - 1) / 2
        let beta = 8.0
        let taps = (0..<length).map { n -> Double in
            let t = (Double(n) - centre) / Double(factor)
            let sinc = t == 0 ? 1 : sin(Double.pi * t) / (Double.pi * t)
            let r = 2 * Double(n) / Double(length - 1) - 1
            return sinc * besselI0(beta * (1 - r * r).squareRoot()) / besselI0(beta)
        }
        return (0..<factor).map { p in (0..<tapsPerPhase).map { taps[$0 * factor + p] } }
    }()

    private var history = [Double](repeating: 0, count: tapsPerPhase)
    private var position = 0
    private(set) var value: Float = 0

    mutating func add(_ samples: [Float]) {
        let phases = Self.phases, taps = Self.tapsPerPhase
        var peak = Double(value)
        // A hot per-sample path (4 x 12 multiplies per sample): a plain loop over a ring buffer.
        for sample in samples {
            let x = Double(sample)
            peak = max(peak, abs(x))
            history[position] = x
            for phase in phases {
                var sum = 0.0
                for k in 0..<taps { sum += phase[k] * history[(position - k + taps) % taps] }
                peak = max(peak, abs(sum))
            }
            position = (position + 1) % taps
        }
        value = Float(peak)
    }

    private static func besselI0(_ x: Double) -> Double {
        (1..<25).reduce((sum: 1.0, term: 1.0)) { acc, k in
            let term = acc.term * (x / 2 / Double(k)) * (x / 2 / Double(k))
            return (acc.sum + term, term)
        }.sum
    }
}
