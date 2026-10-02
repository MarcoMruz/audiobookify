import Foundation
import Observation
import AudiobookifyKit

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

/// What the sidebar has open: a whole audiobook, or one chapter inside it.
///
/// One type rather than two properties because `List(selection:)` takes exactly
/// one binding, and because "a chapter is selected" and "its book is selected"
/// must never disagree — two properties would eventually let them.
enum LibrarySelection: Hashable {
    case book(SidecarEvent.Library.Book)
    case chapter(book: SidecarEvent.Library.Book, index: Int)

    var book: SidecarEvent.Library.Book {
        switch self {
        case .book(let book): book
        case .chapter(let book, _): book
        }
    }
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
    /// What the sidebar has open. `nil` means "make a new one", which is what
    /// the reader sees on a first run with an empty library.
    var selection: LibrarySelection?

    /// The audiobook on show, whether the reader opened the book or one of its
    /// chapters. The detail pane and the "is the library showing?" question
    /// both want this and neither cares which.
    var selectedBook: SidecarEvent.Library.Book? { selection?.book }

    var selectedChapter: SidecarEvent.Library.Book.Chapter? {
        guard case .chapter(let book, let index) = selection,
              book.playableChapters.indices.contains(index) else { return nil }
        return book.playableChapters[index]
    }

    /// Which chapter this is, counted the way a person counts: from one.
    var selectedChapterNumber: Int? {
        guard case .chapter(_, let index) = selection else { return nil }
        return index + 1
    }

    /// Open an audiobook from the sidebar.
    ///
    /// A book of chapters opens onto its first chapter, because that is the one
    /// thing the reader can act on immediately; a joined audiobook has no
    /// chapters to open onto and shows itself.
    func choose(_ book: SidecarEvent.Library.Book) {
        selection = book.hasChaptersToShow ? .chapter(book: book, index: 0)
                                           : .book(book)
    }

    /// Keep the chapter page on the chapter that is playing, when the reader is
    /// looking at the one that was playing. Anywhere else -- another chapter's
    /// page, the whole audiobook, a new conversion -- playing on must not pull
    /// the window away from what she is doing.
    func follow(playingChapter index: Int, of bookID: String, from previous: Int) {
        guard case .chapter(let book, let shown) = selection, book.id == bookID,
              shown == previous, shown != index,
              book.playableChapters.indices.contains(index) else { return }
        selection = .chapter(book: book, index: index)
    }

    /// Step back up from a chapter to the audiobook it belongs to.
    func showWholeAudiobook() {
        guard let book = selection?.book else { return }
        selection = .book(book)
    }

    var speed: ReadingSpeed = .normal { didSet { refreshEstimates() } }
    var outputStyle: OutputStyle = .separateChapters

    /// Which voice reads the book. Detection sets this; the reader can correct
    /// it. A wrong language is not a small error - it reads the entire book in
    /// the wrong accent and mispronounces almost every word - and until now
    /// there was no way to fix it from the app.
    var spokenLanguage: BookLanguage = .english {
        didSet {
            reloadVoice()
            refreshEstimates()
        }
    }

    // MARK: - Voice

    var voiceMemory = VoiceMemory(defaults: .standard)
    /// What each language offers, Natural first, as the converter last said.
    private(set) var offers: [BookLanguage: [VoiceChoice: VoiceOffer]] = [:]
    private(set) var offerOrder: [BookLanguage: [VoiceChoice]] = [:]
    private(set) var voice: VoiceChoice = .natural
    /// The converter's answers for the latest request only.
    private(set) var estimates: [VoiceChoice: VoiceEstimate] = [:]
    @ObservationIgnored private var estimateID: String?
    /// The latest request could not be answered; cards without a time say so.
    private(set) var estimateFailed = false
    private var isChoosingVoice = false

    var offered: [VoiceChoice] { offerOrder[spokenLanguage] ?? [] }
    var offeredVoices: [VoiceOffer] { offered.compactMap { offers[spokenLanguage]?[$0] } }
    func offer(for choice: VoiceChoice) -> VoiceOffer? { offers[spokenLanguage]?[choice] }

    var naturalSteps: Int {
        let stored = UserDefaults.standard.integer(forKey: "naturalSteps")
        return stored > 0 ? stored : 16
    }

    func choose(_ choice: VoiceChoice) {
        voice = choice
        voiceMemory.set(choice, for: spokenLanguage)
    }

    func openVoiceSheet() {
        isChoosingVoice = true
        requestEstimates(id: UUID().uuidString)
    }

