import Foundation
import Observation

/// Somewhere a record can be kept: this device's own settings, or iCloud.
public protocol ListeningShelf: AnyObject {
    func data(forKey key: String) -> Data?
    func set(_ data: Data, forKey key: String)
    var keys: [String] { get }
}

/// Favourites, finished chapters and where she stopped, kept on this device and shared through iCloud.
///
/// This device's copy is the one that is read, so everything works offline and
/// without an iCloud account. iCloud is a mirror: every change is handed to it,
/// and changes made on another device are merged in -- the later change winning.
@MainActor
@Observable
public final class ListeningStore {
    public private(set) var records: [String: ListeningRecord] = [:]

    @ObservationIgnored private let local: ListeningShelf
    @ObservationIgnored private let cloud: ListeningShelf
    @ObservationIgnored private let now: () -> Double

    public init(local: ListeningShelf, cloud: ListeningShelf,
         now: @escaping () -> Double = { Date().timeIntervalSince1970 }) {
        self.local = local
        self.cloud = cloud
        self.now = now
        records = Self.read(local)
        cloudChanged(keys: cloud.keys.filter { $0.hasPrefix("book:") })
        // Anything kept here that iCloud has not got -- saved before iCloud was
        // switched on, or a write that did not reach it -- is handed over now.
        // Data this version cannot read is left alone: a newer version on
        // another device may have written it.
        records.filter { cloud.data(forKey: $0.key) == nil }
            .forEach { cloud.set($0.value.encoded(), forKey: $0.key) }
    }

    public func isFavourite(_ book: ListenableBook) -> Bool {
        record(for: book).isFavourite
    }

    public func isFinished(_ book: ListenableBook) -> Bool {
        record(for: book).isFinished(book)
    }

    public func isFinished(chapter file: String, of book: ListenableBook) -> Bool {
        record(for: book).isFinished(chapter: file)
    }

    public func setFavourite(_ favourite: Bool, for book: ListenableBook) {
        save(record(for: book).favouriting(favourite, at: now()), for: book)
    }

    public func setFinished(_ finished: Bool, for book: ListenableBook) {
        let record = record(for: book)
        save(finished ? record.finishingBook(book, at: now())
                      : record.unfinishingBook(book, at: now()), for: book)
    }

    public func setFinished(_ finished: Bool, chapter file: String,
                     of book: ListenableBook) {
        let record = record(for: book)
        save(finished ? record.finishing(chapter: file, at: now())
                      : record.unfinishing(chapter: file, at: now()), for: book)
    }

    /// Listening reached the end of a chapter.
    public func finished(chapter file: String, of book: ListenableBook) {
        guard !isFinished(chapter: file, of: book) else { return }
        setFinished(true, chapter: file, of: book)
    }

    public func position(for book: ListenableBook) -> ResumePosition? { record(for: book).position }

    /// The genre she put the book on, or nil for the one it was made with.
    public func chosenGenre(for book: ListenableBook) -> String? { record(for: book).genre }

    public func setGenre(_ genre: String?, for book: ListenableBook) {
        save(record(for: book).choosingGenre(genre, at: now()), for: book)
    }

    /// A place, or nil when the book was finished: cleared on every device.
    public func setPosition(_ position: ResumePosition?, for book: ListenableBook) {
        save(record(for: book).placing(position, at: position?.at ?? now()), for: book)
    }

    /// Another device changed these records. They are merged thing by thing; what
    /// this device knows that the other did not goes back to iCloud. Damaged data
    /// is ignored.
    public func cloudChanged(keys: [String]) {
        keys.forEach(mergeFromCloud)
    }

    private func mergeFromCloud(_ key: String) {
        guard let data = cloud.data(forKey: key),
              let incoming = ListeningRecord.decode(data) else { return }
        let merged = (records[key] ?? ListeningRecord()).merged(with: incoming)
        if merged != records[key] {
            records[key] = merged
            local.set(merged.encoded(), forKey: key)
        }
        if merged != incoming { cloud.set(merged.encoded(), forKey: key) }
    }

    private func record(for book: ListenableBook) -> ListeningRecord {
        records[ListeningKey.book(book)] ?? ListeningRecord()
    }

    private func save(_ record: ListeningRecord, for book: ListenableBook) {
        let key = ListeningKey.book(book)
        records[key] = record
        let data = record.encoded()
        local.set(data, forKey: key)
        cloud.set(data, forKey: key)
    }

    private static func read(_ shelf: ListeningShelf) -> [String: ListeningRecord] {
        Dictionary(uniqueKeysWithValues: shelf.keys.compactMap { key in
            shelf.data(forKey: key).flatMap(ListeningRecord.decode).map { (key, $0) }
        })
    }
}

// MARK: - the two real shelves

/// This device: the app's own settings, under a prefix of its own.
public final class DefaultsShelf: ListeningShelf {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    private let prefix = "listening."

    public func data(forKey key: String) -> Data? { defaults.data(forKey: prefix + key) }
    public func set(_ data: Data, forKey key: String) { defaults.set(data, forKey: prefix + key) }
    public var keys: [String] {
        defaults.dictionaryRepresentation().keys
            .filter { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) }
    }
}

/// iCloud's key-value store: made for small settings like these, and synced by
/// the system in the background. Without the iCloud entitlement, or without an
/// iCloud account, it simply keeps nothing -- and this device's copy carries on.
public final class CloudShelf: ListeningShelf {
    private let store = NSUbiquitousKeyValueStore.default

    public init() {}

    public func data(forKey key: String) -> Data? { store.data(forKey: key) }
    public func set(_ data: Data, forKey key: String) { store.set(data, forKey: key) }
    public var keys: [String] { Array(store.dictionaryRepresentation.keys) }

    /// Calls back with the changed keys whenever another device's changes arrive.
    ///
    /// A different iCloud account signing in is merged like any other change:
    /// what this device has is kept, not thrown away, because losing the reader's
    /// marks is worse than sharing them with the account she switched to. Being
    /// over iCloud's size limit is only logged -- this device's copy is complete.
    public func watch(_ changed: @escaping @MainActor ([String]) -> Void) -> NSObjectProtocol {
        let observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: store, queue: .main
        ) { note in
            let reason = note.userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] as? Int
            if reason == NSUbiquitousKeyValueStoreQuotaViolationChange {
                NSLog("Audiobookify: iCloud storage is full; listening marks are kept on this device only")
            }
            let keys = note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? []
            MainActor.assumeIsolated { changed(keys) }
        }
        store.synchronize()
        return observer
    }
}

/// A shelf in memory, for tests and previews.
public final class MemoryShelf: ListeningShelf {
    public private(set) var values: [String: Data] = [:]
    public init() {}
    public func data(forKey key: String) -> Data? { values[key] }
    public func set(_ data: Data, forKey key: String) { values[key] = data }
    public var keys: [String] { Array(values.keys) }
}

/// What the players need from the store: where she stopped in a book.
@MainActor
public protocol PositionKeeping: AnyObject {
    func position(for book: ListenableBook) -> ResumePosition?
    func setPosition(_ position: ResumePosition?, for book: ListenableBook)
}

extension ListeningStore: PositionKeeping {}
