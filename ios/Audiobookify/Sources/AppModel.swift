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
    /// iCloud Drive's Audiobookify folder, or this iPhone when iCloud is off.
    let location: LibraryLocation
    private let watcher: LibraryWatching
    /// Said once: that the audiobooks stay on this iPhone because iCloud Drive is off.
    var notice: String?
    /// Fetching a book's audio from iCloud, and giving the space back; swapped in tests.
    var download: (LibraryBook) throws -> Void = CloudFiles.download
    var evict: (LibraryBook) throws -> Void = CloudFiles.removeDownload
    @ObservationIgnored private var cloudWatch: NSObjectProtocol?
    /// In the app, on screen: set by the root view from the scene phase.
    var isActive = false
    @ObservationIgnored private var background: BackgroundConversion!
    @ObservationIgnored private let notices: ConversionNotices
    @ObservationIgnored private var lastSucceeded = false
    @ObservationIgnored private let catchUp: CatchUpScheduling
    @ObservationIgnored private var catchingUp: CatchUpTask?
    @ObservationIgnored private var restoring: Task<Void, Never>?
    struct Following: Equatable { let id: String; var lastHeard: Date }
    /// Books her Mac is making, by queue job.
    @ObservationIgnored private(set) var handOffs: [UUID: Following] = [:]
    @ObservationIgnored private let macSeen: () -> Double?
    @ObservationIgnored let requests: RequestWatching
    @ObservationIgnored let now: () -> Date
    @ObservationIgnored private let macVoicesData: () -> Data?
    @ObservationIgnored private let voiceMemory: VoiceMemory

    init(paths: AppPaths, installer: VoiceInstalling, run: ConversionQueue.Run? = nil,
         location: LibraryLocation? = nil, watcher: LibraryWatching? = nil,
         listening: ListeningStore? = nil, scheduler: BackgroundScheduling? = nil,
         noticeCentre: NoticeCentre? = nil, catchUp: CatchUpScheduling? = nil,
         defaults: UserDefaults = .standard, restore: Bool = true,
         macSeen: (() -> Double?)? = nil, requests: RequestWatching? = nil, now: @escaping () -> Date = Date.init,
         macVoicesData: (() -> Data?)? = nil) {
        self.paths = paths
        self.installer = installer
        let location = location ?? .onDevice(paths.library)
        self.location = location
        self.now = now
        self.macVoicesData = macVoicesData ?? { NSUbiquitousKeyValueStore.default.data(forKey: MacVoices.key) }
        voiceMemory = VoiceMemory(defaults: defaults)
        self.macSeen = macSeen ?? (location.isCloud ? {
            let seen = NSUbiquitousKeyValueStore.default.double(forKey: HandOff.presenceKey)
            return seen > 0 ? seen : nil
        } : { nil })
        self.requests = requests ?? (location.isCloud ? CloudRequestWatcher(library: location.folder, fetchBooks: false)
                                                      : FolderRequestWatcher(library: location.folder))
        self.watcher = watcher ?? (location.isCloud ? CloudWatcher(library: location.folder) : FolderWatcher(folder: location.folder))
        if let listening {
            self.listening = listening
        } else {
            let cloud = CloudShelf()
            self.listening = ListeningStore(local: DefaultsShelf(), cloud: cloud)
            cloudWatch = cloud.watch { [listening = self.listening] keys in listening.cloudChanged(keys: keys) }
        }
        player = PhonePlayer(positions: self.listening)
        player.onChapterFinished = { [listening = self.listening] book, file in listening.finished(chapter: file, of: book) }
        let narrator = Converter.onDeviceNarrator(voices: paths.voices)
        let library = location.folder
        let convert: ConversionQueue.Run = run ?? { request, progress in
            // One folder and one name per job, so a paused book finds its own work again.
            try await Converter(library: library, workingRoot: Self.workingRoot(for: request.source, fallback: paths.working),
                                narrator: narrator, jobID: "work")
                .convert(request, progress: progress)
        }
        queue = ConversionQueue(run: convert)
        notices = ConversionNotices(centre: noticeCentre ?? NoNotices(), defaults: defaults)
        self.catchUp = catchUp ?? NoCatchUp()
        queue.onFinished = { [weak self] _ in self?.refreshLibrary() }
        // Kept through a pause; gone once the book is made, failed or stopped.
        queue.onEnded = { [weak self] request, state in
            if let source = request.source { try? FileManager.default.removeItem(at: source.deletingLastPathComponent()) }
            self?.ended(request.book.title, state)
        }
        background = BackgroundConversion(scheduler: scheduler ?? NoBackground(), onExpired: { [weak self] in self?.expired() })
        queue.onChange = { [weak self] in self?.backgroundChanged() }
        Self.clearLeftovers(paths)
        // Books kept on this iPhone while iCloud Drive was off move in once it is on.
        notice = LibraryMigration.moveIn(from: paths.library, to: location, defaults: defaults,
                                         offNotice: Wording.iCloudOffPhone)
        self.watcher.onChange = { [weak self] in
            self?.library = self?.watcher.books ?? []
            self?.libraryLoaded = self?.watcher.hasLoaded ?? false
            self?.followMac()
        }
        self.watcher.start()
        libraryLoaded = self.watcher.hasLoaded
        self.requests.onChange = { [weak self] in self?.followMac() }
        self.requests.start()
        if restore { restoring = Task { await restorePending() } }
    }

    /// Back in the app: a paused batch carries on, under a new background task.
    func becameActive() {
        catchUp.cancel()
        endCatchUp()
        if queue.isPaused { queue.resume() }
        notices.clearPaused()
        followMac()
        background.retry()
        backgroundChanged()
    }

    /// iOS ended the background task. Away from the app the book is paused and she is
    /// told now, before iOS suspends the app; in the app it simply carries on.
    private func expired() {
        backgroundLog.info("expired while \(self.isActive ? "in the app" : "away", privacy: .public)")
        guard !isActive else { backgroundChanged(); return }
        let title = queue.current?.title
        queue.pause()
        if let title { notices.send(.paused(title: title)) }
        catchUp.ask()
    }

    /// iOS gave time while she is away: the paused book carries on until it is made or
    /// the time runs out, when it pauses again and asks for more.
    /// The books iOS ended the app on are back in the queue.
    func restored() async { await restoring?.value }

    func caughtUp(_ task: CatchUpTask) {
        backgroundLog.info("catching up while \(self.isActive ? "in the app" : "away", privacy: .public)")
        catchUp.cancel()
        guard !isActive, queue.current != nil || !queue.waiting.isEmpty else { task.complete(success: true); return }
        catchingUp = task
        task.onExpire = { [weak self, weak task] in
            backgroundLog.info("catch-up time ran out")
            self?.queue.pause()
            self?.catchUp.ask()
            self?.catchingUp = nil
            task?.complete(success: true)
        }
        if queue.isPaused { queue.resume() }
    }

    private func endCatchUp() {
        guard let task = catchingUp else { return }
        catchingUp = nil
        task.onExpire = nil
        task.complete(success: true)
    }

    private func ended(_ title: String, _ state: ConversionQueue.State) {
        backgroundLog.info("book ended: \(String(describing: state), privacy: .public), app active \(self.isActive)")
        lastSucceeded = { if case .done = state { return true }; return false }()
        if let notice = NoticePlan.notice(after: state, title: title, appActive: isActive) { notices.send(notice) }
    }

    private func backgroundChanged() {
        let status = BackgroundProgress.status(making: queue.current?.title, fraction: queue.fraction,
                                               nextTitle: queue.waiting.first?.title,
                                               waitingAfter: max(queue.waiting.count - (queue.current == nil ? 1 : 0), 0))
        background.update(status, appActive: isActive, lastSucceeded: lastSucceeded)
        if status == nil { endCatchUp() }
    }

    /// Books iOS ended the app on, queued again from the start.
    func restorePending() async {
        let pending = PendingJobs.restore(from: paths.queue)
        let read = await Task.detached {
            pending.map { entry in (entry.source, try? Reader.read(entry.source), entry.job) }
        }.value
        read.forEach { source, book, job in
            guard let book else { try? FileManager.default.removeItem(at: source.deletingLastPathComponent()); return }
            let request = ConversionRequest(book: book, chapters: job.chapters, language: job.language,
                                            speed: SpeedPreset(rawValue: job.speed) ?? .normal,
                                            singleFile: job.singleFile, source: source,
                                            voice: job.voice.flatMap(ReadingVoice.init(rawValue:)) ?? .quick)
            if let id = job.handOffID { follow(queue.addOnMac(request), id: id) } else { queue.add(request) }
        }
        followMac()
    }

    var libraryFolder: URL { location.folder }

    /// A queued book's own folder under `paths.queue`; the shared working folder otherwise.
    nonisolated static func workingRoot(for source: URL?, fallback: URL) -> URL {
        source?.deletingLastPathComponent() ?? fallback
    }

    /// The book as the library has it now: its chapters and state may have changed
    /// since a screen was opened on it.
    func current(_ book: LibraryBook) -> LibraryBook { library.first { $0.id == book.id } ?? book }

    func state(of book: LibraryBook) -> DownloadState { watcher.state(of: book) }

    /// Plays the book, or a chapter of it. A book still in iCloud is fetched first; its
    /// row shows how far, and she taps again once it is here.
    func play(_ book: LibraryBook, chapter: Int? = nil) async {
        guard state(of: book) == .here else { keepOnPhone(book); return }
        if let chapter { await player.play(book, chapter: chapter) } else { await player.continueListening(book) }
    }

    /// Fetched now. iOS has no public switch to pin a download, so it may still
    /// remove it when the iPhone runs short of space.
    func keepOnPhone(_ book: LibraryBook) {
        do { try download(book) } catch { problem = Problem(CloudProblem.downloadFailed) }
    }

    /// The files to hand to the share sheet, when the book is on this iPhone. A book
    /// still in iCloud is fetched instead, so Send is never a dead tap; its screen
    /// shows the download, and Send shares once it is here.
    func filesToSend(_ book: LibraryBook) -> [URL]? {
        guard state(of: book) == .here else { keepOnPhone(book); return nil }
        return book.chapters.map(book.url(of:))
    }

    /// A swipe on the now-playing bar: the next or previous chapter, or past the ends
    /// of the book, the neighbouring book in the library as she sees it.
    func swipe(_ direction: Swipe.Direction) async {
        guard let book = player.book else { return }
        let order = Swipe.order(library, isFavourite: listening.isFavourite)
        switch Swipe.target(direction, queue: player.queue, playing: book, library: order) {
        case .chapter(let index): player.goToChapter(index)
        case .book(let other): await play(other)
        case .none: break
        }
    }

    /// A tap on a notice: "ready" plays the book; the others are explained.
    func openFromNotice(_ target: NoticeTarget) async {
        guard case .play(let folder) = target else {
            let title: String? = { if case .paused(let title) = target { return title }; return nil }()
            let busy = queue.making + queue.waiting
            explanation = NoticeExplanation.explain(target, othersMaking: busy.filter { $0.title != title }.count,
                                                    stillMaking: busy.contains { $0.title == title })
            return
        }
        await playFromNotice(folder)
    }

    /// A tap on "ready": the book plays once the library lists it.
    func playFromNotice(_ folder: String) async {
        let book = await NoticeTap.book(folder: folder, library: { library },
                                        wait: { try? await Task.sleep(for: .milliseconds(500)) })
        if let book { await play(book) }
    }

    func removeDownload(_ book: LibraryBook) {
        do { try evict(book) } catch { problem = Problem(CloudProblem.downloadFailed) }
        watcher.refresh()
    }

    /// Whatever a conversion or an opened book left behind is removed at launch;
    /// books still to be made are kept in `paths.queue`.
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
    /// Why a tapped notice was sent, and what happens now.
    var explanation: Explanation?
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
                languageChanged()
            } catch {
                try? FileManager.default.removeItem(at: copy.deletingLastPathComponent())
                throw error
            }
        } catch {
            problem = Problem(error)
        }
    }

    var isMacThere: Bool { location.isCloud && HandOff.isMacThere(seen: macSeen(), now: now()) }

    /// The voices for the book open now: Quick alone, or the Mac's too while it is there.
    var offeredVoices: [ReadingVoice] {
        VoiceOffers.onPhone(language: draft?.language ?? Language.slovak, macThere: isMacThere)
    }

    /// One voice is no choice, so its line is not shown.
    var showsVoiceLine: Bool { offeredVoices.count > 1 }

    /// What the Mac has of each voice, with its own measured pace.
    var macVoices: [String: MacVoice] { MacVoices.decode(macVoicesData()) }

    func chooseVoice(_ voice: ReadingVoice) {
        guard let language = draft?.language else { return }
        draft?.voice = voice
        voiceMemory.set(voice, for: language)
    }

    /// Each language keeps its own pick.
    func languageChanged() {
        guard let language = draft?.language else { return }
        let voice = voiceMemory.choice(for: language, offered: offeredVoices)
        draft?.voice = voice
    }

    func discardDraft() {
        if let draft { try? FileManager.default.removeItem(at: draft.source.deletingLastPathComponent()) }
        draft = nil
    }

    /// Queue the book. A language whose voice is not here yet is fetched first,
    /// with its megabytes; without a connection, her choices stay as they were.
    func make() async {
        guard let draft, draft.canMake else { return }
        await notices.askOnce()
        guard self.draft?.source == draft.source else { return }
        // The Mac has every voice; the phone fetches none for a book it hands over. A voice only
        // the Mac has goes to it even if it has gone quiet since she picked it: the book waits for it.
        if location.isCloud, draft.voice.isMacOnly || HandOff.isMacThere(seen: macSeen(), now: now()) {
            handOver(draft)
            return
        }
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
        do {
            let source = try PendingJobs.keep(draft, in: paths.queue)
            queue.add(draft.request(source: source))
        } catch {
            problem = Problem(error)
            return
        }
        self.draft = nil
    }

    private func handOver(_ draft: BookDraft) {
        let id = Manifest.newID()
        do {
            let source = try PendingJobs.keep(draft, in: paths.queue, handOffID: id)
            let request = draft.request(source: source)
            do {
                try HandOff.send(HandOffRequest(id: id, file: source.lastPathComponent, chapters: request.chapters,
                                                language: request.language, speed: request.speed.rawValue,
                                                singleFile: request.singleFile, requestedAt: now().timeIntervalSince1970,
                                                voice: request.voice.rawValue),
                                 book: source, into: location.folder)
                follow(queue.addOnMac(request), id: id)
            } catch {
                // iCloud refused the folder: made here, as if the Mac were away; a voice only the Mac has cannot be.
                PendingJobs.forgetHandOff(source: source)
                let job = queue.addOnMac(request)
                if request.voice.isMacOnly {
                    queue.macFailed(job, message: Wording.macCouldNotMake, suggestion: Wording.macCouldNotMakeSuggestion)
                } else {
                    Task { await makeHere(job) }
                }
            }
        } catch {
            problem = Problem(error)
            return
        }
        self.draft = nil
    }

    private func follow(_ job: UUID, id: String) {
        handOffs[job] = Following(id: id, lastHeard: now())
        keepFollowing()
    }

    /// Where each book on the Mac stands, read from its request folder and the library.
    func followMac() {
        let looked = now()
        // Back from a gap (suspended, or iCloud quiet): its copies of claim.json may be old until
        // iCloud catches up, so the waiting starts again. The loop looks every 30 s while it runs.
        if let lastLooked, looked.timeIntervalSince(lastLooked) > HandOff.patience / 2 {
            handOffs = handOffs.mapValues { Following(id: $0.id, lastHeard: looked) }
        }
        lastLooked = looked
        let folders = requests.folders
        let macThere = HandOff.isMacThere(seen: macSeen(), now: now())
        handOffs.forEach { job, following in
            let snapshot = folders[following.id]?.snapshot() ?? .gone
            let heard = HandOff.lastHeard(following.lastHeard, snapshot)
            handOffs[job]?.lastHeard = heard
            let listed = library.first { $0.stableID == following.id }
            apply(HandOff.status(snapshot, bookListed: listed != nil, lastHeard: heard, macThere: macThere, now: now()),
                  to: job, id: following.id, listed: listed, returned: snapshot.returned)
        }
    }

    private func apply(_ status: HandOffStatus, to job: UUID, id: String, listed: LibraryBook?, returned: Bool) {
        switch status {
        case .sent, .finishing: break
        case .making(let fraction): queue.macProgress(job, fraction: fraction)
        case .done:
            handOffs[job] = nil
            if let listed { queue.macFinished(job, folder: listed.folder) }
        case .failed(let message, let suggestion):
            handOffs[job] = nil
            HandOff.remove(HandOff.folder(for: id, in: location.folder))
            queue.macFailed(job, message: message, suggestion: suggestion)
        case .takeBack where queue.request(of: job)?.voice.isMacOnly == true:
            // Only the Mac has this voice: the book waits for it, unless the Mac gave it back.
            guard returned else { queue.macWaiting(job); return }
            handOffs[job] = nil
            HandOff.remove(HandOff.folder(for: id, in: location.folder))
            queue.macFailed(job, message: Wording.macCouldNotMake, suggestion: Wording.macCouldNotMakeSuggestion)
        case .takeBack:
            backgroundLog.info("taking a book back from the Mac")
            handOffs[job] = nil
            HandOff.remove(HandOff.folder(for: id, in: location.folder))
            if let source = queue.request(of: job)?.source { PendingJobs.forgetHandOff(source: source) }
            Task { await makeHere(job) }
        }
    }

    /// A book the Mac did not make is made here; the phone may not have its voice yet.
    private func makeHere(_ job: UUID) async {
        if let language = queue.request(of: job)?.language, !installer.isInstalled(language: language) {
            do {
                try await fetchVoice(language) { _, _ in }
            } catch {
                let plain = (error as? PlainError) ?? ConversionError.voiceMissing
                queue.macFailed(job, message: plain.message, suggestion: plain.suggestion)
                return
            }
        }
        queue.takeBack(job)
    }

    /// Stop from her list: a book on the Mac is stopped there by removing its request.
    func stop(_ job: UUID) {
        if let following = handOffs.removeValue(forKey: job) {
            HandOff.remove(HandOff.folder(for: following.id, in: location.folder))
        }
        queue.stop(job)
    }

    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored private var lastLooked: Date?

    /// Take-back needs time to pass even when nothing changes in iCloud.
    private func keepFollowing() {
        guard following == nil else { return }
        following = Task { [weak self] in
            while let self, !self.handOffs.isEmpty, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                self.followMac()
            }
            self?.following = nil
        }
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
    private(set) var libraryLoaded = false

    var isWaitingForLibrary: Bool { LibraryLoading.isWaiting(loaded: libraryLoaded, bookCount: library.count) }

    /// While a book is made or a voice comes in: a locked phone would stop both.
    var keepsScreenAwake: Bool {
        if case .downloading = setup { return true }
        return queue.isConverting || voiceDownload != nil
    }

    var importTypes: [UTType] {
        [.pdf, UTType("org.idpf.epub-container"), UTType(filenameExtension: "md"), UTType(filenameExtension: "markdown")]
            .compactMap { $0 }
    }

    func refreshLibrary() { watcher.refresh() }
}
