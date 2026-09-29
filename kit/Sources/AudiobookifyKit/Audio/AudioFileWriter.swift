import AVFoundation
import CoreMedia

/// What the reader's player shows about a file.
public struct AudioTags: Sendable {
    public var title: String
    public var album: String
    public var artist: String
    public var track: (number: Int, total: Int)?
    public var cover: Data?
    public var coverMime: String?
    /// The book's language code. Players look chapters up by the listener's
    /// languages, so an unlabelled chapter track shows no chapters at all.
    public var language: String?

    public init(title: String, album: String, artist: String, track: (number: Int, total: Int)?,
                cover: Data?, coverMime: String?, language: String? = nil) {
        (self.title, self.album, self.artist, self.track, self.cover, self.coverMime, self.language) =
            (title, album, artist, track, cover, coverMime, language)
    }
}

/// Where one chapter sits inside a joined file, in seconds.
public struct ChapterMark: Equatable, Sendable {
    public let title: String
    public let start: Double
    public let duration: Double

    public init(title: String, start: Double, duration: Double) {
        (self.title, self.start, self.duration) = (title, start, duration)
    }
}

public enum AudioWriteError: Error, Equatable { case couldNotWrite }

/// Mono AAC through AVFoundation: one chapter file, or a whole book with chapter marks.
public enum AudioFileWriter {
    public static let bitRate = 64_000
    private static let blockSize = 4096

    /// The spools are written one after another as one stream, each sample times `gain`.
    public static func write(_ spools: [PCMSpool], gain: Float, to url: URL, fileType: AVFileType,
                             tags: AudioTags, chapters: [ChapterMark]) async throws {
        guard let sampleRate = spools.first?.sampleRate else { throw AudioWriteError.couldNotWrite }
        try? FileManager.default.removeItem(at: url)
        let writer: AVAssetWriter
        do { writer = try AVAssetWriter(outputURL: url, fileType: fileType) } catch { throw AudioWriteError.couldNotWrite }
        writer.metadata = metadata(tags)

        let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: bitRate,
            AVEncoderBitRateStrategyKey: AVAudioBitRateStrategy_Constant,
        ])
        audio.expectsMediaDataInRealTime = false
        label(audio, tags.language)
        guard writer.canAdd(audio) else { throw AudioWriteError.couldNotWrite }
        writer.add(audio)

        let chapterFormat = chapters.isEmpty ? nil : try ChapterTrack.format()
        let text = chapterFormat.map(ChapterTrack.input)
        if let text {
            label(text, tags.language)
            guard writer.canAdd(text) else { throw AudioWriteError.couldNotWrite }
            writer.add(text)
            audio.addTrackAssociation(withTrackOf: text, type: AVAssetTrack.AssociationType.chapterList.rawValue)
        }

        guard writer.startWriting() else { throw AudioWriteError.couldNotWrite }
        writer.startSession(atSourceTime: .zero)

        do {
            let format = try AudioSamples.format(sampleRate: sampleRate)
            var blocks = spools.map { $0.blocks(of: blockSize).makeIterator() }.makeIterator()
            var current = blocks.next()
            var written = 0
            var titles = try chapters.map { try ChapterTrack.sample($0, format: chapterFormat!, sampleRate: sampleRate) }.makeIterator()
            var nextTitle = titles.next()

            // Both inputs are fed from one loop: AVAssetWriter interleaves tracks
            // and may hold one input back until the other catches up.
            while current != nil || nextTitle != nil {
                try Task.checkCancellation()
                var progressed = false
                if let text, let sample = nextTitle, text.isReadyForMoreMediaData {
                    guard text.append(sample) else { throw AudioWriteError.couldNotWrite }
                    nextTitle = titles.next()
                    if nextTitle == nil { text.markAsFinished() }
                    progressed = true
                }
                if current != nil, audio.isReadyForMoreMediaData {
                    if let block = current?.next() {
                        let scaled = block.map { min(max($0 * gain, -1), 1) }
                        let buffer = try AudioSamples.buffer(scaled, format: format, at: written, sampleRate: sampleRate)
                        guard audio.append(buffer) else { throw AudioWriteError.couldNotWrite }
                        written += block.count
                    } else {
                        current = blocks.next()
                        if current == nil { audio.markAsFinished() }
                    }
                    progressed = true
                }
                if !progressed { try await Task.sleep(nanoseconds: 1_000_000) }
            }
            if spools.contains(where: \.readFailed) { throw AudioWriteError.couldNotWrite }
        } catch {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: url)
            if error is CancellationError { throw error }
            throw AudioWriteError.couldNotWrite
        }

        await writer.finishWriting()
        guard writer.status == .completed else {
            try? FileManager.default.removeItem(at: url)
            throw AudioWriteError.couldNotWrite
        }
    }

    private static func label(_ input: AVAssetWriterInput, _ language: String?) {
        guard let language, let code = Locale.Language(identifier: language).languageCode else { return }
        input.extendedLanguageTag = code.identifier
        input.languageCode = code.identifier(.alpha3)
    }

    private static func metadata(_ tags: AudioTags) -> [AVMetadataItem] {
        func item(_ identifier: AVMetadataIdentifier, _ value: NSCopying & NSObjectProtocol,
                  dataType: String? = nil) -> AVMetadataItem {
            let item = AVMutableMetadataItem()
            item.identifier = identifier
            item.value = value
            if let dataType { item.dataType = dataType }
            return item
        }
        let track = tags.track.map { number, total -> AVMetadataItem in
            // iTunes 'trkn': two reserved bytes, number, total, two reserved bytes.
            let bytes: [UInt8] = [0, 0, UInt8(number >> 8 & 0xFF), UInt8(number & 0xFF),
                                  UInt8(total >> 8 & 0xFF), UInt8(total & 0xFF), 0, 0]
            return item(.iTunesMetadataTrackNumber, Data(bytes) as NSData,
                        dataType: kCMMetadataBaseDataType_RawData as String)
        }
        let cover = tags.cover.map { data in
            item(.iTunesMetadataCoverArt, data as NSData,
                 dataType: (tags.coverMime ?? "").hasSuffix("png") ? kCMMetadataBaseDataType_PNG as String
                                                                   : kCMMetadataBaseDataType_JPEG as String)
        }
        return [item(.iTunesMetadataSongName, tags.title as NSString),
                item(.iTunesMetadataAlbum, tags.album as NSString),
                item(.iTunesMetadataArtist, tags.artist as NSString),
                item(.iTunesMetadataUserGenre, "Audiobook" as NSString)]
            + [track, cover].compactMap { $0 }
    }
}