    func closeVoiceSheet() {
        isChoosingVoice = false
        estimateID = nil
    }

    /// Exists so answers can be routed without a running converter.
    func beginEstimatesForTesting(id: String) {
        estimates = [:]
        estimateFailed = false
        estimateID = id
    }

    private func reloadVoice() {
        voice = voiceMemory.choice(for: spokenLanguage, offered: offered)
    }

    private func refreshEstimates() {
        guard isChoosingVoice else { return }
        requestEstimates(id: UUID().uuidString)
    }

    private func requestEstimates(id: String) {
        beginEstimatesForTesting(id: id)
        guard let url = pendingBook else { return }
        let language = spokenLanguage.rawValue, chapters = chosenChapters.sorted()
        let speed = speed.rawValue, steps = naturalSteps
        perform {
            try await $0.estimate(url: url, language: language, chapters: chapters,
                                  speed: speed, naturalSteps: steps, id: id)
        }
    }

    /// Set when a shareable file has been prepared; the view picks it up and
    /// opens the share sheet, then clears it.
    var shareRequest: URL?

    /// A failure that arrived while an audiobook was selected.
    ///
    /// The problem *screen* cannot be reached from there: the library pane owns
    /// the detail area whenever something is selected, so setting `screen` puts
    /// the message somewhere nobody will ever look. That is what made the share
    /// button appear dead — it failed silently, every time.
    var libraryProblem: PlainError?

    /// Which chapters are ticked. Everything is ticked when a book is opened,
    /// because converting the whole book is what almost everyone wants and
    /// starting from an empty list would make the common case the most work.
    private(set) var chosenChapters: Set<Int> = [] { didSet { refreshEstimates() } }
    private(set) var allChapters: [SidecarEvent.ChapterSummary] = []

    var canConvert: Bool { !chosenChapters.isEmpty }

    /// Books a worker is actually reading right now.
    var activeJobs: [ConversionJob] { jobs.filter { $0.state.isRunning } }
    /// Books queued behind them, in the order they will be made.
    var waitingJobs: [ConversionJob] {
        jobs.filter(\.isWaiting).sorted { ($0.queuePosition, $0.lane) < ($1.queuePosition, $1.lane) }
    }

    /// Each book's place within its own line, in the order the list is drawn.
    nonisolated static func placesInLine(_ waiting: [ConversionJob]) -> [Int] {
        waiting.indices.map { index in
            waiting[...index].filter { $0.lane == waiting[index].lane }.count
        }
    }
    var finishedJobs: [ConversionJob] { jobs.filter { $0.state.isSettled } }

    /// Feed one event straight in. Exists so event routing can be exercised
    /// without a running converter.
    func receiveForTesting(_ event: SidecarEvent) { handle(event) }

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

    /// Where the library lived before iCloud, and still lives without it. A folder
    /// inside Music rather than Music itself: the library is "every folder in
    /// here", and her whole music collection must not be swept up into it.
    static let musicLibrary = (FileManager.default
        .urls(for: .musicDirectory, in: .userDomainMask).first
        ?? FileManager.default.homeDirectoryForCurrentUser)
        .appendingPathComponent("Audiobookify", isDirectory: true)

    /// Where the converter writes a book. It is moved into the library whole when
    /// finished, as the iPhone does, so iCloud never sees a half-made book.
    var destination: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Audiobookify/Staging", isDirectory: true)

    /// iCloud Drive's Audiobookify folder, or Music › Audiobookify without iCloud.
    private(set) var location: LibraryLocation = .onDevice(ConversionModel.musicLibrary)
    /// Said once: the books moved into iCloud Drive, or iCloud Drive is off.
    var notice: String?
    @ObservationIgnored private var watcher: LibraryWatching?
    @ObservationIgnored private var kitBooks: [String: LibraryBook] = [:]
    /// Where each finished job's book ended up, by job id.
    @ObservationIgnored private var published: [String: [String]] = [:]
    @ObservationIgnored private var presence: MacPresence?
    /// The latest status's voices, for the phone; kept for a presence that starts after it.
    @ObservationIgnored private var macVoices: [String: MacVoice] = [:]
    /// Once a run: later statuses only bring new paces, and the update check goes to the network.
    @ObservationIgnored private var checkedUpdates = false

    enum StatusFollowUp: Equatable { case checkForUpdates, prepareVoices, nothing }

    nonisolated static func afterStatus(voicesReady: Bool, checkedUpdates: Bool) -> StatusFollowUp {
        guard voicesReady else { return .prepareVoices }
        return checkedUpdates ? .nothing : .checkForUpdates
    }
    @ObservationIgnored private var phoneRequests: PhoneRequests?

