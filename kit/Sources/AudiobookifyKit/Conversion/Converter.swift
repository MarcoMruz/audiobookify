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
    /// The private copy the book was read from, so the app can remove it when the job ends.
    /// The converter does not use it.
    public var source: URL?
    public var voice: ReadingVoice

    public init(book: Book, chapters: [Int]?, language: String?, speed: SpeedPreset, singleFile: Bool,
                source: URL? = nil, voice: ReadingVoice = .quick) {
        (self.book, self.chapters, self.language, self.speed, self.singleFile, self.source) =
            (book, chapters, language, speed, singleFile, source)
        self.voice = voice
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

    public init(folder: URL, files: [URL], manifest: Manifest) {
        (self.folder, self.files, self.manifest) = (folder, files, manifest)
    }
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
        let voice = try await plainly { try await narrator(book.language) }
        let plan = ChapterRenderer.plan(book.chapters, language: book.language)

        let working = workingRoot.appendingPathComponent(
            LibraryNames.workingFolderName(bookTitle: book.title, jobID: jobID))
        let built = working.appendingPathComponent("book")
        let pcm = working.appendingPathComponent("pcm")
        let shape = plan.chapters.map(ChapterRenderer.chunkCount)
        do {
            // A paused run's work is kept; anything else there is stale and goes.
            let start = ResumeFile.read(working, fitting: shape).flatMap {
                Self.backedByDisk($0, plan: plan, singleFile: request.singleFile, built: built, pcm: pcm) ? $0 : nil
            }
            if start == nil { try? FileManager.default.removeItem(at: working) }
            try FileManager.default.createDirectory(at: built, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: pcm, withIntermediateDirectories: true)

            let spoken = try await speak(plan, book: book, voice: voice, speed: request.speed, into: pcm,
                                         from: start, checkpoints: working, shape: shape,
                                         progress: progress,
                                         // Chapter files are made as each chapter ends, so only one
                                         // chapter's samples are ever on disk.
                                         finished: request.singleFile ? nil : { index, spool in
                try await self.writeChapter(spool, index: index, of: plan.chapters.count,
                                            title: plan.chapters[index].title, book: book, into: built)
            })
            // The spools stay until the book is published: a pause while the joined file is
            // written must find them again. The working folder goes with them afterwards.
            let names = request.singleFile
                ? [try await writeJoined(spoken.spools, titles: plan.chapters.map(\.title), book: book, into: built)]
                : plan.chapters.enumerated().map { LibraryNames.chapterFileName(index: $0.offset + 1, title: $0.element.title) }
            let manifest = Manifest.make(title: book.title, author: book.author, language: book.language,
                                         kind: request.singleFile ? "single" : "chapters",
                                         chapters: zip(plan.chapters.map(\.title), spoken.seconds)
                                             .map { (title: $0, seconds: $1) }, genre: book.genre)
            try manifest.write(into: built)
            if let cover = book.cover {
                // Kept beside the chapters, so every screen can show the book's own cover.
                let name = (book.coverMime ?? "").hasSuffix("png") ? "cover.png" : "cover.jpg"
                try cover.write(to: built.appendingPathComponent(name))
            }

            let folder = try Publisher.publish(built, into: library, name: LibraryNames.slug(book.title))
            try? FileManager.default.removeItem(at: working)
            progress(ConversionProgress(fraction: 1, secondsRemaining: 0,
                                        message: plan.chapters.last.map { "Reading \($0.title)" } ?? "Reading"))
            return ConvertedBook(folder: folder, files: names.map { folder.appendingPathComponent($0) },
                                 manifest: manifest)
        } catch let error as CancellationError {
            // Paused or stopped: the work stays, so the next run carries on from it.
            throw error
        } catch let error as PlainError {
            try? FileManager.default.removeItem(at: working)
            throw error
        } catch is AudioWriteError, is CocoaError, is POSIXError {
            try? FileManager.default.removeItem(at: working)
            throw ConversionError.audioNotSaved
        } catch {
            try? FileManager.default.removeItem(at: working)
            throw ConversionError.unexpected
        }
    }

    /// Whether the files a checkpoint relies on are still there.
    private static func backedByDisk(_ point: ResumePoint, plan: (chapters: [PlannedChapter], totalCharacters: Int),
                                     singleFile: Bool, built: URL, pcm: URL) -> Bool {
        let fm = FileManager.default
        let finishedHere = (0..<point.chapter).allSatisfy { index in
            singleFile
                ? fm.fileExists(atPath: spoolURL(pcm, index).path)
                : fm.fileExists(atPath: built.appendingPathComponent(
                    LibraryNames.chapterFileName(index: index + 1, title: plan.chapters[index].title)).path)
        }
        let size = (try? fm.attributesOfItem(atPath: spoolURL(pcm, point.chapter).path)[.size] as? Int) ?? 0
        return finishedHere && (point.samples == 0 || size >= point.samples * MemoryLayout<Int16>.size)
    }

    private static func spoolURL(_ folder: URL, _ index: Int) -> URL {
        folder.appendingPathComponent(String(format: "%03d.pcm", index + 1))
    }

    /// Anything that is neither plain nor a cancel becomes "something unexpected" (sidecar.py).
    private func plainly<T>(_ work: () async throws -> T) async throws -> T {
        do { return try await work() } catch let error as CancellationError { throw error }
        catch let error as PlainError { throw error } catch { throw ConversionError.unexpected }
    }

    /// Speaks every chapter, from `start` on. With `finished`, each spool is handed over
    /// and deleted as its chapter ends; without it, the spools are kept and returned for
    /// the joined file. After every chunk a checkpoint says how far it got.
    private func speak(_ plan: (chapters: [PlannedChapter], totalCharacters: Int), book: Book, voice: Narrator,
                       speed: SpeedPreset, into folder: URL, from start: ResumePoint?, checkpoints working: URL,
                       shape: [Int], progress: @escaping (ConversionProgress) -> Void,
                       finished: ((Int, PCMSpool) async throws -> Void)?) async throws
                       -> (spools: [PCMSpool], seconds: [Double]) {
        let started = clock()
        let atStart = start?.characters ?? 0
        var lastReport = -Double.infinity
        var done = atStart
        var seconds = start?.finished ?? []
        let first = start?.chapter ?? 0
        // One file: the chapters already made are kept whole, and measured again.
        var spools: [PCMSpool] = try finished != nil ? [] : (0..<first).map { index in
            let url = Self.spoolURL(folder, index)
            let size = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
            let spool = try PCMSpool.reopen(url: url, sampleRate: voice.sampleRate, keeping: size / MemoryLayout<Int16>.size)
            try spool.finish()
            return spool
        }
        if start != nil, plan.chapters.indices.contains(first) {
            // Where it stopped, at once: not 0 % until the next chunk is spoken.
            let reading = ReadingProgress(charactersDone: done, charactersTotal: plan.totalCharacters, elapsedSeconds: 0)
            progress(ConversionProgress(fraction: reading.fraction, secondsRemaining: nil,
                                        message: "Reading \(plan.chapters[first].title)"))
        }
        // Sequential on purpose: one chapter after another, each awaiting the voice.
        for (index, chapter) in plan.chapters.enumerated().dropFirst(first) {
            let url = Self.spoolURL(folder, index)
            let resuming = index == start?.chapter ? start : nil
            let spool = try resuming.map { point in
                point.samples == 0 && point.position == 0
                    ? try PCMSpool(url: url, sampleRate: voice.sampleRate)
                    : try PCMSpool.reopen(url: url, sampleRate: voice.sampleRate, keeping: point.samples)
            } ?? PCMSpool(url: url, sampleRate: voice.sampleRate)
            try await ChapterRenderer.render(chapter, language: book.language, narrator: voice,
                                             lengthScale: speed.lengthScale, into: spool,
                                             from: resuming?.position ?? 0, spoken: { characters in
                done += characters
                let now = self.clock()
                guard now - lastReport >= Self.progressInterval else { return }
                lastReport = now
                let reading = ReadingProgress(charactersDone: done, charactersTotal: plan.totalCharacters,
                                              elapsedSeconds: now - started, charactersAtStart: atStart)
                progress(ConversionProgress(fraction: reading.fraction, secondsRemaining: reading.secondsRemaining,
                                            message: "Reading \(chapter.title)"))
            }, reached: { position in
                // A lost checkpoint costs only resume precision, never the book.
                try? ResumeFile.write(ResumePoint(finished: seconds, chapter: index, position: position + 1,
                                                  samples: spool.sampleCount, characters: done, shape: shape), to: working)
            })
            try spool.finish()
            // A pause while the chapter file is written keeps the spool: the checkpoint still
            // points at it, and the next run writes the file from it.
            if let finished { try await finished(index, spool) } else { spools.append(spool) }
            seconds.append(spool.seconds)
            if index + 1 < shape.count {
                try? ResumeFile.write(ResumePoint(finished: seconds, chapter: index + 1, position: 0, samples: 0,
                                                  characters: done, shape: shape), to: working)
            }
            if finished != nil { spool.remove() }
        }
        return (spools, seconds)
    }

    private func writeJoined(_ spools: [PCMSpool], titles: [String], book: Book, into folder: URL) async throws -> String {
        let starts = spools.map(\.seconds).reduce(into: [0.0]) { $0.append($0.last! + $1) }
        let marks = zip(titles, zip(starts, spools.map(\.seconds))).map {
            ChapterMark(title: $0, start: $1.0, duration: $1.1)
        }
        let name = LibraryNames.joinedFileName(bookTitle: book.title)
        let loudness = spools.map(\.loudness).reduce(LoudnessMeasurement.empty) { $0.combined(with: $1) }
        try await AudioFileWriter.write(
            spools, gain: Loudness.gain(for: loudness), to: folder.appendingPathComponent(".tmp-joined.m4a"), fileType: .m4a,
            tags: AudioTags(title: book.title, album: book.title, artist: book.author, track: nil,
                            cover: book.cover, coverMime: book.coverMime, language: book.language),
            chapters: marks)
        _ = try ComposedNames.move(folder.appendingPathComponent(".tmp-joined.m4a"), to: folder, named: name)
        return name
    }

    private func writeChapter(_ spool: PCMSpool, index: Int, of total: Int, title: String, book: Book,
                              into folder: URL) async throws {
        try await AudioFileWriter.write(
            [spool], gain: Loudness.gain(for: spool.loudness),
            to: folder.appendingPathComponent(".tmp-\(index + 1).m4a"),
            fileType: .m4a,
            tags: AudioTags(title: title, album: book.title, artist: book.author, track: (index + 1, total),
                            cover: nil, coverMime: nil, language: book.language),
            chapters: [])
        // Written under a plain name, then named as the Mac names it (composed).
        _ = try ComposedNames.move(folder.appendingPathComponent(".tmp-\(index + 1).m4a"), to: folder,
                                   named: LibraryNames.chapterFileName(index: index + 1, title: title))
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
