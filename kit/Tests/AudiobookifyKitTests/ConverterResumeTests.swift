import AVFoundation
import XCTest
@testable import AudiobookifyKit

/// Speaks tones; stops, as a pause does, after `stopAfter` calls.
private final class PausingNarrator: Narrator {
    let sampleRate = 22050
    var stopAfter: Int?
    /// Cancels its own task once this many texts are said, but still returns the samples:
    /// the next cancellation check is then in the file writer.
    var cancelWritingAfter: Int?
    private(set) var texts: [String] = []
    func say(_ text: String, lengthScale: Float) async throws -> [Float] {
        if let stopAfter, texts.count >= stopAfter { throw CancellationError() }
        texts.append(text)
        if texts.count == cancelWritingAfter { withUnsafeCurrentTask { $0?.cancel() } }
        return (0..<(PyText.count(text) * 200)).map { Float(0.8 * sin(Double($0) * 0.13)) }
    }
}

final class ConverterResumeTests: XCTestCase {
    private var root: URL!
    override func setUp() { root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }

    // Chapter 1: title + 2 chunks. Chapter 2: title + 3 chunks.
    private let book = Book(title: "Povesti", author: "A",
                            chapters: [Chapter(title: "Úvod", text: "Prvá veta.\n\nDruhá veta."),
                                       Chapter(title: "Soľ", text: "Bol raz kráľ.\n\nMal tri dcéry.\n\nNajmladšia bola múdra.")],
                            language: "sk")
    private var work: URL { root.appendingPathComponent("work") }
    private func request(single: Bool = false) -> ConversionRequest {
        ConversionRequest(book: book, chapters: nil, language: nil, speed: .normal, singleFile: single)
    }
    private func converter(_ narrator: PausingNarrator) -> Converter {
        Converter(library: root.appendingPathComponent("resumed"), workingRoot: work, narrator: { _ in narrator },
                  clock: { 0 }, jobID: "same")
    }

    private func straight(single: Bool) async throws -> (ConvertedBook, [String]) {
        let narrator = PausingNarrator()
        let book = try await Converter(library: root.appendingPathComponent("straight"), narrator: { _ in narrator },
                                       clock: { 0 }, jobID: "other").convert(request(single: single), progress: { _ in })
        return (book, narrator.texts)
    }

    private func stopped(single: Bool = false, after calls: Int, _ narrator: PausingNarrator) async throws {
        narrator.stopAfter = calls
        do {
            _ = try await converter(narrator).convert(request(single: single), progress: { _ in })
            XCTFail("the first run stops")
        } catch is CancellationError {}
        narrator.stopAfter = nil
    }

