import XCTest
@testable import AudiobookifyKit

/// Speaks every text as its length in samples, each sample equal to the call number.
private final class CountingNarrator: Narrator {
    let sampleRate = 22050
    private(set) var said: [String] = []
    private(set) var largestCall = 0
    func say(_ text: String, lengthScale: Float) async throws -> [Float] {
        said.append(text)
        let n = PyText.count(text)
        largestCall = max(largestCall, n)
        return [Float](repeating: Float(said.count), count: n)
    }
}

final class ChapterRendererTests: XCTestCase {
    private func spool() throws -> PCMSpool {
        try PCMSpool(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm"),
                     sampleRate: 22050)
    }

    func testTitleThenChunksWithTheirPauses() async throws {
        let chapter = PlannedChapter(title: "Kapitola 1...", chunks: [
            Chunk(text: "Prvá veta.", endsSentence: true, endsParagraph: false),
            Chunk(text: "Koniec odseku.", endsSentence: true, endsParagraph: true)])
        let narrator = CountingNarrator(), s = try spool()
        var counted: [Int] = []
        try await ChapterRenderer.render(chapter, language: "sk", narrator: narrator, lengthScale: 1.15,
                                         into: s, spoken: { counted.append($0) })
        try s.finish()
        let expectedSaid = [Speech.speak("Kapitola 1.", language: "sk"),
                            Speech.speak("Prvá veta.", language: "sk"),
                            Speech.speak("Koniec odseku.", language: "sk")]
        XCTAssertEqual(narrator.said, expectedSaid)
        XCTAssertEqual(counted, [10, 14])
        let pauses = [9922, 6615, 12127]
        XCTAssertEqual(s.sampleCount, zip(expectedSaid, pauses).map { PyText.count($0) + $1 }.reduce(0, +))
        s.remove()
    }

    func testAChunkThatSpeaksAsNothingIsSkippedWithItsPause() async throws {
        let chapter = PlannedChapter(title: "T", chunks: [Chunk(text: "   "), Chunk(text: "Áno.")])
        let narrator = CountingNarrator(), s = try spool()
        var counted: [Int] = []
        try await ChapterRenderer.render(chapter, language: "sk", narrator: narrator, lengthScale: 1,
                                         into: s, spoken: { counted.append($0) })
        XCTAssertEqual(narrator.said.count, 2)
        XCTAssertEqual(counted, [4])
        s.remove()
    }

    func testPlanMatchesTheSidecarTotals() {
        let chapters = [Chapter(title: "A", text: "Prvá veta. Druhá veta.\n\nNový odsek."), Chapter(title: "B", text: "")]
        let plan = ChapterRenderer.plan(chapters, language: "sk")
        XCTAssertEqual(plan.chapters.map(\.title), ["A", "B"])
        XCTAssertEqual(plan.chapters[0].chunks, Chunking.chunkText(chapters[0].text, language: "sk"))
        XCTAssertEqual(plan.totalCharacters, plan.chapters[0].chunks.map { PyText.count($0.text) }.reduce(0, +))
        XCTAssertEqual(ChapterRenderer.plan([Chapter(title: "B", text: "")], language: "sk").totalCharacters, 1)
    }

    func testRenderingKeepsOnlyOneChunkInMemory() async throws {
        let long = (1...2000).map { "Toto je veta číslo \($0)." }.joined(separator: " ")
        let chapter = ChapterRenderer.plan([Chapter(title: "Dlhá", text: long)], language: "sk").chapters[0]
        let narrator = CountingNarrator(), s = try spool()
        try await ChapterRenderer.render(chapter, language: "sk", narrator: narrator, lengthScale: 1,
                                         into: s, spoken: { _ in })
        XCTAssertGreaterThan(s.sampleCount, 40_000)
        XCTAssertLessThanOrEqual(narrator.largestCall, Chunking.maxSentenceCharacters)
        s.remove()
    }

    func testCancellingStopsBetweenChunks() async throws {
        let chapter = ChapterRenderer.plan([Chapter(title: "T", text: "Jedna. Dva. Tri.")], language: "sk").chapters[0]
        let s = try spool()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await ChapterRenderer.render(chapter, language: "sk", narrator: CountingNarrator(),
                                             lengthScale: 1, into: s, spoken: { _ in })
        }
        do { try await task.value; XCTFail("expected cancellation") } catch { XCTAssertTrue(error is CancellationError) }
        s.remove()
    }

    private let three = PlannedChapter(title: "Úvod", chunks: [
        Chunk(text: "Prvá veta.", endsSentence: true, endsParagraph: true),
        Chunk(text: "Druhá veta.", endsSentence: true, endsParagraph: true),
        Chunk(text: "Tretia veta.", endsSentence: true, endsParagraph: true)])

    func testResumingSkipsTheChunksAlreadySpoken() async throws {
        let narrator = CountingNarrator(), s = try spool()
        var reached: [Int] = []
        try await ChapterRenderer.render(three, language: "sk", narrator: narrator, lengthScale: 1, into: s,
                                         from: 2, spoken: { _ in }, reached: { reached.append($0) })
        XCTAssertEqual(ChapterRenderer.chunkCount(three), 4)
        XCTAssertEqual(narrator.said, [Speech.speak("Druhá veta.", language: "sk"), Speech.speak("Tretia veta.", language: "sk")])
        XCTAssertEqual(reached, [2, 3])
        s.remove()
    }

    func testResumingAtTheStartOfAChapterSaysItsTitle() async throws {
        let narrator = CountingNarrator(), s = try spool()
        var reached: [Int] = []
        try await ChapterRenderer.render(three, language: "sk", narrator: narrator, lengthScale: 1, into: s,
                                         from: 0, spoken: { _ in }, reached: { reached.append($0) })
        XCTAssertEqual(narrator.said.first, Speech.speak("Úvod.", language: "sk"))
        XCTAssertEqual(reached, [0, 1, 2, 3])
        s.remove()
    }

    func testAChapterAlreadyAllSpokenSaysNothing() async throws {
        let narrator = CountingNarrator(), s = try spool()
        try await ChapterRenderer.render(three, language: "sk", narrator: narrator, lengthScale: 1, into: s,
                                         from: 4, spoken: { _ in })
        XCTAssertEqual(narrator.said, [])
        s.remove()
    }
}
