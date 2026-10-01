import AppKit
import AVFoundation
import MediaPlayer
import Observation
import AudiobookifyKit

/// Plays an audiobook from the library inside the app: the chapter files where
/// they already are, so listening never means going to find them first. The
/// media keys, Control Center and headphones drive it too.
///
/// One player for the whole app. Opening another chapter or another book moves
/// it rather than starting a second one over the top.
@MainActor
@Observable
final class AudiobookPlayer {
    private(set) var bookID: String?
    private(set) var bookTitle = ""
    private(set) var queue = PlaybackQueue(marks: [], current: 0)
    /// Read from the player itself, never set by hand: a button that says
    /// "Pause" while nothing is playing is worse than no button.
    private(set) var isPlaying = false
    private(set) var elapsed: Double = 0
    private(set) var chapterLength: Double = 0
    var problem: PlainError?
    /// The app's own loudness, under the Mac's; 0 to 1.
    var volume: Float = 1 {
        didSet { player.volume = volume }
    }
    /// How fast she listens: 1 is the voice as it was made.
    private(set) var rate: Float = 1

    /// Called whenever playback moves to another chapter -- by the buttons, at
    /// the end of a chapter file, or across a marker in a joined file -- with
    /// the book, the new chapter and the one before it, so the window can
    /// follow along.
    var onChapterChange: ((String, Int, Int) -> Void)?

    /// Called when a chapter file has been listened to its end, with the book
    /// and the file's name.
    var onChapterFinished: ((String, String) -> Void)?

    /// Where she stopped in each book, shared with the iPhone. Set by the app.
    var positions: PositionKeeping?
    private(set) var book: SidecarEvent.Library.Book?
    private var lastRemembered = 0
    /// The place this Mac last saved (or started from); see `ResumePolicy.shouldSave`.
    private var lastSaved: ResumePosition?
    private static let rememberEvery = 15.0

    private let player = AVPlayer()
    private var loadedFile: URL?
    /// Set while a jump is under way. Until it lands, the clock still reports
    /// the old position, which in a joined file would read as the previous
    /// chapter and send the window straight back to it.
    private var isSeeking = false
    /// A newer jump cancels an older one, whose completion still arrives; only
    /// the latest may say the jump is over.
    private var jumpCount = 0
    /// Pressing play on two books in quick succession must end on the second,
    /// even if the first takes longer to open.
    private var playRequest = 0
    private var fileDuration: Double = 0
    private var timeObserver: Any?
    private var observers: [NSObjectProtocol] = []
    private var statusObservation: NSKeyValueObservation?
    private var itemObservation: NSKeyValueObservation?
    private var artwork: MPMediaItemArtwork?

