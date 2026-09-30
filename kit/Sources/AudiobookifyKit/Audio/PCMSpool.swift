import Foundation

/// One chapter's samples on disk, as they are made, measured on the way in.
///
/// A one-hour chapter is 79 million samples; kept in memory that is over
/// 300 MB, which a phone will not allow. On disk it is 16-bit, as the Mac's
/// working WAVs are: 159 MB an hour.
public final class PCMSpool {
    public let url: URL
    public let sampleRate: Int
    public private(set) var sampleCount = 0
    /// Set when reading back failed part-way, so a shortened chapter is never published.
    public private(set) var readFailed = false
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

    /// A spool from an earlier run, cut back to the last checkpoint and measured again:
    /// anything written after the checkpoint was never recorded as done.
    public static func reopen(url: URL, sampleRate: Int, keeping samples: Int) throws -> PCMSpool {
        let bytes = samples * MemoryLayout<Int16>.size
        let size = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        guard samples >= 0, size >= bytes else { throw CocoaError(.fileReadCorruptFile) }
        let handle = try FileHandle(forUpdating: url)
        try handle.truncate(atOffset: UInt64(bytes))
        try handle.close()
        let spool = try PCMSpool(existing: url, sampleRate: sampleRate)
        spool.blocks(of: 65_536).forEach { block in
            spool.meter.add(block)
            spool.sampleCount += block.count
        }
        let writer = try FileHandle(forWritingTo: url)
        try writer.seekToEnd()
        spool.writer = writer
        return spool
    }

    /// Opens a file without emptying it, for `reopen`.
    private init(existing url: URL, sampleRate: Int) throws {
        self.url = url
        self.sampleRate = sampleRate
        meter = LoudnessMeter(sampleRate: sampleRate)
    }

    public var seconds: Double { Double(sampleCount) / Double(sampleRate) }
    public var loudness: LoudnessMeasurement { meter.measurement }

    public func append(_ samples: [Float]) throws {
        guard let writer else { throw CocoaError(.fileWriteUnknown) }
        // Clamped, then truncated toward zero, as numpy's astype(int16) does in write_wav.
        let pcm = samples.map { Int16(min(max($0, -1), 1) * 32767) }
        try writer.write(contentsOf: pcm.withUnsafeBufferPointer { Data(buffer: $0) })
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
    /// The file is opened on the first read, so a book of many chapters never
    /// holds more than one open at a time.
    public func blocks(of size: Int) -> AnySequence<[Float]> {
        let bytes = size * MemoryLayout<Int16>.size
        return AnySequence { [self] () -> AnyIterator<[Float]> in
            var reader: FileHandle?
            var done = false
            return AnyIterator { () -> [Float]? in
                guard !done else { return nil }
                do {
                    if reader == nil { reader = try FileHandle(forReadingFrom: self.url) }
                    if let data = try reader?.read(upToCount: bytes), !data.isEmpty {
                        return data.withUnsafeBytes { $0.bindMemory(to: Int16.self).map { Float($0) / 32767 } }
                    }
                } catch {
                    self.readFailed = true
                }
                done = true
                try? reader?.close()
                return nil
            }
        }
    }

    public func remove() {
        try? writer?.close()
        writer = nil
        try? FileManager.default.removeItem(at: url)
    }
}