    /// Shown under the job's title on the job board.
    func isFromPhone(_ job: ConversionJob) -> Bool { phoneRequests?.isFromPhone(job.id) ?? false }

    private let sidecar = Sidecar()
    private var pendingBook: URL?
    private var listener: Task<Void, Never>?

    // MARK: - Lifetime

    func start() {
        Task { await openLibrary() }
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
        let voice = voice.rawValue, steps = naturalSteps
        perform {
            try await $0.convert(url: url, outputDirectory: destination,
                                 speed: speed, singleFile: single,
                                 language: language, chapters: chapters,
                                 voice: voice, naturalSteps: steps)
        }
        // Queued, not blocking: hand the window straight back so another book
        // can be dropped in while this one converts.
        startOver()
    }

    private func upsert(_ job: ConversionJob) {
        var job = job
        if let moved = published[job.id] { job.outputs = moved }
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
        selection = nil
        startOver()
    }

    func refreshLibrary() { watcher?.refresh() }

    /// Finds iCloud (off the main thread), moves the Mac's books in once, and lists
    /// the library live from then on.
    private func openLibrary() async {
        let location = await Task.detached {
            LibraryLocation.resolve(onDevice: ConversionModel.musicLibrary, container: {
                FileManager.default.url(forUbiquityContainerIdentifier: LibraryLocation.containerID)
            })
        }.value
        self.location = location
        let staging = destination
        notice = await Task.detached {
            MacLibrary.open(location: location, music: ConversionModel.musicLibrary, staging: staging, defaults: .standard)
        }.value
        let watcher: LibraryWatching = location.isCloud ? CloudWatcher(library: location.folder) : FolderWatcher(folder: location.folder)
        watcher.onChange = { [weak self, weak watcher] in
            guard let self, let watcher else { return }
            self.kitBooks = Dictionary(watcher.books.map { ($0.folder.path, $0) }, uniquingKeysWith: { a, _ in a })
            self.show(library: watcher.books.map(MacLibrary.book))
        }
        self.watcher = watcher
        watcher.start()
        guard location.isCloud else { return }
        let presence = MacPresence()
        presence.voices = macVoices
        presence.start()
        self.presence = presence
        let phone = PhoneRequests(library: location.folder, staging: destination,
                                  watcher: CloudRequestWatcher(library: location.folder, fetchBooks: true),
                                  submit: { [weak self] id, book, request in self?.convertFromPhone(id: id, book: book, request: request) },
                                  cancel: { [weak self] id in self?.perform { try await $0.cancel(job: id) } })
        phone.start()
        phoneRequests = phone
    }

    private func convertFromPhone(id: String, book: URL, request: HandOffRequest) {
        let destination = destination, steps = naturalSteps
        Task { [sidecar] in
            do {
                try await sidecar.convert(url: book, outputDirectory: destination, speed: request.speed,
                                          singleFile: request.singleFile, language: request.language ?? "",
                                          chapters: request.chapters, voice: request.readingVoice.rawValue,
                                          naturalSteps: steps, id: id)
            } catch {
                await MainActor.run { self.phoneRequests?.letGo(id) }
            }
        }
    }

    private func show(library books: [SidecarEvent.Library.Book]) {
        library = books
        // A selection whose folder has since gone is worse than none, and a
        // book that is still here may have been remade with different
        // chapters, so the selection is rebuilt from the fresh copy.
        if let current = selection?.book {
            if let fresh = books.first(where: { $0.id == current.id }) {
                selection = _refreshed(selection, with: fresh)
            } else {
                selection = nil
            }
        }
    }

    /// Whether a book's audio is on this Mac.
    func state(of book: SidecarEvent.Library.Book) -> DownloadState {
        guard let watcher, let kit = kitBooks[book.folder] else { return .here }
        return watcher.state(of: kit)
    }

    /// True when the book can be used now; otherwise it starts coming down from iCloud.
    func isHere(_ book: SidecarEvent.Library.Book) -> Bool {
        guard state(of: book) != .here else { return true }
        if let kit = kitBooks[book.folder] { try? CloudFiles.download(kit) }
        return false
    }

