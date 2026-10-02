import Foundation

/// One `.requests/<id>/` folder: the names iCloud lists, and those already on this device.
public struct RequestFolder: Equatable, Sendable {
    public let id: String
    public let url: URL
    public let downloaded: Set<String>
    public let present: Set<String>

    public init(id: String, url: URL, downloaded: Set<String>, present: Set<String>) {
        (self.id, self.url, self.downloaded, self.present) = (id, url, downloaded, present)
    }

    public var facts: RequestFolderFacts {
        RequestFolderFacts(hasRequest: downloaded.contains(HandOff.requestFile), hasFailure: downloaded.contains(HandOff.failedFile),
                           hasReturn: downloaded.contains(HandOff.returnedFile))
    }

    public func snapshot() -> HandOffSnapshot {
        func read<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
            downloaded.contains(name) ? HandOff.read(type, named: name, in: url) : nil
        }
        return HandOffSnapshot(request: read(HandOffRequest.self, HandOff.requestFile),
                               claim: read(HandOffClaim.self, HandOff.claimFile),
                               failure: read(HandOffFailure.self, HandOff.failedFile),
                               returned: downloaded.contains(HandOff.returnedFile))
    }
}

public enum RequestIndex {
    public static func folders(from items: [CloudItem], in library: URL) -> [String: RequestFolder] {
        let placed = items.compactMap { item in place(of: item, in: library).map { (id: $0.id, name: $0.name, item: item) } }
        return Dictionary(grouping: placed, by: \.id).mapValues { entries in
            let id = entries[0].id
            return RequestFolder(id: id, url: HandOff.folder(for: id, in: library),
                                 downloaded: Set(entries.filter(\.item.isDownloaded).map(\.name)),
                                 present: Set(entries.map(\.name)))
        }
    }

    /// The records are tiny and fetched whenever iCloud has a newer version: claim.json changes every
    /// half minute, and iCloud does not bring a new version of a downloaded file unless asked.
    /// The book is fetched only by the Mac, which makes it.
    public static func toFetch(_ items: [CloudItem], in library: URL, books: Bool) -> [URL] {
        let records: Set<String> = [HandOff.requestFile, HandOff.claimFile, HandOff.failedFile, HandOff.returnedFile]
        return items.filter { item in
            guard let place = place(of: item, in: library) else { return false }
            return records.contains(place.name) ? !item.isCurrent : books && !item.isDownloaded
        }.map(\.url)
    }

    /// `.requests/<id>/<name>` directly under the library; anything else is not a request file.
    private static func place(of item: CloudItem, in library: URL) -> (id: String, name: String)? {
        let parts = comparable(item.url), base = comparable(library)
        guard parts.count == base.count + 3, Array(parts.prefix(base.count)) == base,
              parts[base.count] == HandOff.folderName else { return nil }
        return (parts[base.count + 1], parts[base.count + 2].precomposedStringWithCanonicalMapping)
    }

    /// As CloudIndex: iCloud may report a path with or without /private.
    private static func comparable(_ url: URL) -> [String] {
        let parts = url.standardizedFileURL.pathComponents
        return parts.count > 1 && parts[1] == "private" ? [parts[0]] + parts.dropFirst(2) : parts
    }
}

@MainActor
public protocol RequestWatching: AnyObject {
    var folders: [String: RequestFolder] { get }
    var onChange: (() -> Void)? { get set }
    func start()
    func refresh()
}

/// The request folders as iCloud's index lists them.
@MainActor
public final class CloudRequestWatcher: RequestWatching {
    public private(set) var folders: [String: RequestFolder] = [:]
    public var onChange: (() -> Void)?
    private let library: URL
    private let fetchBooks: Bool
    private let query = NSMetadataQuery()
    private var observers: [NSObjectProtocol] = []

    public init(library: URL, fetchBooks: Bool) { (self.library, self.fetchBooks) = (library, fetchBooks) }

    public func start() {
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        query.predicate = NSPredicate(format: "%K CONTAINS %@", NSMetadataItemPathKey, "/\(HandOff.folderName)/")
        observers = [NSNotification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate].map { name in
            NotificationCenter.default.addObserver(forName: name, object: query, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
        query.start()
    }

    public func refresh() {
        query.disableUpdates()
        let items = (query.results as? [NSMetadataItem] ?? []).compactMap(CloudWatcher.item)
        query.enableUpdates()
        RequestIndex.toFetch(items, in: library, books: fetchBooks)
            .forEach { try? FileManager.default.startDownloadingUbiquitousItem(at: $0) }
        folders = RequestIndex.folders(from: items, in: library)
        onChange?()
    }
}

/// Request folders on a plain disk: every file is here. For tests and a library off iCloud.
@MainActor
public final class FolderRequestWatcher: RequestWatching {
    public private(set) var folders: [String: RequestFolder] = [:]
    public var onChange: (() -> Void)?
    private let library: URL

    public init(library: URL) { self.library = library }

    public func start() { refresh() }

    public func refresh() {
        let ids = ComposedNames.namesOnDisk(in: HandOff.folder(in: library))
        folders = Dictionary(uniqueKeysWithValues: ids.map { id in
            let url = HandOff.folder(for: id, in: library)
            let names = Set(ComposedNames.namesOnDisk(in: url))
            return (id, RequestFolder(id: id, url: url, downloaded: names, present: names))
        })
        onChange?()
    }
}
