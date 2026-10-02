import Foundation

/// One chapter of a finished audiobook: the title she sees, how long, which file.
public struct LibraryChapter: Equatable, Hashable, Sendable {
    public let title: String
    public let seconds: Double
    public let file: String

    public init(title: String, seconds: Double, file: String) {
        (self.title, self.seconds, self.file) = (title, seconds, file)
    }
}

/// One finished audiobook: a folder in the library (library.LibraryEntry).
public struct LibraryBook: Identifiable, Equatable, Hashable, Sendable {
    /// The manifest's id; empty for a book made before ids existed.
    public let stableID: String
    public let title: String
    public let author: String
    public let folder: URL
    public let kind: String
    public let chapterCount: Int
    public let totalSeconds: Double
    public let created: String
    public let chapters: [LibraryChapter]
    /// The book's cover picture, when it came with one (`cover.jpg` or `cover.png` in its folder).
    public let cover: URL?
    /// The chapters she can play: a file each, or for a joined book the chapters the
    /// manifest names inside its one file. `chapters` stays the Mac's list, one per file.
    public let playableChapters: [LibraryChapter]
    /// The genre it was made with; she may have put it on another shelf since (ListeningStore).
    public let genre: String?
    /// A cover is in iCloud but not on this device yet: show it loading, not the title tile.
    public let coverComing: Bool

    public init(stableID: String, title: String, author: String, folder: URL, kind: String, chapterCount: Int,
                totalSeconds: Double, created: String, chapters: [LibraryChapter], cover: URL? = nil,
                playableChapters: [LibraryChapter]? = nil, genre: String? = nil, coverComing: Bool = false) {
        (self.stableID, self.title, self.author, self.folder, self.kind) = (stableID, title, author, folder, kind)
        (self.chapterCount, self.totalSeconds, self.created, self.chapters) = (chapterCount, totalSeconds, created, chapters)
        self.cover = cover
        self.playableChapters = playableChapters ?? chapters
        self.genre = genre
        self.coverComing = coverComing
    }

    public var id: String { stableID.isEmpty ? "folder:" + folder.lastPathComponent : stableID }
    public var isSingleFile: Bool { kind == "single" }

    public func url(of chapter: LibraryChapter) -> URL { folder.appendingPathComponent(chapter.file) }
}

/// The library is the folders in it, each read from its manifest, or from its
/// files when the manifest is missing or damaged (library.py).
public enum LibraryListing {
    public static let audioSuffixes: Set<String> = ["mp3", "m4b", "m4a"]
    /// The names a book's cover may have, in the order they are looked for.
    public static let coverNames = ["cover.jpg", "cover.jpeg", "cover.png"]

    /// Every finished audiobook, newest first. Hidden folders are conversions still being written.
    public static func list(_ directory: URL) -> [LibraryBook] {
        let fm = FileManager.default
        let names = (try? fm.contentsOfDirectory(atPath: directory.path)) ?? []
        let books = names.filter { !$0.hasPrefix(".") }.sorted(by: pythonOrder)
            .map { directory.appendingPathComponent($0) }
            .filter { isDirectory($0) }
            .compactMap { folder in read(folder).map { (book: $0, mtime: modified(folder)) } }
        return books.sorted { ($0.book.created, $0.mtime) > ($1.book.created, $1.mtime) }.map(\.book)
    }

    /// One folder, or nil if it holds no audio.
    public static func read(_ folder: URL) -> LibraryBook? {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        // Foundation writes accented names decomposed; the Mac spells them composed.
        // Composed here so both devices name a chapter the same (the disk finds either).
        let audio = names.filter {
            let file = folder.appendingPathComponent($0)
            return audioSuffixes.contains(file.pathExtension.lowercased()) && isRegularFile(file)
        }.map(\.precomposedStringWithCanonicalMapping).sorted(by: chapterOrder)
        guard !audio.isEmpty else { return nil }
        let manifest = readManifest(folder)
        let cover = coverNames.first { names.contains($0) }.map { folder.appendingPathComponent($0) }
        return book(folder: folder, audio: audio, manifest: manifest,
                    created: string(manifest["created"]) == nil ? timestamp(of: folder) : "", cover: cover)
    }

