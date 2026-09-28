import Foundation
import Observation

/// Somewhere a record can be kept: this Mac's own settings, or iCloud.
protocol ListeningShelf: AnyObject {
    func data(forKey key: String) -> Data?
    func set(_ data: Data, forKey key: String)
    var keys: [String] { get }
}

/// Favourites and finished chapters, kept on this Mac and shared through iCloud.
///
/// This Mac's copy is the one that is read, so everything works offline and
/// without an iCloud account. iCloud is a mirror: every change is handed to it,
/// and changes made on another Mac are merged in -- the later change winning.
@MainActor
@Observable
final class ListeningStore {
    private(set) var records: [String: ListeningRecord] = [:]

    @ObservationIgnored private let local: ListeningShelf
    @ObservationIgnored private let cloud: ListeningShelf
    @ObservationIgnored private let now: () -> Double

    init(local: ListeningShelf, cloud: ListeningShelf,
         now: @escaping () -> Double = { Date().timeIntervalSince1970 }) {
        self.local = local
        self.cloud = cloud
        self.now = now
        records = Self.read(local)
        cloudChanged(keys: cloud.keys.filter { $0.hasPrefix("book:") })
        // Anything kept here that iCloud has not got -- saved before iCloud was
        // switched on, or a write that did not reach it -- is handed over now.
        // Data this version cannot read is left alone: a newer version on
        // another Mac may have written it.
        records.filter { cloud.data(forKey: $0.key) == nil }
            .forEach { cloud.set($0.value.encoded(), forKey: $0.key) }
    }

    func isFavourite(_ book: SidecarEvent.Library.Book) -> Bool {
        record(for: book).isFavourite
    }

    func isFinished(_ book: SidecarEvent.Library.Book) -> Bool {
        record(for: book).isFinished(book)
    }

    func isFinished(chapter file: String, of book: SidecarEvent.Library.Book) -> Bool {
        record(for: book).isFinished(chapter: file)
    }

    func setFavourite(_ favourite: Bool, for book: SidecarEvent.Library.Book) {
        save(record(for: book).favouriting(favourite, at: now()), for: book)
    }

    func setFinished(_ finished: Bool, for book: SidecarEvent.Library.Book) {
        let record = record(for: book)
        save(finished ? record.finishingBook(book, at: now())
                      : record.unfinishingBook(book, at: now()), for: book)
    }

    func setFinished(_ finished: Bool, chapter file: String,
                     of book: SidecarEvent.Library.Book) {
        let record = record(for: book)
        save(finished ? record.finishing(chapter: file, at: now())
                      : record.unfinishing(chapter: file, at: now()), for: book)
    }

    /// Listening reached the end of a chapter.
    func finished(chapter file: String, of book: SidecarEvent.Library.Book) {
        guard !isFinished(chapter: file, of: book) else { return }
        setFinished(true, chapter: file, of: book)
    }

    /// Another Mac changed these records. They are merged thing by thing; what
    /// this Mac knows that the other did not goes back to iCloud. Damaged data
    /// is ignored.
    func cloudChanged(keys: [String]) {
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

    private func record(for book: SidecarEvent.Library.Book) -> ListeningRecord {
        records[ListeningKey.book(book)] ?? ListeningRecord()
    }

    private func save(_ record: ListeningRecord, for book: SidecarEvent.Library.Book) {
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

/// This Mac: the app's own settings, under a prefix of its own.
final class LocalShelf: ListeningShelf {
    private let defaults = UserDefaults.standard
    private let prefix = "listening."

    func data(forKey key: String) -> Data? { defaults.data(forKey: prefix + key) }
    func set(_ data: Data, forKey key: String) { defaults.set(data, forKey: prefix + key) }
    var keys: [String] {
        defaults.dictionaryRepresentation().keys
            .filter { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) }
    }
}

/// iCloud's key-value store: made for small settings like these, and synced by
/// the system in the background. Without the iCloud entitlement, or without an
/// iCloud account, it simply keeps nothing -- and this Mac's copy carries on.
final class CloudShelf: ListeningShelf {
    private let store = NSUbiquitousKeyValueStore.default

    func data(forKey key: String) -> Data? { store.data(forKey: key) }
    func set(_ data: Data, forKey key: String) { store.set(data, forKey: key) }
    var keys: [String] { Array(store.dictionaryRepresentation.keys) }

    /// Calls back with the changed keys whenever another Mac's changes arrive.
    ///
    /// A different iCloud account signing in is merged like any other change:
    /// what this Mac has is kept, not thrown away, because losing the reader's
    /// marks is worse than sharing them with the account she switched to. Being
    /// over iCloud's size limit is only logged -- this Mac's copy is complete.
    func watch(_ changed: @escaping @MainActor ([String]) -> Void) -> NSObjectProtocol {
        let observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: store, queue: .main
        ) { note in
            let reason = note.userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] as? Int
            if reason == NSUbiquitousKeyValueStoreQuotaViolationChange {
                NSLog("Audiobookify: iCloud storage is full; listening marks are kept on this Mac only")
            }
            let keys = note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? []
            MainActor.assumeIsolated { changed(keys) }
        }
        store.synchronize()
        return observer
    }
}
