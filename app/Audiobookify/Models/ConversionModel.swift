import Foundation
import Observation

/// Reading speed, as the reader sees it. The engine's own number never appears.
enum ReadingSpeed: String, CaseIterable, Identifiable, Sendable {
    case slower, normal, faster

    var id: String { rawValue }

    var label: String {
        switch self {
        case .slower: "Slower"
        case .normal: "Normal"
        case .faster: "Faster"
        }
    }
}

/// The language the book is read in.
enum BookLanguage: String, CaseIterable, Identifiable, Sendable {
    case slovak = "sk"
    case english = "en"

    init(code: String) {
        self = BookLanguage(rawValue: code) ?? .english
    }

    var id: String { rawValue }

    var label: String {
        switch self {
        case .slovak: "Slovak"
        case .english: "English"
        }
    }
}

/// How the finished audiobook is delivered.
enum OutputStyle: String, CaseIterable, Identifiable, Sendable {
    case separateChapters, singleFile

    var id: String { rawValue }

    var label: String {
        switch self {
        case .separateChapters: "One file per chapter"
        case .singleFile: "Join into one file"
        }
    }

    var explanation: String {
        switch self {
        case .separateChapters:
            "One audio file for each chapter you chose. Works on any phone or music player."
        case .singleFile:
            "Everything you chose in one file that remembers your place. Best for iPhone."
        }
    }
}

/// Everything the window can be showing.
/// What the detail pane shows when no library item is selected.
///
/// There is no longer a "converting" or "finished" screen: a conversion is a
/// job in the sidebar, so the window stays free for the reader to queue another
/// book or look through the library while it runs.
enum Screen: Equatable {
    case settingUp(SetupState)
    case waitingForBook
    case bookReady(SidecarEvent.BookSummary)
    case problem(PlainError)
}

/// The one-time first-run download. Worth a real bar rather than a spinner:
/// the voice is tens of megabytes, and on a slow connection an indeterminate
/// spinner is indistinguishable from a hung app.
struct SetupState: Equatable {
    var headline: String
    var detail: String = ""
    var fraction: Double?

    static let starting = SetupState(headline: "Starting up")
    static let fetching = SetupState(
        headline: "Getting the voice ready",
        detail: "This happens once. It can be used offline afterwards.")
}

@MainActor
@Observable
final class ConversionModel {
    private(set) var screen: Screen = .settingUp(.starting)
    private(set) var voicesReady = false
    private(set) var library: [SidecarEvent.Library.Book] = []
    /// Conversions in flight or recently finished, in the order they were
    /// started. Replaced by id as the converter reports each change.
    private(set) var jobs: [ConversionJob] = []
    /// Which audiobook the sidebar has selected. `nil` means "make a new one",
    /// which is what the reader sees on a first run with an empty library.
    var selected: SidecarEvent.Library.Book?

    var speed: ReadingSpeed = .normal
    var outputStyle: OutputStyle = .separateChapters

    /// Which voice reads the book. Detection sets this; the reader can correct
    /// it. A wrong language is not a small error - it reads the entire book in
    /// the wrong accent and mispronounces almost every word - and until now
    /// there was no way to fix it from the app.
    var spokenLanguage: BookLanguage = .english

    /// Set when a zip has been prepared for sharing; the view picks it up and
    /// opens the share sheet, then clears it.
    var shareRequest: URL?

    /// Which chapters are ticked. Everything is ticked when a book is opened,
    /// because converting the whole book is what almost everyone wants and
    /// starting from an empty list would make the common case the most work.
    private(set) var chosenChapters: Set<Int> = []
    private(set) var allChapters: [SidecarEvent.ChapterSummary] = []

    var canConvert: Bool { !chosenChapters.isEmpty }

    /// Books a worker is actually reading right now.
    var activeJobs: [ConversionJob] { jobs.filter { $0.state.isRunning } }
    /// Books queued behind them, in the order they will be made.
    var waitingJobs: [ConversionJob] {
        jobs.filter(\.isWaiting).sorted { $0.queuePosition < $1.queuePosition }
    }
    var finishedJobs: [ConversionJob] { jobs.filter { $0.state.isSettled } }