    /// A book from its audio file names (composed, in order) and its manifest, however
    /// they were found: on disk, or in iCloud's index before anything is downloaded.
    public static func book(folder: URL, audio: [String], manifest: [String: Any], created fallback: String,
                            cover: URL? = nil) -> LibraryBook? {
        guard !audio.isEmpty else { return nil }
        return LibraryBook(
            stableID: string(manifest["id"]) ?? "",
            title: string(manifest["title"]) ?? folder.lastPathComponent,
            author: string(manifest["author"]) ?? "Unknown",
            folder: folder,
            kind: string(manifest["kind"]) ?? inferKind(audio),
            chapterCount: int(manifest["chapter_count"]) ?? audio.count,
            totalSeconds: double(manifest["total_seconds"]) ?? 0,
            created: string(manifest["created"]) ?? fallback,
            chapters: chapters(audio, described: manifest["chapters"] as? [Any] ?? []),
            cover: cover,
            playableChapters: joinedChapters(audio, described: manifest["chapters"] as? [Any] ?? [],
                                             kind: string(manifest["kind"]) ?? inferKind(audio)),
            genre: string(manifest["genre"]))
    }

    /// A joined book's chapters, all in its one file, as the manifest names them.
    private static func joinedChapters(_ audio: [String], described: [Any], kind: String) -> [LibraryChapter]? {
        guard kind == "single", audio.count == 1, !described.isEmpty else { return nil }
        return described.map { $0 as? [String: Any] ?? [:] }.enumerated().map { index, entry in
            LibraryChapter(title: string(entry["title"]) ?? "\(index + 1)",
                           seconds: ((double(entry["seconds"]) ?? 0) * 100).rounded() / 100, file: audio[0])
        }
    }

    /// Audio file names as the Mac orders and spells them.
    static func audioNames(_ names: [String]) -> [String] {
        names.filter { audioSuffixes.contains(($0 as NSString).pathExtension.lowercased()) }
            .map(\.precomposedStringWithCanonicalMapping).sorted(by: chapterOrder)
    }

    /// Titles and lengths from the manifest only when it describes the files on
    /// disk; a manifest listing another number of chapters is stale.
    private static func chapters(_ audio: [String], described: [Any]) -> [LibraryChapter] {
        let entries = described.count == audio.count ? described.map { $0 as? [String: Any] ?? [:] } : []
        return audio.enumerated().map { index, name in
            let entry = entries.indices.contains(index) ? entries[index] : [:]
            let stem = (name as NSString).deletingPathExtension
            return LibraryChapter(title: string(entry["title"]) ?? stem,
                                  seconds: ((double(entry["seconds"]) ?? 0) * 100).rounded() / 100,
                                  file: name)
        }
    }

    static func readManifest(_ folder: URL) -> [String: Any] {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(Manifest.fileName)),
              let object = try? JSONSerialization.jsonObject(with: data) else { return [:] }
        return object as? [String: Any] ?? [:]
    }

    private static func inferKind(_ audio: [String]) -> String {
        audio.count == 1 && audio[0].lowercased().hasSuffix(".m4b") ? "single" : "chapters"
    }

    /// When the book appeared, for a folder whose manifest does not say.
    private static func timestamp(of folder: URL) -> String {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        let times = names.map { folder.appendingPathComponent($0) }.filter(isRegularFile).map(modified)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ssxxx"
        return formatter.string(from: Date(timeIntervalSince1970: times.max() ?? modified(folder)))
    }

    // Python's `value or default`: an empty string, zero or a wrong type counts as missing.
    private static func string(_ value: Any?) -> String? { (value as? String).flatMap { $0.isEmpty ? nil : $0 } }
    private static func double(_ value: Any?) -> Double? {
        (value as? NSNumber).map(\.doubleValue).flatMap { $0 == 0 ? nil : $0 }
    }
    private static func int(_ value: Any?) -> Int? { (value as? NSNumber).map(\.intValue).flatMap { $0 == 0 ? nil : $0 } }

    /// Python sorts strings by code point; Swift's `<` does not.
    private static func pythonOrder(_ a: String, _ b: String) -> Bool {
        a.unicodeScalars.map(\.value).lexicographicallyPrecedes(b.unicodeScalars.map(\.value))
    }

    /// Numbered chapter files by their number, then the rest by name
    /// (library.chapter_order): `100` comes after `99`, where by name it would
    /// come before `11`.
    private static func chapterOrder(_ a: String, _ b: String) -> Bool {
        switch (leadingNumber(a), leadingNumber(b)) {
        case let (numberA?, numberB?) where numberA != numberB: numberA < numberB
        case (_?, nil): true
        case (nil, _?): false
        default: pythonOrder(a, b)
        }
    }

    private static func leadingNumber(_ name: String) -> Int? {
        Int(String(name.unicodeScalars.prefix { ("0"..."9").contains($0) }))
    }

    private static func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
    }

    private static func isRegularFile(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
    }

    private static func modified(_ url: URL) -> Double {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate?.timeIntervalSince1970 ?? 0
    }
}
