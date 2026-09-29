import AVFoundation
import Foundation

public struct ConversionRequest: Sendable {
    public var book: Book
    /// Chapter indices to read; nil means every chapter.
    public var chapters: [Int]?
    /// Overrides the detected language when set.
    public var language: String?
    public var speed: SpeedPreset
    public var singleFile: Bool

    public init(book: Book, chapters: [Int]?, language: String?, speed: SpeedPreset, singleFile: Bool) {
        (self.book, self.chapters, self.language, self.speed, self.singleFile) =
            (book, chapters, language, speed, singleFile)
    }
}

public struct ConversionProgress: Equatable, Sendable {
    public let fraction: Double
    public let secondsRemaining: Double?
    public let message: String
}

public struct ConvertedBook: Sendable {
    public let folder: URL
    public let files: [URL]
    public let manifest: Manifest
}

/// Which voice reads which language, found on disk only (voices.py).
public enum Voices {
    public static let forLanguage = ["sk": "sk_SK-lili-medium", "en": "en_US-lessac-medium"]

    public static func modelURL(language: String, in directory: URL) throws -> URL {
        let name = forLanguage[language] ?? forLanguage[Language.fallback]!
        let model = directory.appendingPathComponent("\(name).onnx")
        let fm = FileManager.default
        guard fm.fileExists(atPath: model.path), fm.fileExists(atPath: model.path + ".json") else {
            throw ConversionError.voiceMissing
        }
        return model
    }
}

/// A whole book into a finished audiobook folder, as the Mac's sidecar does it.
public final class Converter {
    static let progressInterval = 0.25

    private let library: URL
    private let workingRoot: URL
    private let narrator: (String) async throws -> Narrator
    private let clock: () -> Double
    private let jobID: String