    /// Seed the chapter state directly. Exists so the selection rules can be
    /// exercised without a running converter.
    func applyForTesting(_ book: SidecarEvent.BookSummary) {
        allChapters = book.chapterList
        chosenChapters = Set(book.chapterList.map(\.index))
    }

    func toggle(_ chapter: SidecarEvent.ChapterSummary) {
        if chosenChapters.contains(chapter.index) {
            chosenChapters.remove(chapter.index)
        } else {
            chosenChapters.insert(chapter.index)
        }
    }

    func isChosen(_ chapter: SidecarEvent.ChapterSummary) -> Bool {
        chosenChapters.contains(chapter.index)
    }

    func chooseAllChapters() {
        chosenChapters = Set(allChapters.map(\.index))
    }

    func chooseNoChapters() {
        chosenChapters = []
    }

    /// Sum of the rough per-chapter estimates, for the line under the list.
    var chosenSeconds: Double {
        allChapters.filter { chosenChapters.contains($0.index) }
            .reduce(0) { $0 + $1.estimatedSeconds }
    }

    /// Where finished audiobooks are written, and therefore what the library
    /// lists. A dedicated folder inside Music rather than Music itself: the
    /// library is "every folder in here", and pointing that at the reader's
    /// whole music collection would sweep up everything she already owns.
    var destination: URL = (FileManager.default
        .urls(for: .musicDirectory, in: .userDomainMask).first
        ?? FileManager.default.homeDirectoryForCurrentUser)
        .appendingPathComponent("Audiobookify", isDirectory: true)

    private let sidecar = Sidecar()
    private var pendingBook: URL?
    private var listener: Task<Void, Never>?

    // MARK: - Lifetime

    func start() {
        listener = Task { [sidecar] in
            do {
                try await sidecar.start()
            } catch {
                await MainActor.run { self.screen = .problem(.converterUnavailable) }
                return
            }
            for await event in sidecar.events {
                await MainActor.run { self.handle(event) }
            }
        }
    }

    func shutDown() {
        listener?.cancel()
        Task { [sidecar] in await sidecar.stop() }
    }

    // MARK: - Intents

    func offer(url: URL) {
        guard Self.isSupported(url) else {
            screen = .problem(.unsupportedFile)
            return
        }
        pendingBook = url
        perform { try await $0.inspect(url: url) }
    }

    func convert() {
        guard let url = pendingBook else { return }
        let destination = destination
        let speed = speed.rawValue
        let single = outputStyle == .singleFile
        let language = spokenLanguage.rawValue
        let chapters = chosenChapters.sorted()
        perform {
            try await $0.convert(url: url, outputDirectory: destination,
                                 speed: speed, singleFile: single,
                                 language: language, chapters: chapters)
        }
        // Queued, not blocking: hand the window straight back so another book
        // can be dropped in while this one converts.
        startOver()
    }

    private func upsert(_ job: ConversionJob) {
        if let index = jobs.firstIndex(where: { $0.id == job.id }) {
            jobs[index] = job
        } else {
            jobs.append(job)
        }
    }

    func stop(_ job: ConversionJob) {
        let id = job.id
        perform { try await $0.cancel(job: id) }
    }

    func clearFinishedJobs() {
        perform { try await $0.clearFinishedJobs() }
    }

    func cancelEverything() {
        perform { try await $0.cancel(job: nil) }
    }

    func showNewConversion() {
        selected = nil
        startOver()
    }

    func refreshLibrary() {
        perform { try await $0.requestLibrary() }
    }

    func prepareForSharing(_ book: SidecarEvent.Library.Book) {
        let folder = book.folder
        perform { try await $0.package(folder: folder) }
    }

    func startOver() {
        pendingBook = nil
        allChapters = []
        chosenChapters = []
        screen = voicesReady ? .waitingForBook : .settingUp(.fetching)
    }

