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

    public init(url: URL, isDownloaded: Bool, isDownloading: Bool, percent: Double) {
        (self.url, self.isDownloaded, self.isDownloading, self.percent) = (url, isDownloaded, isDownloading, percent)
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
            guard let book = LibraryListing.book(folder: folder, audio: LibraryListing.audioNames(audio.map(\.url.lastPathComponent)),
                                                 manifest: manifest(folder), created: "") else { return nil }
            return (book, state(of: audio))
        }
        return listed.sorted { ($0.book.created, $1.book.folder.lastPathComponent) > ($1.book.created, $0.book.folder.lastPathComponent) }
    }

    /// Manifests are small and carry the titles, so they are always fetched.
    public static func manifestsToFetch(_ items: [CloudItem]) -> [URL] {
        items.filter { $0.url.lastPathComponent == Manifest.fileName && !$0.isDownloaded }.map(\.url)
    }

    /// The book folder an item sits in, directly under the library; hidden folders are
    /// conversions still being written.
    private static func bookFolder(of item: CloudItem, in library: URL) -> String? {
        let parts = item.url.standardizedFileURL.pathComponents
        let base = library.standardizedFileURL.pathComponents
        guard parts.count == base.count + 2, Array(parts.prefix(base.count)) == base else { return nil }
        let folder = parts[base.count].precomposedStringWithCanonicalMapping
        return folder.hasPrefix(".") ? nil : folder
    }

    private static func state(of audio: [CloudItem]) -> DownloadState {
        if audio.allSatisfy(\.isDownloaded) { return .here }
        guard audio.contains(where: \.isDownloading) else { return .inCloud }
        let done = audio.map { $0.isDownloaded ? 1.0 : $0.isDownloading ? $0.percent / 100 : 0 }
        return .downloading(done.reduce(0, +) / Double(audio.count))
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
