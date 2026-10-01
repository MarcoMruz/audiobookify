import AudiobookifyKit
import AVFoundation
import MediaPlayer
import Observation

/// Plays an audiobook from the library, from the app, the Lock Screen and
/// headphones, and remembers where she stopped. The Mac's AudiobookPlayer,
/// with the phone's audio session, Now Playing and resume position.
///
/// One player for the whole app. Opening another chapter or book moves it
/// rather than starting a second one over the top.
@MainActor
@Observable
final class PhonePlayer {
    private(set) var bookID: String?
    private(set) var book: LibraryBook?
    private(set) var queue = PlaybackQueue(marks: [], current: 0)
    /// Read from the player itself, never set by hand: a button that says
    /// "Pause" while nothing is playing is worse than no button.
    private(set) var isPlaying = false
    private(set) var elapsed: Double = 0
    private(set) var chapterLength: Double = 0
    var problem: PlaybackError?
    /// How fast she listens: 1 is the voice as it was made.
    private(set) var rate: Float = 1
    /// A chapter file was heard to its end: the book and the file's name.
    var onChapterFinished: ((LibraryBook, String) -> Void)?

    /// A place is kept every this many seconds of listening, so a flat battery loses little.
    static let rememberEvery = 15.0

    private let positions: PositionKeeping
    private let now: () -> Double
    private let player = AVPlayer()
    private var loadedFile: URL?
    /// Set while a jump is under way. Until it lands, the clock still reports
    /// the old position, which in a joined file would read as the previous chapter.
    private var isSeeking = false
    /// A newer jump cancels an older one, whose completion still arrives; only
    /// the latest may say the jump is over.
    private var jumpCount = 0
    /// Pressing play on two books in quick succession must end on the second.
    private var playRequest = 0
    private var fileDuration: Double = 0
    private var lastRemembered = 0
    /// The place this device last saved (or started from), so an unmoved place is
    /// never saved again with a newer time, and a later one from her other device wins.
    private var lastSaved: ResumePosition?
    private var timeObserver: Any?
    private var observers: [NSObjectProtocol] = []
    private var statusObservation: NSKeyValueObservation?
    private var itemObservation: NSKeyValueObservation?

