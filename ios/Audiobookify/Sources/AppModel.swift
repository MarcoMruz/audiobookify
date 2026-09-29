import AudiobookifyKit
import Foundation
import Observation
import UniformTypeIdentifiers

protocol VoiceInstalling: Sendable {
    func isInstalled(language: String) -> Bool
    func install(language: String, progress: @escaping @Sendable (Int64, Int64?) -> Void) async throws
}

extension VoiceInstaller: VoiceInstalling {}

enum SetupState: Equatable {
    case checking, downloading(done: Int64, total: Int64?), failed(message: String, suggestion: String), ready
}

/// Everything the screens show, and everything they can ask for.
@MainActor
@Observable
final class AppModel {
    private(set) var setup: SetupState = .checking
    let paths: AppPaths
    let installer: VoiceInstalling
    let queue: ConversionQueue
    let listening: ListeningStore
    let player: PhonePlayer

    init(paths: AppPaths, installer: VoiceInstalling, run: ConversionQueue.Run? = nil, listening: ListeningStore? = nil) {
        self.paths = paths
        self.installer = installer
        self.listening = listening ?? ListeningStore(local: DefaultsShelf(), cloud: CloudShelf())
        player = PhonePlayer(positions: self.listening)
        let narrator = Converter.onDeviceNarrator(voices: paths.voices)
        let convert: ConversionQueue.Run = run ?? { request, progress in
            try await Converter(library: paths.library, workingRoot: paths.working, narrator: narrator)
                .convert(request, progress: progress)
        }
        queue = ConversionQueue(run: { request, progress in
            defer { if let source = request.source { try? FileManager.default.removeItem(at: source.deletingLastPathComponent()) } }
            return try await convert(request, progress)
        })
        queue.onFinished = { [weak self] _ in self?.refreshLibrary() }
        Self.clearLeftovers(paths)
        refreshLibrary()
    }

    /// No conversion outlives the app in this milestone, so whatever a conversion or
    /// an opened book left behind when iOS ended the app is removed at launch.
    private static func clearLeftovers(_ paths: AppPaths) {
        let fm = FileManager.default
        [paths.working, paths.inbox, paths.mailInbox].forEach { try? fm.removeItem(at: $0) }
        try? fm.createDirectory(at: paths.working, withIntermediateDirectories: true)
        // Half-made audio is never worth backing up.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var working = paths.working
        try? working.setResourceValues(values)
    }

    /// First run: the Slovak voice, with its megabytes. Afterwards: straight in.
    func prepare() async {
        guard !installer.isInstalled(language: Language.slovak) else { setup = .ready; return }
        setup = .downloading(done: 0, total: nil)
        do {
            try await fetchVoice(Language.slovak) { [weak self] done, total in
                guard case .downloading = self?.setup else { return }
                self?.setup = .downloading(done: done, total: total)
            }
            setup = .ready
        } catch let error as PlainError {
            setup = .failed(message: error.message, suggestion: error.suggestion)
        } catch {
            setup = .failed(message: ConversionError.voiceMissing.message, suggestion: ConversionError.voiceMissing.suggestion)
        }
    }

    var draft: BookDraft?
    var problem: Problem?
    private(set) var isOpening = false
    private(set) var voiceDownload: (done: Int64, total: Int64?)?

    /// A book from Files or another app. Read from a private copy: the original
    /// may vanish (Mail attachments do), and reading happens off the main thread.
    func open(_ url: URL) async {
        discardDraft()
        isOpening = true
        defer { isOpening = false }
        do {
            let copy = try copyIntoInbox(url)
            do {
                let book = try await Task.detached { try Reader.read(copy) }.value
                draft = BookDraft(source: copy, book: book)
            } catch {
                try? FileManager.default.removeItem(at: copy.deletingLastPathComponent())
                throw error
            }
        } catch {
            problem = Problem(error)
        }
    }

    func discardDraft() {
        if let draft { try? FileManager.default.removeItem(at: draft.source.deletingLastPathComponent()) }
        draft = nil
    }

    /// Queue the book. A language whose voice is not here yet is fetched first,
    /// with its megabytes; without a connection, her choices stay as they were.
    func make() async {
        guard let draft, draft.canMake else { return }
        if !installer.isInstalled(language: draft.language) {
            voiceDownload = (0, nil)
            defer { voiceDownload = nil }
            do {
                try await fetchVoice(draft.language) { [weak self] done, total in
                    if self?.voiceDownload != nil { self?.voiceDownload = (done, total) }
                }
            } catch {
                // Only her current book hears about it; one she moved on from stays quiet.
                if self.draft?.source == draft.source { problem = Problem(error) }
                return
            }
            // She chose a different book while the voice came in: this one is not made.
            guard self.draft?.source == draft.source else { return }
        }
        queue.add(draft.request())
        self.draft = nil
    }

    /// One download per voice at a time, however many books are waiting for it.
    private var fetching: [String: Task<Void, Error>] = [:]

    private func fetchVoice(_ language: String, progress: @escaping @MainActor (Int64, Int64?) -> Void) async throws {
        let task = fetching[language] ?? Task { [installer] in
            try await installer.install(language: language) { done, total in
                Task { @MainActor in progress(done, total) }
            }
        }
        fetching[language] = task
        defer { if fetching[language] == task { fetching[language] = nil } }
        try await task.value
    }

    private func copyIntoInbox(_ url: URL) throws -> URL {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let folder = paths.inbox.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appendingPathComponent(url.lastPathComponent)
        try FileManager.default.copyItem(at: url, to: copy)
        // Mail and other apps deliver "Open in" copies into Documents/Inbox, which is
        // her library in Files; it must not collect them.
        if url.standardizedFileURL.path.hasPrefix(paths.mailInbox.standardizedFileURL.path + "/") {
            try? FileManager.default.removeItem(at: url)
        }
        return copy
    }

    private(set) var library: [LibraryBook] = []

    /// While a book is made or a voice comes in: a locked phone would stop both.
    var keepsScreenAwake: Bool {
        if case .downloading = setup { return true }
        return queue.isConverting || voiceDownload != nil
    }

    var importTypes: [UTType] {
        [.pdf, UTType("org.idpf.epub-container"), UTType(filenameExtension: "md"), UTType(filenameExtension: "markdown")]
            .compactMap { $0 }
    }

    func refreshLibrary() { library = LibraryListing.list(paths.library) }
}
