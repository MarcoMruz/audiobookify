import Foundation

public protocol Narrator: AnyObject {
    var sampleRate: Int { get }
    func say(_ text: String, lengthScale: Float) async throws -> [Float]
}

public struct PlannedChapter: Sendable {
    public let title: String
    public let chunks: [Chunk]
    public init(title: String, chunks: [Chunk]) { self.title = title; self.chunks = chunks }
}

/// One chapter's speech, chunk by chunk, into a spool on disk (sidecar._synthesise).
public enum ChapterRenderer {
    public static func plan(_ chapters: [Chapter], language: String) -> (chapters: [PlannedChapter], totalCharacters: Int) {
        let planned = chapters.map { PlannedChapter(title: $0.title, chunks: Chunking.chunkText($0.text, language: language)) }
        let total = planned.flatMap(\.chunks).reduce(0) { $0 + PyText.count($1.text) }
        return (planned, max(total, 1))
    }

    /// The title plus the chapter's chunks: the positions `render` counts in.
    public static func chunkCount(_ chapter: PlannedChapter) -> Int { chapter.chunks.count + 1 }

    /// From `position` on (0 is the title). `reached` hears each position once its
    /// audio and pause are in the spool, so a later run can carry on after it.
    public static func render(_ chapter: PlannedChapter, language: String, narrator: Narrator,
                              lengthScale: Float, into spool: PCMSpool, from start: Int = 0,
                              spoken: (Int) -> Void, reached: (Int) -> Void = { _ in }) async throws {
        let chunks = [Narration.titleChunk(chapter.title)] + chapter.chunks
        // A loop, not forEach: each chunk awaits the voice and may be skipped.
        for (position, chunk) in chunks.enumerated().dropFirst(start) {
            try Task.checkCancellation()
            let text = Speech.speak(PyText.strip(chunk.text.replacingOccurrences(of: "\n", with: " ")), language: language)
            guard !text.isEmpty else { reached(position); continue }
            try spool.append(try await narrator.say(text, lengthScale: lengthScale))
            let isTitle = position == 0
            try spool.appendSilence(Narration.silence(seconds: Narration.pauseAfter(chunk, isTitle: isTitle),
                                                      sampleRate: narrator.sampleRate))
            if !isTitle { spoken(PyText.count(chunk.text)) }
            reached(position)
        }
    }
}