    private func measuredLUFS(_ url: URL) throws -> Double {
        let file = try AVAudioFile(forReading: url)
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: buffer)
        var meter = LoudnessMeter(sampleRate: 22050)
        meter.add(Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))))
        return meter.measurement.integrated
    }

    func testAResumedBookSpeaksEachChunkOnceAndMatchesAStraightOne() async throws {
        let narrator = PausingNarrator()
        try await stopped(after: 4, narrator)
        let before = narrator.texts
        let book = try await converter(narrator).convert(request(), progress: { _ in })
        let (whole, texts) = try await straight(single: false)
        XCTAssertEqual(narrator.texts, texts, "nothing said twice, nothing left out")
        XCTAssertEqual(before.count, 4)
        XCTAssertEqual(book.manifest.chapters.map(\.title), whole.manifest.chapters.map(\.title))
        XCTAssertEqual(book.manifest.chapters.map(\.seconds), whole.manifest.chapters.map(\.seconds))
        XCTAssertEqual(try measuredLUFS(book.files[1]), try measuredLUFS(whole.files[1]), accuracy: 0.1)
    }

    func testAResumedOneFileBookMatchesAStraightOne() async throws {
        let narrator = PausingNarrator()
        try await stopped(single: true, after: 5, narrator)
        let book = try await converter(narrator).convert(request(single: true), progress: { _ in })
        let (whole, texts) = try await straight(single: true)
        XCTAssertEqual(narrator.texts, texts)
        XCTAssertEqual(book.manifest.chapters.map(\.seconds), whole.manifest.chapters.map(\.seconds))
        XCTAssertEqual(try measuredLUFS(book.files[0]), try measuredLUFS(whole.files[0]), accuracy: 0.1)
    }

    func testAPauseBetweenChaptersDoesNotSpeakTheFinishedOneAgain() async throws {
        let narrator = PausingNarrator()
        try await stopped(after: 3, narrator)
        _ = try await converter(narrator).convert(request(), progress: { _ in })
        XCTAssertEqual(narrator.texts.count, 7)
        XCTAssertEqual(narrator.texts[3], Speech.speak("Soľ.", language: "sk"), "chapter 2 comes next")
    }

    func testAFullySpokenChapterIsFinishedFromWhatIsOnDisk() async throws {
        let narrator = PausingNarrator()
        try await stopped(after: 4, narrator)
        let folder = try XCTUnwrap(try FileManager.default.contentsOfDirectory(at: work, includingPropertiesForKeys: nil).first)
        var point = try XCTUnwrap(ResumeFile.read(folder, fitting: [3, 4]))
        point.position = 4
        try ResumeFile.write(point, to: folder)
        let book = try await converter(narrator).convert(request(), progress: { _ in })
        XCTAssertEqual(narrator.texts.count, 4, "nothing more is spoken")
        XCTAssertEqual(book.manifest.chapters.count, 2)
    }

    func testAnUnfittingCheckpointStartsOver() async throws {
        let narrator = PausingNarrator()
        try await stopped(after: 4, narrator)
        let folder = try XCTUnwrap(try FileManager.default.contentsOfDirectory(at: work, includingPropertiesForKeys: nil).first)
        try Data("{".utf8).write(to: folder.appendingPathComponent("resume.json"))
        _ = try await converter(narrator).convert(request(), progress: { _ in })
        XCTAssertEqual(narrator.texts.count, 4 + 7, "all 7 again")
    }

    func testAFinishedBookLeavesNoWorkBehind() async throws {
        _ = try await converter(PausingNarrator()).convert(request(), progress: { _ in })
        XCTAssertEqual((try? FileManager.default.contentsOfDirectory(atPath: work.path)) ?? [], [])
    }

    func testTheBarCarriesOnFromWhereItStopped() async throws {
        let narrator = PausingNarrator()
        try await stopped(after: 4, narrator)
        var first: Double?
        _ = try await Converter(library: root.appendingPathComponent("resumed"), workingRoot: work, narrator: { _ in narrator },
                                clock: { 100 }, jobID: "same")
            .convert(request(), progress: { if first == nil, $0.fraction > 0 { first = $0.fraction } })
        XCTAssertGreaterThanOrEqual(first ?? 0, 0.3, "from the checkpoint, not from nothing")
    }

    private func pausedWhileWriting(single: Bool) async throws -> PausingNarrator {
        let narrator = PausingNarrator()
        narrator.cancelWritingAfter = 7
        // Its own task: the narrator cancels whatever task it runs in.
        let first = Task { [converter = converter(narrator), request = request(single: single)] in
            try await converter.convert(request, progress: { _ in })
        }
        do {
            _ = try await first.value
            XCTFail("the writing is cancelled")
        } catch is CancellationError {}
        narrator.cancelWritingAfter = nil
        return narrator
    }

    func testAPauseWhileAChapterFileIsWrittenLosesNothing() async throws {
        let narrator = try await pausedWhileWriting(single: false)
        _ = try await converter(narrator).convert(request(), progress: { _ in })
        XCTAssertEqual(narrator.texts.count, 7, "nothing spoken again")
    }

    func testAPauseWhileTheOneFileIsWrittenLosesNothing() async throws {
        let narrator = try await pausedWhileWriting(single: true)
        let book = try await converter(narrator).convert(request(single: true), progress: { _ in })
        XCTAssertEqual(narrator.texts.count, 7, "nothing spoken again")
        XCTAssertEqual(book.manifest.chapters.count, 2)
    }

    func testTheBarShowsWhereItStoppedBeforeSpeakingOn() async throws {
        let narrator = PausingNarrator()
        try await stopped(after: 4, narrator)
        var shownBeforeSpeaking: [Double] = []
        _ = try await converter(narrator).convert(request(), progress: { report in
            if narrator.texts.count == 4 { shownBeforeSpeaking.append(report.fraction) }
        })
        XCTAssertGreaterThan(shownBeforeSpeaking.max() ?? 0, 0.2, "at once, not only after the next chunk")
    }
}