/// Float samples as CoreMedia buffers.
private enum AudioSamples {
    static func format(sampleRate: Int) throws -> CMAudioFormatDescription {
        var asbd = AudioStreamBasicDescription(
            mSampleRate: Double(sampleRate), mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 1,
            mBitsPerChannel: 32, mReserved: 0)
        var format: CMAudioFormatDescription?
        guard CMAudioFormatDescriptionCreate(allocator: nil, asbd: &asbd, layoutSize: 0, layout: nil,
                                             magicCookieSize: 0, magicCookie: nil, extensions: nil,
                                             formatDescriptionOut: &format) == noErr, let format
        else { throw AudioWriteError.couldNotWrite }
        return format
    }

    static func buffer(_ samples: [Float], format: CMAudioFormatDescription, at start: Int,
                       sampleRate: Int) throws -> CMSampleBuffer {
        let data = samples.withUnsafeBufferPointer { Data(buffer: $0) }
        let block = try CoreMediaData.blockBuffer(data)
        var buffer: CMSampleBuffer?
        guard CMAudioSampleBufferCreateReadyWithPacketDescriptions(
                allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: samples.count,
                presentationTimeStamp: CMTime(value: CMTimeValue(start), timescale: CMTimeScale(sampleRate)),
                packetDescriptions: nil, sampleBufferOut: &buffer) == noErr, let buffer
        else { throw AudioWriteError.couldNotWrite }
        return buffer
    }
}