    /// A finished book moves from staging into the library; the job then points there.
    private func publish(_ job: ConversionJob) async {
        guard published[job.id] == nil, let folder = job.outputs.first.map(URL.init(fileURLWithPath:)) else { return }
        let library = location.folder
        do {
            let landed = try await Task.detached {
                try Publisher.publish(folder, into: library, name: folder.lastPathComponent)
            }.value
            // The first output is the book's folder; the rest are its files, which keep their names.
            published[job.id] = [landed.path] + job.outputs.dropFirst()
                .map { landed.appendingPathComponent(URL(fileURLWithPath: $0).lastPathComponent).path }
            upsert(job)
            watcher?.refresh()
            phoneRequests?.finished(job.id)
        } catch {
            // The book stays in staging, so nothing is lost.
            libraryProblem = PlainError(ConversionError.audioNotSaved)
            phoneRequests?.failed(job.id, message: ConversionError.audioNotSaved.message,
                                  suggestion: ConversionError.audioNotSaved.suggestion)
        }
    }

    /// Share one file that already exists.
    ///
    /// Unlike a whole folder of chapters, a single file needs no zip and no
    /// trip to the converter: it is on disk, so the share sheet can have it
    /// immediately.
    func share(_ file: URL) {
        shareRequest = file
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

    /// Kept in step with `SUPPORTED_SUFFIXES` in the converter (bookcache.py).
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
            offerOrder = status.voices.mapValues { $0.map(\.choice) }
            offers = status.voices.mapValues { Dictionary(uniqueKeysWithValues: $0.map { ($0.choice, $0) }) }
            macVoices = MacVoicesReport.make(status)
            presence?.voices = macVoices
            reloadVoice()
            if voicesReady, case .settingUp = screen { screen = .waitingForBook }
            switch Self.afterStatus(voicesReady: voicesReady, checkedUpdates: checkedUpdates) {
            case .checkForUpdates:
                checkedUpdates = true
                perform { try await $0.checkForUpdates() }
            case .prepareVoices: prepareVoices()
            case .nothing: break
            }

        case .preparing(let preparing):
            screen = .settingUp(SetupState(
                headline: "Getting the voice ready",
                detail: Self.downloadDetail(preparing),
                fraction: preparing.fraction))

        case .prepared:
            break

        case .estimate(let name, let seconds, let measured, let reason, let id):
            guard let id, id == estimateID, let choice = VoiceChoice(rawValue: name) else { break }
            estimates = estimates.merging([choice: VoiceEstimate(seconds: seconds, measured: measured, reason: reason)]) { _, new in new }
            // A measured time is a new pace the phone can use.
            if measured { perform { try await $0.requestStatus() } }

        case .estimateError(let id):
            guard let id, id == estimateID else { break }
            estimateFailed = true

        case .parsed(let book):
            spokenLanguage = BookLanguage(code: book.language)
            allChapters = book.chapterList
            chosenChapters = Set(book.chapterList.map(\.index))
            screen = .bookReady(book)

        case .job(let job):
            upsert(job)
            phoneRequests?.progress(job.id, fraction: job.fraction)
            switch job.state {
            case .done:
                Notifier.announceFinished(title: job.title)
                Task { await publish(job) }
                perform { try await $0.requestStatus() }
            case .failed:
                phoneRequests?.failed(job.id, message: job.error?.message ?? PlainError.converterUnavailable.message,
                                      suggestion: job.error?.suggestion ?? PlainError.converterUnavailable.suggestion)
            case .cancelled:
                // A book the phone took back was already let go, so this only reaches one she stopped here.
                phoneRequests?.stoppedHere(job.id)
            default:
                break
            }

        case .jobs(let all):
            jobs = all.map { job in var job = job; if let moved = published[job.id] { job.outputs = moved }; return job }

        case .library(let listing):
            show(library: listing.books)

        case .packaged(let path):
            shareRequest = URL(fileURLWithPath: path)

        case .failed(let error):
            if error == .converterStopped { phoneRequests?.letGoAll() }
            // Where the reader is actually looking decides where this goes. The
            // problem screen lives in the conversion pane, and the library pane
            // covers it whenever an audiobook is selected.
            if selection != nil {
                libraryProblem = error
            } else {
                screen = .problem(error)
            }

        // Conversion progress now arrives as `job` events; the older
        // single-conversion events are no longer part of the flow.
        case .progress, .cancelled, .stage, .updates, .unknown:
            break
        }
    }

    /// Carry a selection across a library refresh, dropping to the whole book
    /// if the chapter it pointed at is no longer there.
    private func _refreshed(_ selection: LibrarySelection?,
                            with book: SidecarEvent.Library.Book) -> LibrarySelection {
        guard case .chapter(_, let index) = selection,
              book.playableChapters.indices.contains(index) else { return .book(book) }
        return .chapter(book: book, index: index)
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
