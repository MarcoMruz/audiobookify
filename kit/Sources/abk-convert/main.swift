import AudiobookifyKit
import Foundation

let arguments = Array(CommandLine.arguments.dropFirst())
guard let input = arguments.first, let outIndex = arguments.firstIndex(of: "--out"), outIndex + 1 < arguments.count else {
    FileHandle.standardError.write(Data("usage: abk-convert <book> --out <dir> [--single] [--speed normal]\n".utf8))
    exit(2)
}
let speed = arguments.firstIndex(of: "--speed").map { SpeedPreset.resolve(arguments[$0 + 1]) } ?? .normal
let voices = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/Audiobookify/voices")
let converter = Converter(library: URL(fileURLWithPath: arguments[outIndex + 1]),
                          narrator: Converter.onDeviceNarrator(voices: voices))
do {
    let book = try Reader.read(URL(fileURLWithPath: input))
    let result = try await converter.convert(
        ConversionRequest(book: book, chapters: nil, language: nil, speed: speed, singleFile: arguments.contains("--single")),
        progress: { FileHandle.standardError.write(Data("\(Int($0.fraction * 100))% \($0.message)\n".utf8)) })
    print(result.folder.path)
} catch let error as PlainError {
    FileHandle.standardError.write(Data("\(error.message) \(error.suggestion)\n".utf8))
    exit(1)
}