/// A timed-text track holding one sample per chapter title, which players read as chapters.
private enum ChapterTrack {
    static func format() throws -> CMFormatDescription {
        let extensions: [CFString: Any] = [
            kCMTextFormatDescriptionExtension_DisplayFlags: 0,
            kCMTextFormatDescriptionExtension_BackgroundColor: [
                kCMTextFormatDescriptionColor_Red: 0, kCMTextFormatDescriptionColor_Green: 0,
                kCMTextFormatDescriptionColor_Blue: 0, kCMTextFormatDescriptionColor_Alpha: 255],
            kCMTextFormatDescriptionExtension_DefaultTextBox: [
                kCMTextFormatDescriptionRect_Top: 0, kCMTextFormatDescriptionRect_Left: 0,
                kCMTextFormatDescriptionRect_Bottom: 0, kCMTextFormatDescriptionRect_Right: 0],
            kCMTextFormatDescriptionExtension_DefaultStyle: [
                kCMTextFormatDescriptionStyle_StartChar: 0, kCMTextFormatDescriptionStyle_EndChar: 0,
                kCMTextFormatDescriptionStyle_Font: 1, kCMTextFormatDescriptionStyle_FontFace: 0,
                kCMTextFormatDescriptionStyle_FontSize: 12,
                kCMTextFormatDescriptionStyle_ForegroundColor: [
                    kCMTextFormatDescriptionColor_Red: 255, kCMTextFormatDescriptionColor_Green: 255,
                    kCMTextFormatDescriptionColor_Blue: 255, kCMTextFormatDescriptionColor_Alpha: 255]],
            kCMTextFormatDescriptionExtension_HorizontalJustification: 0,
            kCMTextFormatDescriptionExtension_VerticalJustification: 0,
            kCMTextFormatDescriptionExtension_FontTable: ["1": "Sans-Serif"],
        ]
        var format: CMFormatDescription?
        guard CMFormatDescriptionCreate(allocator: nil, mediaType: kCMMediaType_Text,
                                        mediaSubType: FourCharCode(kCMTextFormatType_3GText),
                                        extensions: extensions as CFDictionary,
                                        formatDescriptionOut: &format) == noErr, let format
        else { throw AudioWriteError.couldNotWrite }
        return format
    }

    static func input(_ format: CMFormatDescription) -> AVAssetWriterInput {
        let input = AVAssetWriterInput(mediaType: .text, outputSettings: nil, sourceFormatHint: format)
        input.expectsMediaDataInRealTime = false
        input.marksOutputTrackAsEnabled = false
        return input
    }

    /// A 16-bit big-endian length, then the title in UTF-8 (3GPP timed text).
    static func sample(_ mark: ChapterMark, format: CMFormatDescription, sampleRate: Int) throws -> CMSampleBuffer {
        let title = Data(mark.title.utf8)
        let data = Data([UInt8(title.count >> 8 & 0xFF), UInt8(title.count & 0xFF)]) + title
        let block = try CoreMediaData.blockBuffer(data)
        let scale = CMTimeScale(sampleRate)
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: CMTimeValue((mark.duration * Double(sampleRate)).rounded()), timescale: scale),
            presentationTimeStamp: CMTime(value: CMTimeValue((mark.start * Double(sampleRate)).rounded()), timescale: scale),
            decodeTimeStamp: .invalid)
        var size = data.count
        var buffer: CMSampleBuffer?
        guard CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: format,
                                        sampleCount: 1, sampleTimingEntryCount: 1, sampleTimingArray: &timing,
                                        sampleSizeEntryCount: 1, sampleSizeArray: &size,
                                        sampleBufferOut: &buffer) == noErr, let buffer
        else { throw AudioWriteError.couldNotWrite }
        return buffer
    }
}

private enum CoreMediaData {
    /// A block buffer owning its own copy of the bytes.
    static func blockBuffer(_ data: Data) throws -> CMBlockBuffer {
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: data.count,
                                                 blockAllocator: nil, customBlockSource: nil, offsetToData: 0,
                                                 dataLength: data.count, flags: kCMBlockBufferAssureMemoryNowFlag,
                                                 blockBufferOut: &block) == noErr, let block
        else { throw AudioWriteError.couldNotWrite }
        let status = data.withUnsafeBytes {
            CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0,
                                          dataLength: data.count)
        }
        guard status == noErr else { throw AudioWriteError.couldNotWrite }
        return block
    }
}
