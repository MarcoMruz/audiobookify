import Foundation

/// One chapter's samples on disk, as they are made, measured on the way in.
///
/// A one-hour chapter is 79 million samples; kept in memory that is over
/// 300 MB, which a phone will not allow. On disk it costs nothing but space.
public final class PCMSpool {
    public let url: URL
    public let sampleRate: Int
    public private(set) var sampleCount = 0
    private var writer: FileHandle?
    private var meter: LoudnessMeter
    private static let silencePiece = 65_536

    public init(url: URL, sampleRate: Int) throws {
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
        }
        self.url = url
        self.sampleRate = sampleRate
        writer = try FileHandle(forWritingTo: url)
        meter = LoudnessMeter(sampleRate: sampleRate)
    }

    public var seconds: Double { Double(sampleCount) / Double(sampleRate) }
    public var loudness: LoudnessMeasurement { meter.measurement }

    public func append(_ samples: [Float]) throws {
        guard let writer else { throw CocoaError(.fileWriteUnknown) }
        try writer.write(contentsOf: samples.withUnsafeBufferPointer { Data(buffer: $0) })
        meter.add(samples)
        sampleCount += samples.count
    }

    /// Written in pieces, so a long pause never needs much memory.
    public func appendSilence(_ count: Int) throws {
        try stride(from: 0, to: count, by: Self.silencePiece).forEach {
            try append([Float](repeating: 0, count: min(Self.silencePiece, count - $0)))
        }
    }

    public func finish() throws {
        try writer?.close()
        writer = nil
    }

    /// The samples back, in order, `size` at a time. Only after `finish()`.
    public func blocks(of size: Int) throws -> AnySequence<[Float]> {
        let reader = try FileHandle(forReadingFrom: url)
        let bytes = size * MemoryLayout<Float>.size
        return AnySequence {
            AnyIterator {
                guard let data = try? reader.read(upToCount: bytes), !data.isEmpty else {
                    try? reader.close()
                    return nil
                }
                return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
            }
        }
    }

    public func remove() {
        try? writer?.close()
        writer = nil
        try? FileManager.default.removeItem(at: url)
    }
}
