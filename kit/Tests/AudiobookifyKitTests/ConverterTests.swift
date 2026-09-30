import AVFoundation
import XCTest
@testable import AudiobookifyKit

private final class ToneNarrator: Narrator {
    let sampleRate = 22050
    var failAfter: Int?
    private var calls = 0
    func say(_ text: String, lengthScale: Float) async throws -> [Float] {
        calls += 1
        if let failAfter, calls > failAfter { throw CancellationError() }
        return (0..<(PyText.count(text) * 200)).map { Float(0.8 * sin(Double($0) * 0.13)) }
    }
}

final class ConverterTests: XCTestCase {
    private var library: URL!
    override func setUp() {
        library = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }
    private func book() -> Book {
        Book(title: "Povesti: zväzok 1", author: "Pavol Dobšinský",
             chapters: [Chapter(title: "Úvod", text: "Prvá veta. Druhá veta.\n\nNový odsek."),
                        Chapter(title: "Soľ nad zlato", text: "Bol raz jeden kráľ.")], language: "sk")
    }
    private func converter(_ narrator: ToneNarrator = ToneNarrator(), clock: @escaping () -> Double = { 0 }) -> Converter {
        Converter(library: library, narrator: { _ in narrator }, clock: clock, jobID: "job1")
    }
    private func visible() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: library.path).sorted()
    }

    func testChaptersBecomeNumberedFilesAndAManifest() async throws {
        let result = try await converter().convert(
            ConversionRequest(book: book(), chapters: nil, language: nil, speed: .normal, singleFile: false),
            progress: { _ in })
        XCTAssertEqual(result.folder.lastPathComponent, "Povesti zväzok 1")
        XCTAssertEqual(result.files.map(\.lastPathComponent), ["01 Úvod.m4a", "02 Soľ nad zlato.m4a"])
        XCTAssertEqual(result.manifest.kind, "chapters")
        XCTAssertEqual(result.manifest.chapters.map(\.title), ["Úvod", "Soľ nad zlato"])
        XCTAssertEqual(try visible(), ["Povesti zväzok 1"])
        let saved = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: result.folder.appendingPathComponent("audiobook.json")))
        XCTAssertEqual(saved, result.manifest)
    }

    func testOneFileHasAChapterPerChapter() async throws {
        let result = try await converter().convert(
            ConversionRequest(book: book(), chapters: nil, language: nil, speed: .normal, singleFile: true),
            progress: { _ in })
        XCTAssertEqual(result.files.map(\.lastPathComponent), ["Povesti zväzok 1.m4b"])
        XCTAssertEqual(result.manifest.kind, "single")
        let groups = try await AVURLAsset(url: result.files[0]).loadChapterMetadataGroups(bestMatchingPreferredLanguages: ["sk"])
        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(groups[1].timeRange.start.seconds, result.manifest.chapters[0].seconds, accuracy: 0.02)
    }

    func testEachChapterIsBroughtToTheTargetLoudness() async throws {
        let result = try await converter().convert(
            ConversionRequest(book: book(), chapters: nil, language: nil, speed: .normal, singleFile: false),
            progress: { _ in })
        let file = try AVAudioFile(forReading: result.files[0])
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: buffer)
        var meter = LoudnessMeter(sampleRate: 22050)
        meter.add(Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))))
        let m = meter.measurement
        // A 0.8 sine is loud enough that the peak cap cannot bind: the gain alone decides.
        XCTAssertEqual(m.integrated, -18, accuracy: 0.5)
        XCTAssertLessThanOrEqual(m.truePeakDB, -2.7)
    }

    func testChosenChaptersAndLanguageAreHonoured() async throws {
        let result = try await converter().convert(
            ConversionRequest(book: book(), chapters: [1], language: "EN", speed: .faster, singleFile: false),
            progress: { _ in })
        XCTAssertEqual(result.manifest.chapters.map(\.title), ["Soľ nad zlato"])
        XCTAssertEqual(result.manifest.language, "en")
    }

    func testNoChaptersChosenIsAPlainError() async throws {
        do {
            _ = try await converter().convert(
                ConversionRequest(book: book(), chapters: [], language: nil, speed: .normal, singleFile: false),
                progress: { _ in })
            XCTFail("expected an error")
        } catch let error as PlainError {
            XCTAssertEqual(error.message, "No chapters were chosen, so there's nothing to read.")
        }
    }

    func testProgressRisesToOneAndNamesTheChapter() async throws {
        var now = 0.0
        var seen: [ConversionProgress] = []
        _ = try await converter(clock: { now += 1; return now }).convert(
            ConversionRequest(book: book(), chapters: nil, language: nil, speed: .normal, singleFile: false),
            progress: { seen.append($0) })
        XCTAssertEqual(seen.first?.message, "Getting the voice ready")
        XCTAssertTrue(seen.contains { $0.message == "Reading Soľ nad zlato" })
        XCTAssertEqual(seen.last?.fraction, 1)
        XCTAssertEqual(seen.map(\.fraction), seen.map(\.fraction).sorted())
    }

    /// Nothing she can see; only the hidden work, so a paused book carries on from it.
    func testCancellingLeavesOnlyTheHiddenWork() async throws {
        let narrator = ToneNarrator(); narrator.failAfter = 3
        do {
            _ = try await converter(narrator).convert(
                ConversionRequest(book: book(), chapters: nil, language: nil, speed: .normal, singleFile: false),
                progress: { _ in })
            XCTFail("expected cancellation")
        } catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertEqual(try visible().filter { !$0.hasPrefix(".") }, [])
        XCTAssertEqual(try visible(), [LibraryNames.workingFolderName(bookTitle: book().title, jobID: "job1")])
    }

    func testAFailedWriteLeavesNothingBehind() async throws {
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        // A library that cannot be written to, as a full disk behaves.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: library.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: library.path) }
        do {
            _ = try await converter().convert(
                ConversionRequest(book: book(), chapters: nil, language: nil, speed: .normal, singleFile: false),
                progress: { _ in })
            XCTFail("expected an error")
        } catch { XCTAssertEqual(error as? ConversionError, .audioNotSaved) }
        XCTAssertEqual(try visible(), [])
    }

    func testAMissingVoiceIsAPlainError() throws {
        let empty = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        XCTAssertThrowsError(try Voices.modelURL(language: "sk", in: empty)) {
            XCTAssertEqual($0 as? ConversionError, .voiceMissing)
        }
    }

    func testErrorWordingHasNoJargon() {
        let all: [PlainError] = [ConversionError.voiceMissing, ConversionError.audioNotSaved,
                                 ReadingError.drmProtected, ReadingError.unreadableFile, ReadingError.noTextFound,
                                 ReadingError.noChaptersChosen, ReadingError.scannedNotSupported]
        let banned = ["onnx", "piper", "espeak", "aac", "m4a", "m4b", "pcm", "json", "error", "file path", "sk_SK"]
        for e in all {
            XCTAssertFalse(e.message.isEmpty || e.suggestion.isEmpty)
            banned.forEach { XCTAssertFalse((e.message + e.suggestion).lowercased().contains($0.lowercased()), $0) }
        }
    }
}

final class ConverterVoiceTests: XCTestCase {
    func testTheRealSlovakVoiceMakesABook() async throws {
        let library = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let converter = Converter(library: library, narrator: Converter.onDeviceNarrator(voices: VoiceReference.voicesDirectory))
        let book = Book(title: "Povesti", author: "Pavol Dobšinský",
                        chapters: [Chapter(title: "Úvod", text: "Bol raz jeden kráľ. Mal tri dcéry.")], language: "sk")
        let result = try await converter.convert(
            ConversionRequest(book: book, chapters: nil, language: nil, speed: .normal, singleFile: false),
            progress: { _ in })
        XCTAssertGreaterThan(result.manifest.chapters[0].seconds, 2)
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.files[0].path))
    }
}
