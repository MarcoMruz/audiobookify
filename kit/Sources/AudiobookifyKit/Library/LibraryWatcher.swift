import Foundation

/// The library, kept up to date as books are added or removed, here or on another device.
@MainActor
public protocol LibraryWatching: AnyObject {
    var books: [LibraryBook] { get }
    /// The first listing is in: an empty `books` now means an empty library, not one still coming.
    var hasLoaded: Bool { get }
    func state(of book: LibraryBook) -> DownloadState
    var onChange: (() -> Void)? { get set }
    func start()
    func refresh()
}

/// A library on this device only: everything is here, and the folder is watched.
@MainActor
public final class FolderWatcher: LibraryWatching {
    public private(set) var books: [LibraryBook] = []
    public private(set) var hasLoaded = false
    public var onChange: (() -> Void)?
    private let folder: URL
    private var source: DispatchSourceFileSystemObject?

    public init(folder: URL) { self.folder = folder }

    public func state(of book: LibraryBook) -> DownloadState { .here }

    public func start() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let descriptor = open(folder.path, O_EVTONLY)
        if descriptor >= 0 {
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
            source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.refresh() } }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            self.source = source
        }
        refresh()
    }

    public func refresh() {
        books = LibraryListing.list(folder)
        hasLoaded = true
        onChange?()
    }
}

/// The library in iCloud Drive, from iCloud's own index.
@MainActor
public final class CloudWatcher: LibraryWatching {
    public private(set) var books: [LibraryBook] = []
    /// After iCloud's index has gathered once; before that, it has said nothing about the library.
    public private(set) var hasLoaded = false
    public var onChange: (() -> Void)?
    private var states: [String: DownloadState] = [:]
    private let library: URL
    private let query = NSMetadataQuery()
    private var observers: [NSObjectProtocol] = []

    public init(library: URL) { self.library = library }

    public func state(of book: LibraryBook) -> DownloadState { states[book.id] ?? .inCloud }

    public func start() {
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        query.predicate = NSPredicate(format: "%K LIKE '*'", NSMetadataItemFSNameKey)
        let center = NotificationCenter.default
        observers = [NSNotification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate].map { name in
            center.addObserver(forName: name, object: query, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    if name == .NSMetadataQueryDidFinishGathering { self?.hasLoaded = true }
                    self?.refresh()
                }
            }
        }
        query.start()
    }

    public func refresh() {
        query.disableUpdates()
        let items = (query.results as? [NSMetadataItem] ?? []).compactMap(Self.item)
        query.enableUpdates()
        (CloudIndex.manifestsToFetch(items) + CloudIndex.coversToFetch(items))
            .forEach { try? FileManager.default.startDownloadingUbiquitousItem(at: $0) }
        let listed = CloudIndex.books(from: items, in: library, manifest: { LibraryListing.readManifest($0) })
        books = listed.map(\.book)
        states = Dictionary(listed.map { ($0.book.id, $0.state) }, uniquingKeysWith: { first, _ in first })
        onChange?()
    }

    static func item(_ item: NSMetadataItem) -> CloudItem? {
        guard let url = item.value(forAttribute: NSMetadataItemURLKey) as? URL else { return nil }
        let status = item.value(forAttribute: NSMetadataUbiquitousItemDownloadingStatusKey) as? String
        return CloudItem(url: url,
                         isDownloaded: status == NSMetadataUbiquitousItemDownloadingStatusCurrent
                             || status == NSMetadataUbiquitousItemDownloadingStatusDownloaded,
                         isDownloading: item.value(forAttribute: NSMetadataUbiquitousItemIsDownloadingKey) as? Bool ?? false,
                         percent: item.value(forAttribute: NSMetadataUbiquitousItemPercentDownloadedKey) as? Double ?? 0,
                         isCurrent: status == NSMetadataUbiquitousItemDownloadingStatusCurrent)
    }
}
