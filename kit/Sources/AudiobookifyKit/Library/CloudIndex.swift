import Foundation

/// Whether a book's audio is on this device.
public enum DownloadState: Equatable, Sendable {
    case here, inCloud, downloading(Double)
}

/// What the library needs to know about one file iCloud reports.
public struct CloudItem: Equatable, Sendable {
    public let url: URL
    public let isDownloaded: Bool
    public let isDownloading: Bool
    /// 0...100, as iCloud reports it.
    public let percent: Double
    /// The newest version is here. A downloaded file iCloud has a newer version of is not.
    public let isCurrent: Bool

    public init(url: URL, isDownloaded: Bool, isDownloading: Bool, percent: Double, isCurrent: Bool? = nil) {
        (self.url, self.isDownloaded, self.isDownloading, self.percent) = (url, isDownloaded, isDownloading, percent)
        self.isCurrent = isCurrent ?? isDownloaded
    }
}

/// The library as iCloud's index describes it. On the iPhone a file not yet
/// downloaded is only a hidden placeholder on disk, so a book whose audio is
/// still in iCloud is invisible to a directory listing; the index has its real
/// names and states.
public enum CloudIndex {
    public static func books(from items: [CloudItem], in library: URL,
                             manifest: (URL) -> [String: Any]) -> [(book: LibraryBook, state: DownloadState)] {
        let byFolder = Dictionary(grouping: items.compactMap { item in bookFolder(of: item, in: library).map { ($0, item) } },
                                  by: \.0).mapValues { $0.map(\.1) }
        let listed = byFolder.compactMap { folderName, folderItems -> (book: LibraryBook, state: DownloadState)? in
            let folder = library.appendingPathComponent(folderName)
            let audio = folderItems.filter { LibraryListing.audioSuffixes.contains($0.url.pathExtension.lowercased()) }
            // A manifest still in iCloud is not read: reading it would wait for the download.
            let manifestHere = folderItems.contains { $0.url.lastPathComponent == Manifest.fileName && $0.isDownloaded }
            let described = manifestHere ? manifest(folder) : [:]
            let cover = folderItems.first { LibraryListing.coverNames.contains($0.url.lastPathComponent) && $0.isDownloaded }
                .map { folder.appendingPathComponent($0.url.lastPathComponent) }
            guard let found = LibraryListing.book(folder: folder, audio: LibraryListing.audioNames(audio.map(\.url.lastPathComponent)),
                                                  manifest: described, created: "", cover: cover) else { return nil }
            // The manifest knows how many chapter files there are; files still arriving are not yet
            // reported. A joined book is one file whatever its chapters, so it expects one.
            let listed = found.isSingleFile ? 1 : (described["chapters"] as? [Any])?.count ?? 0
            let expected = max(listed, audio.count)
            let coverComing = cover == nil && folderItems.contains { LibraryListing.coverNames.contains($0.url.lastPathComponent) }
            let book = Self.book(found, chapterCount: max(expected, found.chapterCount), coverComing: coverComing)
            return (book, state(of: audio, expected: expected))
        }
        return listed.sorted { ($0.book.created, $1.book.folder.lastPathComponent) > ($1.book.created, $0.book.folder.lastPathComponent) }
    }

    /// Manifests are small and carry the titles, so they are always fetched.
    /// Covers are small, and every row shows one, so they are fetched too.
    public static func coversToFetch(_ items: [CloudItem]) -> [URL] {
        items.filter { LibraryListing.coverNames.contains($0.url.lastPathComponent) && !$0.isDownloaded }.map(\.url)
    }

    public static func manifestsToFetch(_ items: [CloudItem]) -> [URL] {
        items.filter { $0.url.lastPathComponent == Manifest.fileName && !$0.isDownloaded }.map(\.url)
    }

    /// The book folder an item sits in, directly under the library; hidden folders are
    /// conversions still being written.
    private static func bookFolder(of item: CloudItem, in library: URL) -> String? {
        let parts = comparable(item.url)
        let base = comparable(library)
        guard parts.count == base.count + 2, Array(parts.prefix(base.count)) == base else { return nil }
        let folder = parts[base.count].precomposedStringWithCanonicalMapping
        return folder.hasPrefix(".") ? nil : folder
    }

    private static func state(of audio: [CloudItem], expected: Int) -> DownloadState {
        let missing = expected - audio.count
        if missing == 0 && audio.allSatisfy(\.isDownloaded) { return .here }
        guard audio.contains(where: \.isDownloading) else { return .inCloud }
        let done = audio.map { $0.isDownloaded ? 1.0 : $0.isDownloading ? $0.percent / 100 : 0 }
        return .downloading(done.reduce(0, +) / Double(max(expected, 1)))
    }

    /// iCloud may report a path through /private while the container is given without
    /// it, or the reverse (/var is /private/var); compared without the prefix.
    private static func comparable(_ url: URL) -> [String] {
        let parts = url.standardizedFileURL.pathComponents
        return parts.count > 1 && parts[1] == "private" ? [parts[0]] + parts.dropFirst(2) : parts
    }

    private static func book(_ book: LibraryBook, chapterCount: Int, coverComing: Bool) -> LibraryBook {
        LibraryBook(stableID: book.stableID, title: book.title, author: book.author, folder: book.folder, kind: book.kind,
                    chapterCount: chapterCount, totalSeconds: book.totalSeconds, created: book.created, chapters: book.chapters,
                    cover: book.cover, playableChapters: book.playableChapters, genre: book.genre, coverComing: coverComing)
    }
}

/// Fetching a book's audio from iCloud, and giving the space back.
public enum CloudFiles {
    public static func download(_ book: LibraryBook) throws {
        try book.chapters.forEach { try FileManager.default.startDownloadingUbiquitousItem(at: book.url(of: $0)) }
    }

    /// The audio goes; the manifest stays, so the book stays listed.
    public static func removeDownload(_ book: LibraryBook) throws {
        try book.chapters.forEach { try FileManager.default.evictUbiquitousItem(at: book.url(of: $0)) }
    }
}
