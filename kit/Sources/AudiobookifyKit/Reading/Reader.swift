import Foundation

/// One way in for every kind of book the phone can read.
public enum Reader {
    public static let suffixes: Set<String> = ["epub", "pdf", "md", "markdown"]

    public static func read(_ url: URL) throws -> Book {
        switch url.pathExtension.lowercased() {
        case "epub": return try EPUB.read(url)
        case "pdf": return try PDF.read(url)
        case "md", "markdown": return try Markdown.read(url)
        default: throw ReadingError.unsupportedFile
        }
    }
}

/// A chapter as the voice will read it: chunk by chunk, each with the words
/// actually to be said, exactly as synth.py prepares them.
public enum Pipeline {
    public static func chunks(for chapter: Chapter, language: String) -> [(chunk: Chunk, spoken: String)] {
        Chunking.chunkText(chapter.text, language: language).map { chunk in
            let text = PyText.strip(chunk.text.replacingOccurrences(of: "\n", with: " "))
            return (chunk, Speech.speak(text, language: language))
        }
    }
}
