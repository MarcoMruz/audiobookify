import AudiobookifyKit
import Foundation

/// A book she has opened, with her four choices, before it is made.
struct BookDraft: Equatable {
    let source: URL
    let book: Book
    var chosen: Set<Int>
    var language: String
    var speed: SpeedPreset = .normal
    var output: OutputChoice = .separateChapters
    var voice: ReadingVoice = .quick

    init(source: URL, book: Book) {
        self.source = source
        self.book = book
        chosen = Set(book.chapters.indices)
        language = book.language
    }

    var canMake: Bool { !chosen.isEmpty }

    func request() -> ConversionRequest { request(source: source) }

    func request(source: URL) -> ConversionRequest {
        ConversionRequest(book: book, chapters: chosen.sorted(), language: language, speed: speed,
                          singleFile: output.isSingleFile, source: source, voice: voice)
    }
}

/// A failure, in the converter's own words.
struct Problem: PlainError, Identifiable, Equatable {
    let id = UUID()
    let message: String
    let suggestion: String

    init(_ error: Error) {
        let plain = (error as? PlainError) ?? ConversionError.unexpected
        message = plain.message
        suggestion = plain.suggestion
    }

    static func == (a: Problem, b: Problem) -> Bool { a.message == b.message && a.suggestion == b.suggestion }
}
