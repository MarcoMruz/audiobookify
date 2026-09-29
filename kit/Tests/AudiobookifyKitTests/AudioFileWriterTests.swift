import AVFoundation
import XCTest
@testable import AudiobookifyKit

final class AudioFileWriterTests: XCTestCase {
    private func spool(seconds: Double, level: Float = 0.1) throws -> PCMSpool {
        let s = try PCMSpool(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm"),
                             sampleRate: 22050)
        let n = Int(seconds * 22050)
        try s.append((0..<n).map { level * Float(sin(2 * Double.pi * 440 * Double($0) / 22050)) })
        try s.finish()
        return s
    }
    private func out(_ ext: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + ext)
    }
    private let tags = AudioTags(title: "Povesti", album: "Povesti", artist: "Pavol Dobšinský",
                                 track: nil, cover: nil, coverMime: nil, language: "sk")

    func testChapterMarksStartWhereTheManifestSays() async throws {
        let parts = [try spool(seconds: 2.5), try spool(seconds: 1.25), try spool(seconds: 3)]
        let marks = [ChapterMark(title: "Úvod", start: 0, duration: 2.5),
                     ChapterMark(title: "Soľ nad zlato", start: 2.5, duration: 1.25),
                     ChapterMark(title: "Koniec", start: 3.75, duration: 3)]
        let url = out("m4b")
        try await AudioFileWriter.write(parts, gain: 1, to: url, fileType: .m4a, tags: tags, chapters: marks)
        let asset = AVURLAsset(url: url)
        let groups = try await asset.loadChapterMetadataGroups(bestMatchingPreferredLanguages: ["sk", "en"])
        XCTAssertEqual(groups.count, 3)
        for (group, mark) in zip(groups, marks) {
            XCTAssertEqual(group.timeRange.start.seconds, mark.start, accuracy: 0.01)
            let title = try await group.items.first { $0.commonKey == .commonKeyTitle }?.load(.stringValue)
            XCTAssertEqual(title, mark.title)
        }
        let duration = try await asset.load(.duration).seconds
        XCTAssertEqual(duration, 6.75, accuracy: 0.05)
    }

    func testAChapterFileIsMonoAACAtTheVoiceRate() async throws {
        let url = out("m4a")
        try await AudioFileWriter.write([try spool(seconds: 2)], gain: 1, to: url, fileType: .m4a,
                                        tags: AudioTags(title: "Úvod", album: "Povesti", artist: "Pavol Dobšinský",
                                                        track: (1, 12), cover: nil, coverMime: nil), chapters: [])
        let track = try await AVURLAsset(url: url).loadTracks(withMediaType: .audio)[0]
        let format = try await track.load(.formatDescriptions)[0]
        let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(format)!.pointee
        XCTAssertEqual(asbd.mFormatID, kAudioFormatMPEG4AAC)
        XCTAssertEqual(asbd.mSampleRate, 22050)
        XCTAssertEqual(asbd.mChannelsPerFrame, 1)
        let rate = try await track.load(.estimatedDataRate)
        XCTAssertEqual(Double(rate), 64_000, accuracy: 12_000)
    }

    func testTagsAreWritten() async throws {
        let url = out("m4a")
        try await AudioFileWriter.write([try spool(seconds: 1)], gain: 1, to: url, fileType: .m4a,
                                        tags: AudioTags(title: "Úvod", album: "Povesti", artist: "Pavol Dobšinský",
                                                        track: (3, 12), cover: nil, coverMime: nil), chapters: [])
        let items = try await AVURLAsset(url: url).load(.metadata)
        func value(_ key: AVMetadataKey) async throws -> String? {
            try await items.first { $0.commonKey?.rawValue == key.rawValue }?.load(.stringValue)
        }
        let title = try await value(.commonKeyTitle), album = try await value(.commonKeyAlbumName),
            artist = try await value(.commonKeyArtist)
        XCTAssertEqual(title, "Úvod"); XCTAssertEqual(album, "Povesti"); XCTAssertEqual(artist, "Pavol Dobšinský")
    }

    func testGainIsApplied() async throws {
        let url = out("m4a")
        try await AudioFileWriter.write([try spool(seconds: 2, level: 0.5)], gain: 0.5, to: url, fileType: .m4a,
                                        tags: tags, chapters: [])
        let file = try AVAudioFile(forReading: url)
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: buffer)
        let peak = UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)).map(abs).max()!
        XCTAssertEqual(peak, 0.25, accuracy: 0.03)
    }

    func testACoverIsEmbedded() async throws {
        let url = out("m4b")
        let png = try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../packaging/icon-1024.png").standardized)
        try await AudioFileWriter.write([try spool(seconds: 1)], gain: 1, to: url, fileType: .m4a,
                                        tags: AudioTags(title: "Povesti", album: "Povesti", artist: "A",
                                                        track: nil, cover: png, coverMime: "image/png"), chapters: [])
        let items = try await AVURLAsset(url: url).load(.metadata)
        XCTAssertNotNil(items.first { $0.commonKey == .commonKeyArtwork })
    }

    func testAnUnwritablePlaceIsAPlainError() async throws {
        let url = URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString)/a.m4a")
        do {
            try await AudioFileWriter.write([try spool(seconds: 1)], gain: 1, to: url, fileType: .m4a, tags: tags, chapters: [])
            XCTFail("expected an error")
        } catch { XCTAssertEqual(error as? AudioWriteError, .couldNotWrite) }
    }
}