    init(positions: PositionKeeping, now: @escaping () -> Double = { Date().timeIntervalSince1970 }) {
        self.positions = positions
        self.now = now
        player.defaultRate = rate
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time.seconds) }
        }
        statusObservation = player.observe(\.timeControlStatus) { [weak self] player, _ in
            let playing = player.timeControlStatus != .paused
            DispatchQueue.main.async {
                self?.isPlaying = playing
                self?.publishNowPlaying()
            }
        }
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] note in
                let item = note.object as? AVPlayerItem
                MainActor.assumeIsolated { self?.itemEnded(item) }
            },
            center.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: nil, queue: .main) { [weak self] note in
                let item = note.object as? AVPlayerItem
                MainActor.assumeIsolated { self?.itemFailed(item) }
            },
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
                let info = note.userInfo ?? [:]
                MainActor.assumeIsolated { self?.interrupted(info) }
            },
        ]
        listenToRemoteCommands()
    }

    func isCurrent(_ book: LibraryBook, chapter index: Int) -> Bool {
        bookID == book.id && !book.isSingleFile && queue.current == index
    }

    func hasPlace(in book: LibraryBook) -> Bool { positions.position(for: book) != nil }

    /// Start `book` at chapter `index`.
    func play(_ book: LibraryBook, chapter index: Int = 0) async {
        await play(book, chapter: index, startingAt: nil)
    }

    /// Start where she stopped, or from the beginning if nothing was kept.
    func continueListening(_ book: LibraryBook) async {
        await play(book, chapter: 0, startingAt: positions.position(for: book))
    }

    func pause() {
        player.pause()
        rememberPlace()
    }

    func resume() {
        guard loadedFile != nil else { return }
        adoptNewerPlace()
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
    }

    func next() {
        guard let index = queue.next() else { return }
        go(to: playable(from: index) ?? index)
    }

    /// Straight to a chapter of the book playing, skipping a missing file going forward.
    func goToChapter(_ index: Int) {
        guard queue.marks.indices.contains(index) else { return }
        go(to: index > queue.current ? (playable(from: index) ?? index) : index)
    }

    func previous() {
        go(to: queue.previous(elapsedInMark: elapsed))
    }

    /// The next speed on the chip, kept for the rest of the book.
    func cycleRate() {
        rate = PlaybackRate.next(after: rate)
        player.defaultRate = rate
        if isPlaying { player.rate = rate }
        publishNowPlaying()
    }

    /// Fifteen seconds back or on, inside the chapter playing.
    func skip(by seconds: Double) {
        seek(toElapsed: Skip.target(elapsed: elapsed, by: seconds, length: chapterLength))
    }

    /// Jump to a point in the chapter playing, as dragged on the progress bar.
    func seek(toElapsed seconds: Double) {
        let time = queue.time(inMark: queue.current, elapsed: seconds, fileDuration: fileDuration)
        jump(to: time)
        elapsed = queue.elapsed(inMark: queue.current, at: time)
        publishNowPlaying()
    }

    /// Stop and forget the book: at its end, or when a file cannot be played.
    func stop() {
        playRequest += 1
        unload()
        bookID = nil
        book = nil
        queue = PlaybackQueue(marks: [], current: 0)
        elapsed = 0
        chapterLength = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    /// Kept on pause, every 15 s of listening, on every chapter change and when
    /// the app leaves the screen.
    func rememberPlace() {
        guard let book, let mark = queue.currentMark,
              ResumePolicy.shouldRemember(chapterIndex: queue.current, elapsedInChapter: elapsed) else { return }
        let file = mark.file.lastPathComponent, seconds = mark.start + elapsed
        guard ResumePolicy.shouldSave(file: file, seconds: seconds, since: lastSaved) else { return }
        let place = ResumePosition(file: file, seconds: seconds, at: now())
        positions.setPosition(place, for: book)
        lastSaved = place
    }

    /// Her other device listened on since this one last saved: go to where it stopped.
    func adoptNewerPlace() {
        guard let book, let newer = ResumePolicy.newerPlace(stored: positions.position(for: book), lastSaved: lastSaved)
        else { return }
        lastSaved = newer
        let start = ResumePolicy.start(for: newer, in: queue, folder: book.folder)
        let wasPlaying = isPlaying
        go(to: start.index, remembering: false)
        if !wasPlaying { player.pause() }
        if let mark = queue.currentMark, start.seconds > mark.start {
            jump(to: start.seconds)
            elapsed = start.seconds - mark.start
        }
    }

    // MARK: - moving around

    private func play(_ book: LibraryBook, chapter index: Int, startingAt place: ResumePosition?) async {
        playRequest += 1
        let request = playRequest
        let marks = book.isSingleFile
            ? await Self.markers(in: book)
            : book.chapters.map { PlaybackQueue.Mark(file: book.url(of: $0), start: 0, title: $0.title) }
        guard request == playRequest else { return }
        var queue = PlaybackQueue(marks: marks, current: index)
        let start = place.map { ResumePolicy.start(for: $0, in: queue, folder: book.folder) }
        if let start { queue = queue.moved(to: start.index) }
        guard let first = queue.currentMark else {
            problem = .nothingToPlay
            return
        }
        guard Self.exists(first.file) else {
            problem = .audioFileMissing
            return
        }
        // Loaded afresh even when it is the same file name: the book may have been made again since.
        unload()
        bookID = book.id
        self.book = book
        self.queue = queue
        lastRemembered = 0
        lastSaved = positions.position(for: book)
        // With a place to go to, nothing is remembered until listening moves on from it:
        // remembering the chapter's start first would overwrite where she stopped.
        go(to: queue.current, remembering: start == nil)
        if let start, start.seconds > first.start {
            jump(to: start.seconds)
            elapsed = start.seconds - first.start
            publishNowPlaying()
        }
    }

    private func go(to index: Int, remembering: Bool = true) {
        let target = queue.moved(to: index)
        guard let mark = target.currentMark else { return }

        // Checked before anything moves, so a missing chapter leaves her exactly where she was.
        if loadedFile != mark.file {
            guard Self.exists(mark.file) else {
                problem = .audioFileMissing
                return
            }
            load(mark.file)
        }

        queue = target
        jump(to: mark.start)
        elapsed = 0
        chapterLength = queue.duration(ofMark: queue.current, fileDuration: fileDuration)
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
        if remembering { rememberPlace() }
        publishNowPlaying()
    }

    private func load(_ file: URL) {
        let item = AVPlayerItem(url: file)
        itemObservation = item.observe(\.status) { [weak self] item, _ in
            guard item.status == .failed else { return }
            DispatchQueue.main.async { self?.itemFailed(item) }
        }
        player.replaceCurrentItem(with: item)
        loadedFile = file
        fileDuration = 0
        Task { await loadDuration(of: item) }
    }

    private func unload() {
        player.pause()
        itemObservation = nil
        player.replaceCurrentItem(with: nil)
        loadedFile = nil
        fileDuration = 0
    }

    private func jump(to seconds: Double) {
        isSeeking = true
        jumpCount += 1
        let this = jumpCount
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.jumpCount == this else { return }
                self.isSeeking = false
            }
        }
    }

    private func loadDuration(of item: AVPlayerItem) async {
        guard let duration = try? await item.asset.load(.duration), player.currentItem === item else { return }
        fileDuration = duration.seconds.isFinite ? duration.seconds : 0
        chapterLength = queue.duration(ofMark: queue.current, fileDuration: fileDuration)
        publishNowPlaying()
    }

    private func tick(_ seconds: Double) {
        guard let file = loadedFile, seconds.isFinite, !isSeeking else { return }
        if let index = queue.mark(in: file, at: seconds), index != queue.current {
            queue = queue.moved(to: index)
            chapterLength = queue.duration(ofMark: index, fileDuration: fileDuration)
            rememberPlace()
            publishNowPlaying()
        }
        elapsed = queue.elapsed(inMark: queue.current, at: seconds)
        let slot = Int((queue.currentMark?.start ?? 0) + elapsed) / Int(Self.rememberEvery)
        if slot != lastRemembered {
            lastRemembered = slot
            rememberPlace()
        }
    }

    private func itemEnded(_ item: AVPlayerItem?) {
        guard item === player.currentItem else { return }
        if let book, let file = loadedFile { onChapterFinished?(book, file.lastPathComponent) }
        // The end of the book -- or of a joined file, whose remaining chapters
        // are behind it, not ahead. The place is forgotten: next time is "Play".
        guard let index = queue.next(), queue.nextStartsNewFile else {
            if let book { positions.setPosition(nil, for: book) }
            stop()
            return
        }
        // A missing chapter is skipped rather than left as a dead end. With nothing left, it stops.
        guard let next = playable(from: index) else {
            if let book { positions.setPosition(nil, for: book) }
            stop()
            problem = .audioFileMissing
            return
        }
        if next != index { problem = .audioFileMissing }
        go(to: next)
    }

    /// The first chapter from `index` on whose file is still there.
    private func playable(from index: Int) -> Int? {
        queue.marks.indices.first { $0 >= index && Self.exists(queue.marks[$0].file) }
    }

    private func itemFailed(_ item: AVPlayerItem?) {
        guard item === player.currentItem else { return }
        stop()
        problem = .couldNotPlay
    }

    /// A phone call or an alarm: keep the place, and carry on after if the system says so.
    private func interrupted(_ info: [AnyHashable: Any]) {
        guard let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            rememberPlace()
        case .ended:
            let options = AVAudioSession.InterruptionOptions(rawValue: info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            if options.contains(.shouldResume) { resume() }
        @unknown default:
            break
        }
    }

    // MARK: - Lock Screen, Control Center, headphones, car

    private func listenToRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        let handle: (MPRemoteCommand, @escaping (PhonePlayer, MPRemoteCommandEvent) -> Void) -> Void = { command, action in
            command.addTarget { [weak self] event in
                MainActor.assumeIsolated {
                    guard let self, self.bookID != nil else { return .noActionableNowPlayingItem }
                    action(self, event)
                    return .success
                }
            }
        }
        handle(center.playCommand) { player, _ in player.resume() }
        handle(center.pauseCommand) { player, _ in player.pause() }
        handle(center.togglePlayPauseCommand) { player, _ in player.isPlaying ? player.pause() : player.resume() }
        handle(center.nextTrackCommand) { player, _ in player.next() }
        handle(center.previousTrackCommand) { player, _ in player.previous() }
        handle(center.changePlaybackPositionCommand) { player, event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return }
            player.seek(toElapsed: event.positionTime)
        }
    }

    private func publishNowPlaying() {
        guard let book, let mark = queue.currentMark else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = NowPlaying.info(
            chapterTitle: mark.title, bookTitle: book.title, author: book.author, elapsed: elapsed, length: chapterLength,
            isPlaying: isPlaying, rate: rate)
    }

    private static func exists(_ file: URL) -> Bool { FileManager.default.fileExists(atPath: file.path) }

    /// A joined file's chapters, from the chapter marks written into it.
    private static func markers(in book: LibraryBook) async -> [PlaybackQueue.Mark] {
        guard let file = book.chapters.first.map(book.url(of:)) else { return [] }
        let groups = await chapterGroups(of: AVURLAsset(url: file))
        guard !groups.isEmpty else { return [PlaybackQueue.Mark(file: file, start: 0, title: book.title)] }
        var marks: [PlaybackQueue.Mark] = []
        // Sequential: each title is loaded asynchronously, in order.
        for (number, group) in groups.enumerated() {
            let title = try? await AVMetadataItem.metadataItems(from: group.items, filteredByIdentifier: .commonIdentifierTitle)
                .first?.load(.stringValue)
            marks.append(PlaybackQueue.Mark(file: file, start: group.timeRange.start.seconds,
                                            title: title ?? "Chapter \(number + 1)"))
        }
        return marks
    }

    /// Chapter marks are labelled with the book's language, which a lookup by
    /// the phone's languages may not match; then any language the file has.
    private static func chapterGroups(of asset: AVURLAsset) async -> [AVTimedMetadataGroup] {
        let preferred = (try? await asset.loadChapterMetadataGroups(bestMatchingPreferredLanguages: Locale.preferredLanguages)) ?? []
        if !preferred.isEmpty { return preferred }
        for locale in (try? await asset.load(.availableChapterLocales)) ?? [] {
            let groups = (try? await asset.loadChapterMetadataGroups(withTitleLocale: locale, containingItemsWithCommonKeys: [])) ?? []
            if !groups.isEmpty { return groups }
        }
        return []
    }
}