    func prepareVoices() {
        screen = .settingUp(.fetching)
        perform { try await $0.prepareVoices() }
    }

    /// Kept in step with `SUPPORTED_SUFFIXES` in the converter.
    nonisolated static let acceptedExtensions = [
        "epub", "pdf", "md", "markdown", "mdown", "mkd",
    ]

    nonisolated static func isSupported(_ url: URL) -> Bool {
        acceptedExtensions.contains(url.pathExtension.lowercased())
    }

    private func perform(_ body: @escaping @Sendable (Sidecar) async throws -> Void) {
        Task { [sidecar] in
            do { try await body(sidecar) }
            catch { await MainActor.run { self.screen = .problem(.converterUnavailable) } }
        }
    }

    // MARK: - Events

    private func handle(_ event: SidecarEvent) {
        switch event {
        case .ready:
            perform { try await $0.requestStatus() }

        case .status(let status):
            voicesReady = status.ready.values.contains(true)
            if voicesReady {
                if case .settingUp = screen { screen = .waitingForBook }
                perform { try await $0.requestLibrary() }
                perform { try await $0.checkForUpdates() }
            } else {
                prepareVoices()
            }

        case .preparing(let preparing):
            screen = .settingUp(SetupState(
                headline: "Getting the voice ready",
                detail: Self.downloadDetail(preparing),
                fraction: preparing.fraction))

        case .prepared:
            break

        case .parsed(let book):
            spokenLanguage = BookLanguage(code: book.language)
            allChapters = book.chapterList
            chosenChapters = Set(book.chapterList.map(\.index))
            screen = .bookReady(book)

        case .job(let job):
            upsert(job)
            if job.state == .done {
                Notifier.announceFinished(title: job.title)
                perform { try await $0.requestLibrary() }
            }

        case .jobs(let all):
            jobs = all

        case .library(let listing):
            library = listing.books
            // A selection whose folder has since gone is worse than none.
            if let current = selected, !listing.books.contains(where: { $0.id == current.id }) {
                selected = nil
            }

        case .packaged(let path):
            shareRequest = URL(fileURLWithPath: path)

        case .failed(let error):
            screen = .problem(error)

        // Conversion progress now arrives as `job` events; the older
        // single-conversion events are no longer part of the flow.
        case .progress, .cancelled, .stage, .updates, .unknown:
            break
        }
    }

    /// "18 MB of 63 MB" reads better than a bare percentage: it tells the
    /// reader how big the job is, not just how far along it is.
    nonisolated static func downloadDetail(_ preparing: SidecarEvent.Preparing) -> String {
        guard let done = preparing.downloadedBytes, let total = preparing.totalBytes,
              total > 0 else {
            return "This happens once. It can be used offline afterwards."
        }
        return "\(megabytes(done)) of \(megabytes(total))"
    }

    nonisolated static func megabytes(_ bytes: Int) -> String {
        String(format: "%.0f MB", Double(bytes) / 1_000_000.0)
    }

    private static func pageDetail(_ stage: SidecarEvent.Stage) -> String {
        guard let page = stage.page, let total = stage.total else { return "" }
        return "Page \(page) of \(total)"
    }

    /// Mirrors the sidecar's own phrasing rules, deliberately coarse.
    nonisolated static func timeRemaining(_ seconds: Double?) -> String {
        guard let seconds else { return "Working out how long this will take" }
        if seconds < 45 { return "Less than a minute left" }

        let minutes = Int(seconds / 60 + 0.5)
        if minutes <= 1 { return "About a minute left" }
        if minutes < 60 { return "About \(minutes) minutes left" }

        let hours = minutes / 60
        let rest = minutes % 60
        if rest < 8 {
            return hours == 1 ? "About an hour left" : "About \(hours) hours left"
        }
        if hours == 1 { return "About an hour and \(rest) minutes left" }
        return "About \(hours) hours and \(rest) minutes left"
    }
}