    public init(library: URL, workingRoot: URL? = nil, narrator: @escaping (String) async throws -> Narrator,
                clock: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime },
                jobID: String = Manifest.newID()) {
        self.library = library
        self.workingRoot = workingRoot ?? library
        self.narrator = narrator
        self.clock = clock
        self.jobID = jobID
    }

    public func convert(_ request: ConversionRequest,
                        progress: @escaping (ConversionProgress) -> Void) async throws -> ConvertedBook {
        var book = request.book
        if let override = request.language.flatMap(Language.normaliseCode) { book.language = override }
        book.chapters = try BookText.selectChapters(book.chapters, chosen: request.chapters)

        progress(ConversionProgress(fraction: 0, secondsRemaining: nil, message: "Getting the voice ready"))
        let voice = try await narrator(book.language)
        let plan = ChapterRenderer.plan(book.chapters, language: book.language)

        let working = workingRoot.appendingPathComponent(
            LibraryNames.workingFolderName(bookTitle: book.title, jobID: jobID))
        defer { try? FileManager.default.removeItem(at: working) }
        do {
            let built = working.appendingPathComponent("book")
            let pcm = working.appendingPathComponent("pcm")
            try? FileManager.default.removeItem(at: working)
            try FileManager.default.createDirectory(at: built, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: pcm, withIntermediateDirectories: true)

            let spools = try await speak(plan, book: book, voice: voice, speed: request.speed,
                                         into: pcm, progress: progress)
            defer { spools.forEach { $0.remove() } }

            let names = try await writeAudio(spools, titles: plan.chapters.map(\.title), book: book,
                                             singleFile: request.singleFile, into: built)
            let manifest = Manifest.make(title: book.title, author: book.author, language: book.language,
                                         kind: request.singleFile ? "single" : "chapters",
                                         chapters: zip(plan.chapters.map(\.title), spools.map(\.seconds))
                                             .map { (title: $0, seconds: $1) })
            try manifest.write(into: built)

            let folder = try Publisher.publish(built, into: library, name: LibraryNames.slug(book.title))
            progress(ConversionProgress(fraction: 1, secondsRemaining: 0,
                                        message: plan.chapters.last.map { "Reading \($0.title)" } ?? "Reading"))
            return ConvertedBook(folder: folder, files: names.map { folder.appendingPathComponent($0) },
                                 manifest: manifest)
        } catch let error as CancellationError {
            throw error
        } catch let error as PlainError {
            throw error
        } catch {
            throw ConversionError.audioNotSaved
        }
    }

    private func speak(_ plan: (chapters: [PlannedChapter], totalCharacters: Int), book: Book, voice: Narrator,
                       speed: SpeedPreset, into folder: URL,
                       progress: @escaping (ConversionProgress) -> Void) async throws -> [PCMSpool] {
        let started = clock()
        var lastReport = -Double.infinity
        var done = 0
        var spools: [PCMSpool] = []
        // Sequential on purpose: one chapter after another, each awaiting the voice.
        for (index, chapter) in plan.chapters.enumerated() {
            let spool = try PCMSpool(url: folder.appendingPathComponent(String(format: "%03d.pcm", index + 1)),
                                     sampleRate: voice.sampleRate)
            spools.append(spool)
            try await ChapterRenderer.render(chapter, language: book.language, narrator: voice,
                                             lengthScale: speed.lengthScale, into: spool) { characters in
                done += characters
                let now = self.clock()
                guard now - lastReport >= Self.progressInterval else { return }
                lastReport = now
                let reading = ReadingProgress(charactersDone: done, charactersTotal: plan.totalCharacters,
                                              elapsedSeconds: now - started)
                progress(ConversionProgress(fraction: reading.fraction, secondsRemaining: reading.secondsRemaining,
                                            message: "Reading \(chapter.title)"))
            }
            try spool.finish()
        }
        return spools
    }

    /// Returns the written file names, in order.
    private func writeAudio(_ spools: [PCMSpool], titles: [String], book: Book, singleFile: Bool,
                            into folder: URL) async throws -> [String] {
        if singleFile {
            let starts = spools.map(\.seconds).reduce(into: [0.0]) { $0.append($0.last! + $1) }
            let marks = zip(titles, zip(starts, spools.map(\.seconds))).map {
                ChapterMark(title: $0, start: $1.0, duration: $1.1)
            }
            let name = LibraryNames.joinedFileName(bookTitle: book.title)
            let loudness = spools.map(\.loudness).reduce(LoudnessMeasurement.empty) { $0.combined(with: $1) }
            try await AudioFileWriter.write(
                spools, gain: Loudness.gain(for: loudness), to: folder.appendingPathComponent(name), fileType: .m4a,
                tags: AudioTags(title: book.title, album: book.title, artist: book.author, track: nil,
                                cover: book.cover, coverMime: book.coverMime, language: book.language),
                chapters: marks)
            return [name]
        }
        var names: [String] = []
        // Sequential on purpose: one encoder at a time keeps memory flat.
        for (index, (spool, title)) in zip(spools, titles).enumerated() {
            let name = LibraryNames.chapterFileName(index: index + 1, title: title)
            try await AudioFileWriter.write(
                [spool], gain: Loudness.gain(for: spool.loudness), to: folder.appendingPathComponent(name),
                fileType: .m4a,
                tags: AudioTags(title: title, album: book.title, artist: book.author,
                                track: (index + 1, spools.count), cover: nil, coverMime: nil,
                                language: book.language),
                chapters: [])
            names.append(name)
        }
        return names
    }

    /// The real voices on this device, one loaded voice per language, kept for the next book.
    public static func onDeviceNarrator(voices: URL) -> (String) async throws -> Narrator {
        let cache = SpeakerCache()
        return { language in try await cache.speaker(language: language, voices: voices) }
    }
}

private actor SpeakerCache {
    private var speakers: [String: Speaker] = [:]

    func speaker(language: String, voices: URL) async throws -> Speaker {
        if let speaker = speakers[language] { return speaker }
        let url = try Voices.modelURL(language: language, in: voices)
        let speaker = try await Speaker(modelURL: url, phonemizer: try Phonemizer.shared())
        speakers[language] = speaker
        return speaker
    }
}