    init() {
        player.defaultRate = rate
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
            center.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: nil,
                               queue: .main) { [weak self] note in
                MainActor.assumeIsolated { self?.itemEnded(note.object as? AVPlayerItem) }
            },
            center.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: nil,
                               queue: .main) { [weak self] note in
                MainActor.assumeIsolated { self?.itemFailed(note.object as? AVPlayerItem) }
            },
            center.addObserver(forName: NSApplication.willTerminateNotification, object: nil,
                               queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.rememberPlace() }
            },
        ]
        listenToRemoteCommands()
    }

    var isActive: Bool { bookID != nil }

    func isPlaying(_ book: SidecarEvent.Library.Book) -> Bool { bookID == book.id }

    func isCurrent(_ book: SidecarEvent.Library.Book, chapter index: Int) -> Bool {
        isPlaying(book) && queue.current == index
    }

    /// Start `book` at chapter `index`. A joined file's chapters are read from
    /// its own chapter markers; without any, it plays as one long chapter.
    func play(_ book: SidecarEvent.Library.Book, chapter index: Int = 0) async {
        await play(book, chapter: index, startingAt: nil)
    }

    func hasPlace(in book: SidecarEvent.Library.Book) -> Bool { positions?.position(for: book) != nil }

    /// Where she stopped, on this Mac or on her iPhone, a couple of seconds early.
    func continueListening(_ book: SidecarEvent.Library.Book) async {
        await play(book, chapter: 0, startingAt: positions?.position(for: book))
    }

    /// Kept on pause, every 15 s of listening and on every chapter change.
    func rememberPlace() {
        guard let book, let mark = queue.currentMark,
              ResumePolicy.shouldRemember(chapterIndex: queue.current, elapsedInChapter: elapsed) else { return }
        let file = mark.file.lastPathComponent, seconds = mark.start + elapsed
        guard ResumePolicy.shouldSave(file: file, seconds: seconds, since: lastSaved) else { return }
        let place = ResumePosition(file: file, seconds: seconds, at: Date().timeIntervalSince1970)
        positions?.setPosition(place, for: book)
        lastSaved = place
    }

    /// Her iPhone listened on since this Mac last saved: go to where it stopped.
    func adoptNewerPlace() {
        guard let book, let newer = ResumePolicy.newerPlace(stored: positions?.position(for: book), lastSaved: lastSaved)
        else { return }
        lastSaved = newer
        let start = ResumePolicy.start(for: newer, in: queue, folder: URL(fileURLWithPath: book.folder))
        let wasPlaying = isPlaying
        go(to: start.index, remembering: false)
        if !wasPlaying { player.pause() }
        if let mark = queue.currentMark, start.seconds > mark.start {
            jump(to: start.seconds)
            elapsed = start.seconds - mark.start
        }
    }

    private func play(_ book: SidecarEvent.Library.Book, chapter index: Int, startingAt place: ResumePosition?) async {
        playRequest += 1
        let request = playRequest
        let marks = book.isSingleFile
            ? await Self.markers(in: book)
            : book.chapters.map { PlaybackQueue.Mark(file: $0.url(in: book), start: 0,
                                                     title: $0.title) }
        guard request == playRequest else { return }
        var queue = PlaybackQueue(marks: marks, current: index)
        let start = place.map { ResumePolicy.start(for: $0, in: queue, folder: URL(fileURLWithPath: book.folder)) }
        if let start { queue = queue.moved(to: start.index) }
        guard let first = queue.currentMark else {
            problem = .nothingToPlay
            return
        }
        guard Self.exists(first.file) else {
            problem = .audioFileMissing
            return
        }
        // Loaded afresh even when it is the same file name: the book may have
        // been made again since.
        unload()
        bookID = book.id
        bookTitle = book.title
        self.book = book
        artwork = Self.artwork(for: book)
        self.queue = queue
        lastRemembered = 0
        lastSaved = positions?.position(for: book)
        // With a place to go to, nothing is remembered until listening moves on from it.
        go(to: queue.current, remembering: start == nil)
        if let start, start.seconds > first.start {
            jump(to: start.seconds)
            elapsed = start.seconds - first.start
            publishNowPlaying()
        }
    }

    func pause() {
        player.pause()
        rememberPlace()
    }

    func resume() {
        guard loadedFile != nil else { return }
        adoptNewerPlace()
        player.play()
    }

    func next() {
        guard let index = queue.next() else { return }
        go(to: playable(from: index) ?? index)
    }

    func previous() {
        go(to: queue.previous(elapsedInMark: elapsed))
    }

    /// Straight to a chapter of the book playing, as picked from the chapter list.
    func goToChapter(_ index: Int) {
        go(to: playable(from: index) ?? index)
    }

    /// The next speed on the chip, kept for the rest of the book.
    func cycleRate() {
        setRate(PlaybackRate.next(after: rate))
    }

    /// A speed picked from the menu.
    func setRate(_ rate: Float) {
        self.rate = rate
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
        let time = queue.time(inMark: queue.current, elapsed: seconds,
                              fileDuration: fileDuration)
        jump(to: time)
        elapsed = queue.elapsed(inMark: queue.current, at: time)
        publishNowPlaying()
    }

    /// Stop and forget the book: at its end, when it leaves the library, or
    /// when a file cannot be played.
    func stop() {
        playRequest += 1
        unload()
        bookID = nil
        book = nil
        bookTitle = ""
        artwork = nil
        queue = PlaybackQueue(marks: [], current: 0)
        elapsed = 0
        chapterLength = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
    }

    // MARK: - moving around

    private func go(to index: Int, remembering: Bool = true) {
        let target = queue.moved(to: index)
        guard let mark = target.currentMark else { return }

        // Checked before anything moves, so a missing chapter leaves the reader
        // exactly where she was rather than on a page for audio that is not there.
        if loadedFile != mark.file {
            guard Self.exists(mark.file) else {
                problem = .audioFileMissing
                return
            }
            load(mark.file)
        }

        let before = queue.current
        queue = target
        announce(from: before)
        jump(to: mark.start)
        elapsed = 0
        chapterLength = queue.duration(ofMark: queue.current, fileDuration: fileDuration)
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
        guard let duration = try? await item.asset.load(.duration),
              player.currentItem === item else { return }
        fileDuration = duration.seconds.isFinite ? duration.seconds : 0
        chapterLength = queue.duration(ofMark: queue.current, fileDuration: fileDuration)
        publishNowPlaying()
    }

    private func tick(_ seconds: Double) {
        guard let file = loadedFile, seconds.isFinite, !isSeeking else { return }
        if let index = queue.mark(in: file, at: seconds), index != queue.current {
            let before = queue.current
            queue = queue.moved(to: index)
            chapterLength = queue.duration(ofMark: index, fileDuration: fileDuration)
            announce(from: before)
            publishNowPlaying()
        }
        elapsed = queue.elapsed(inMark: queue.current, at: seconds)
        let slot = Int(seconds / Self.rememberEvery)
        if slot != lastRemembered {
            lastRemembered = slot
            rememberPlace()
        }
    }

    private func itemEnded(_ item: AVPlayerItem?) {
        guard item === player.currentItem else { return }
        if let bookID, let file = loadedFile {
            onChapterFinished?(bookID, file.lastPathComponent)
        }
        // The end of the book -- or of a joined file, whose remaining chapters
        // are behind us, not ahead. Back to "Play from the start".
        guard let index = queue.next(), queue.nextStartsNewFile else {
            // The end of the book: next time is "Play from the start", on every device.
            if let book { positions?.setPosition(nil, for: book) }
            stop()
            return
        }
        // A missing chapter is skipped rather than left as a dead end: the
        // rest of the book is still worth hearing. With nothing left, it stops.
        guard let next = playable(from: index) else {
            if let book { positions?.setPosition(nil, for: book) }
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

    // MARK: - media keys, Control Center, headphones

    private func listenToRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        let handle: (MPRemoteCommand, @escaping (AudiobookPlayer, MPRemoteCommandEvent) -> Void) -> Void = { command, action in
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
        center.skipBackwardCommand.preferredIntervals = [NSNumber(value: Skip.seconds)]
        center.skipForwardCommand.preferredIntervals = [NSNumber(value: Skip.seconds)]
        handle(center.skipBackwardCommand) { player, _ in player.skip(by: -Skip.seconds) }
        handle(center.skipForwardCommand) { player, _ in player.skip(by: Skip.seconds) }
        handle(center.changePlaybackPositionCommand) { player, event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return }
            player.seek(toElapsed: event.positionTime)
        }
    }

    private func publishNowPlaying() {
        guard let book, let mark = queue.currentMark else { return }
        let center = MPNowPlayingInfoCenter.default()
        var info = NowPlaying.info(chapterTitle: mark.title, bookTitle: book.title, author: book.author,
                                   elapsed: elapsed, length: chapterLength, isPlaying: isPlaying, rate: rate)
        info[MPMediaItemPropertyArtwork] = artwork
        center.nowPlayingInfo = info
        // On the Mac, the media keys go to whichever app says it is playing.
        center.playbackState = isPlaying ? .playing : .paused
    }

    private static func artwork(for book: SidecarEvent.Library.Book) -> MPMediaItemArtwork? {
        guard let file = book.cover ?? BookCover.file(in: URL(fileURLWithPath: book.folder)),
              let image = NSImage(contentsOf: file) else { return nil }
        return MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    private func announce(from before: Int) {
        guard let bookID, before != queue.current else { return }
        onChapterChange?(bookID, queue.current, before)
    }

    private static func exists(_ file: URL) -> Bool {
        FileManager.default.fileExists(atPath: file.path)
    }

    /// A joined file's chapters, from the chapter markers written into it.
    private static func markers(in book: SidecarEvent.Library.Book) async -> [PlaybackQueue.Mark] {
        guard let file = book.chapters.first?.url(in: book) else { return [] }
        let asset = AVURLAsset(url: file)
        let groups = await chapterGroups(of: asset)
        guard !groups.isEmpty else {
            return [PlaybackQueue.Mark(file: file, start: 0, title: book.title)]
        }
        var marks: [PlaybackQueue.Mark] = []
        for (number, group) in groups.enumerated() {
            let title = try? await AVMetadataItem.metadataItems(
                from: group.items, filteredByIdentifier: .commonIdentifierTitle
            ).first?.load(.stringValue)
            marks.append(PlaybackQueue.Mark(file: file, start: group.timeRange.start.seconds,
                                            title: title ?? "Chapter \(number + 1)"))
        }
        return marks
    }

    /// The converter writes chapter titles with no language ("und"), which a
    /// lookup by the reader's preferred languages never matches -- so it falls
    /// back to whatever languages the file itself has.
    private static func chapterGroups(of asset: AVURLAsset) async -> [AVTimedMetadataGroup] {
        let preferred = (try? await asset.loadChapterMetadataGroups(
            bestMatchingPreferredLanguages: Locale.preferredLanguages)) ?? []
        if !preferred.isEmpty { return preferred }
        for locale in (try? await asset.load(.availableChapterLocales)) ?? [] {
            let groups = (try? await asset.loadChapterMetadataGroups(
                withTitleLocale: locale, containingItemsWithCommonKeys: [])) ?? []
            if !groups.isEmpty { return groups }
        }
        return []
    }
}
