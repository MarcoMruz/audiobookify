import AudiobookifyKit
import XCTest
@testable import Audiobookify

@MainActor
final class AppModelHandOffTests: XCTestCase {
    let markdown = AppModelBookTests.fixtures.appendingPathComponent("ukazka.md")
    let start = Date(timeIntervalSince1970: 1_000_000)
    var clock = Date(timeIntervalSince1970: 1_000_000)

    struct Setup {
        let model: AppModel
        let recorder: Recorder
        let library: URL
        let requests: FolderRequestWatcher
        let watcher: FakeWatcher
        let paths: AppPaths
        let installer: FakeInstaller
    }

    private func settle() async { for _ in 0..<30 { await Task.yield() } }

    /// When the Mac was last seen; tests move it on with the clock.
    var macSeen: Double? = 1_000_000 - 30
    /// The Mac app open and awake: seen half a minute ago, whatever the clock says.
    var macAwake = false

    func rig(macSeen: Double?? = .none, cloud: Bool = true, installed: Set<String> = ["sk", "en"],
             paths: AppPaths = .temporary(), library: URL? = nil) -> Setup {
        if case .some(let seen) = macSeen { self.macSeen = seen }
        let library = library ?? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        let installer = FakeInstaller(); installer.installed = installed
        let recorder = Recorder(), watcher = FakeWatcher(), requests = FolderRequestWatcher(library: library)
        let model = AppModel(paths: paths, installer: installer, run: recorder.run,
                             location: cloud ? .cloud(library) : .onDevice(library), watcher: watcher,
                             listening: ListeningStore(local: MemoryShelf(), cloud: MemoryShelf()),
                             defaults: UserDefaults(suiteName: UUID().uuidString)!,
                             macSeen: { [unowned self] in self.macAwake ? self.clock.timeIntervalSince1970 - 30 : self.macSeen }, requests: requests, now: { [unowned self] in self.clock })
        return Setup(model: model, recorder: recorder, library: library, requests: requests, watcher: watcher,
                     paths: paths, installer: installer)
    }

    /// Handed over while the Mac is there, then the Mac is not seen again.
    func make(handedOverWithMacSeen s: Setup) async {
        macSeen = 1_000_000 - 30
        await make(s)
        macSeen = nil
    }

    /// The clock moves on as it does while the app runs: the follow loop looks every 30 s.
    func tick(_ s: Setup, to seconds: TimeInterval) async {
        let from = clock.timeIntervalSince(start)
        await stride(from: from + 30, through: seconds, by: 30).map { $0 }.asyncForEach { step in
            clock = start.addingTimeInterval(step)
            s.model.followMac()
        }
        clock = start.addingTimeInterval(seconds)
        s.model.followMac()
        await settle()
    }

    func make(_ s: Setup) async {
        await s.model.open(markdown)
        await s.model.make()
        await settle()
    }

    func testWithTheMacThereTheBookIsHandedOver() async throws {
        let s = rig()
        await make(s)
        XCTAssertEqual(s.recorder.requests.count, 0, "not made on the phone")
        let following = try XCTUnwrap(s.model.handOffs.values.first)
        let folder = HandOff.folder(for: following.id, in: s.library)
        let request = try XCTUnwrap(HandOff.read(HandOffRequest.self, named: HandOff.requestFile, in: folder))
        XCTAssertEqual(request.file, "ukazka.md")
        XCTAssertEqual(request.requestedAt, start.timeIntervalSince1970)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("ukazka.md").path))
        XCTAssertEqual(s.model.queue.jobs.first?.state, .onMac(nil))
        XCTAssertNil(s.model.draft)
    }

    func testWithTheMacAwayItIsMadeHere() async {
        let s = rig(macSeen: 1_000_000 - 200)
        await make(s)
        XCTAssertEqual(s.recorder.requests.count, 1)
        XCTAssertTrue(s.model.handOffs.isEmpty)
    }

    func testWithoutICloudItIsMadeHere() async {
        let s = rig(cloud: false)
        await make(s)
        XCTAssertEqual(s.recorder.requests.count, 1)
    }

    func testHandingOverNeedsNoVoiceOnThePhone() async {
        let s = rig(installed: ["sk"])
        await s.model.open(markdown)
        s.model.draft?.language = "en"
        await s.model.make()
        await settle()
        XCTAssertEqual(s.installer.installs, [])
        XCTAssertEqual(s.model.handOffs.count, 1)
    }

    func testTheHandOffIsKeptForARelaunch() async throws {
        let s = rig()
        await make(s)
        let id = try XCTUnwrap(s.model.handOffs.values.first?.id)
        XCTAssertEqual(PendingJobs.restore(from: s.paths.queue).first?.job.handOffID, id)
    }

    func testARelaunchFollowsTheMacAgain() async throws {
        let first = rig()
        await make(first)
        let id = try XCTUnwrap(first.model.handOffs.values.first?.id)
        let again = rig(paths: first.paths)
        await again.model.restored()
        await settle()
        XCTAssertEqual(again.recorder.requests.count, 0, "not made a second time")
        XCTAssertEqual(again.model.handOffs.values.first?.id, id)
        XCTAssertEqual(again.model.queue.jobs.first?.state, .onMac(nil))
    }

    // Following the Mac
    private func handedOver() async throws -> (Setup, UUID, URL) {
        let s = rig()
        await make(s)
        let (job, following) = try XCTUnwrap(s.model.handOffs.first)
        return (s, job, HandOff.folder(for: following.id, in: s.library))
    }

    private func claim(_ folder: URL, at time: Double, fraction: Double?, _ s: Setup) throws {
        try HandOff.write(HandOffClaim(updatedAt: time, fraction: fraction), named: HandOff.claimFile, in: folder)
        s.requests.refresh()
    }

    func testTheMacsClaimShowsOnTheRow() async throws {
        let (s, _, folder) = try await handedOver()
        try claim(folder, at: 1_000_030, fraction: 0.4, s)
        XCTAssertEqual(s.model.queue.jobs.first?.state, .onMac(0.4))
        XCTAssertEqual(s.model.queue.status(of: s.model.queue.jobs[0]), "Being made on your Mac · 40 %")
    }

    func testTheBookListedEndsTheJob() async throws {
        let (s, job, folder) = try await handedOver()
        let id = try XCTUnwrap(s.model.handOffs[job]?.id)
        let source = try XCTUnwrap(PendingJobs.restore(from: s.paths.queue).first?.source)
        HandOff.remove(folder)
        let made = s.library.appendingPathComponent("Ukážka")
        s.watcher.books = [LibraryBook(stableID: id, title: "Ukážka", author: "A", folder: made, kind: "chapters",
                                       chapterCount: 1, totalSeconds: 1, created: "", chapters: [])]
        s.watcher.refresh()
        XCTAssertEqual(s.model.queue.jobs.first?.state, .done(made))
        XCTAssertTrue(s.model.handOffs.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: source.path), "the phone's copy is gone")
    }

    func testAFailureFromTheMacEndsTheJob() async throws {
        let (s, _, folder) = try await handedOver()
        try HandOff.write(HandOffFailure(message: Wording.stoppedOnMac, suggestion: Wording.stoppedOnMacSuggestion),
                          named: HandOff.failedFile, in: folder)
        s.requests.refresh()
        XCTAssertEqual(s.model.queue.jobs.first?.state,
                       .failed(message: Wording.stoppedOnMac, suggestion: Wording.stoppedOnMacSuggestion))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path), "the phone clears the request")
        XCTAssertEqual(s.recorder.requests.count, 0, "never made on the phone")
    }

    func testUnclaimedForThreeMinutesTheBookIsMadeHere() async throws {
        let (s, _, folder) = try await handedOver()
        s.recorder.hold = true
        await tick(s, to: 180)
        XCTAssertEqual(s.recorder.requests.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
        XCTAssertNil(PendingJobs.restore(from: s.paths.queue).first?.job.handOffID, "a relaunch makes it here too")
        XCTAssertNotNil(PendingJobs.restore(from: s.paths.queue).first, "the book is still kept while it is made")
    }

    func testAClaimGoneQuietForThreeMinutesIsTakenBack() async throws {
        let (s, _, folder) = try await handedOver()
        await tick(s, to: 60)
        try claim(folder, at: 1_000_060, fraction: 0.5, s)
        await tick(s, to: 60 + 179)
        XCTAssertEqual(s.recorder.requests.count, 0)
        await tick(s, to: 60 + 180)
        XCTAssertEqual(s.recorder.requests.count, 1)
    }

    func testStopRemovesTheRequest() async throws {
        let (s, job, folder) = try await handedOver()
        s.model.stop(job)
        XCTAssertEqual(s.model.queue.jobs.first?.state, .stopped)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
        XCTAssertTrue(s.model.handOffs.isEmpty)
    }

    // Review fixes
    func testBackAfterALongSleepTheStaleClaimIsNotTakenBackAtOnce() async throws {
        let s = rig(macSeen: nil)
        await make(handedOverWithMacSeen: s)
        let (_, following) = try XCTUnwrap(s.model.handOffs.first)
        try claim(HandOff.folder(for: following.id, in: s.library), at: 1_000_030, fraction: 0.2, s)
        clock = start.addingTimeInterval(1_000)
        s.model.becameActive()
        await settle()
        XCTAssertEqual(s.recorder.requests.count, 0, "iCloud gets a moment to bring the fresh claim")
        await tick(s, to: 1_180)
        XCTAssertEqual(s.recorder.requests.count, 1)
    }

    func testABookTakenBackFetchesItsVoiceFirst() async throws {
        let s = rig(installed: ["sk"])
        await s.model.open(markdown)
        s.model.draft?.language = "en"
        await s.model.make()
        await settle()
        await tick(s, to: 180)
        XCTAssertEqual(s.installer.installs, ["en"])
        XCTAssertEqual(s.recorder.requests.count, 1)
    }

    func testATakenBackBookWhoseVoiceCannotComeFailsPlainly() async throws {
        let s = rig(installed: ["sk"])
        await s.model.open(markdown)
        s.model.draft?.language = "en"
        await s.model.make()
        await settle()
        s.installer.failWith = ConversionError.voiceMissing
        await tick(s, to: 180)
        await settle()
        XCTAssertEqual(s.recorder.requests.count, 0)
        XCTAssertEqual(s.model.queue.jobs.first?.state,
                       .failed(message: ConversionError.voiceMissing.message, suggestion: ConversionError.voiceMissing.suggestion))
    }

    func testWhenICloudRefusesTheRequestTheVoiceIsFetchedAndItIsMadeHere() async throws {
        let blocked = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data().write(to: blocked)
        let s = rig(installed: ["sk"], library: blocked)
        await s.model.open(markdown)
        s.model.draft?.language = "en"
        await s.model.make()
        await settle()
        XCTAssertEqual(s.installer.installs, ["en"])
        XCTAssertEqual(s.recorder.requests.count, 1)
        XCTAssertTrue(s.model.handOffs.isEmpty)
    }

    func testBackAfterALongGapAnICloudUpdateBeforeTheAppIsActiveDoesNotTakeItBack() async throws {
        // Seen on the phone: the request folder's update arrived as the app woke, before it was active.
        let s = rig(macSeen: nil)
        await make(handedOverWithMacSeen: s)
        let (_, following) = try XCTUnwrap(s.model.handOffs.first)
        try claim(HandOff.folder(for: following.id, in: s.library), at: 1_000_030, fraction: 0.2, s)
        clock = start.addingTimeInterval(720)
        s.requests.refresh()
        await settle()
        XCTAssertEqual(s.recorder.requests.count, 0, "iCloud gets a moment to bring the fresh claim")
        await tick(s, to: 720 + 180)
        XCTAssertEqual(s.recorder.requests.count, 1, "a Mac that is really gone still loses it")
    }

    func testWhileTheMacIsAwakeThePhoneNeverMakesTheBook() async throws {
        let (s, _, folder) = try await handedOver()
        macAwake = true
        try claim(folder, at: 1_000_030, fraction: 0.3, s)
        await tick(s, to: 600)
        XCTAssertEqual(s.recorder.requests.count, 0, "the Mac makes it, however quiet iCloud is")
        macAwake = false
        macSeen = clock.timeIntervalSince1970
        await tick(s, to: 600 + 179 + 180)
        XCTAssertEqual(s.recorder.requests.count, 1, "the Mac went away: the phone makes it")
    }

    // Voices
    private func handedOverInNatural(_ s: Setup) async throws -> (UUID, URL) {
        macSeen = 1_000_000 - 30
        await s.model.open(markdown)
        s.model.chooseVoice(.natural)
        await s.model.make()
        await settle()
        macSeen = nil
        let (job, following) = try XCTUnwrap(s.model.handOffs.first)
        return (job, HandOff.folder(for: following.id, in: s.library))
    }

    func testTheRequestCarriesHerVoice() async throws {
        let s = rig()
        let (_, folder) = try await handedOverInNatural(s)
        XCTAssertEqual(HandOff.read(HandOffRequest.self, named: HandOff.requestFile, in: folder)?.voice, "natural")
    }

    func testABookInAMacVoiceWaitsForTheMac() async throws {
        let s = rig()
        let (_, folder) = try await handedOverInNatural(s)
        await tick(s, to: 600)
        XCTAssertEqual(s.recorder.requests.count, 0, "never made on the phone in another voice")
        XCTAssertEqual(s.model.queue.status(of: s.model.queue.jobs[0]), Wording.waitingForMac)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path), "the request stays for the Mac")
        try claim(folder, at: clock.timeIntervalSince1970, fraction: 0.3, s)
        XCTAssertEqual(s.model.queue.status(of: s.model.queue.jobs[0]), "Being made on your Mac · 30 %")
    }

    func testABookInAMacVoiceTheMacGaveBackFailsPlainly() async throws {
        let s = rig()
        let (_, folder) = try await handedOverInNatural(s)
        try HandOff.write(HandOffReturn(at: 1), named: HandOff.returnedFile, in: folder)
        s.requests.refresh()
        await settle()
        XCTAssertEqual(s.recorder.requests.count, 0)
        XCTAssertEqual(s.model.queue.jobs.first?.state,
                       .failed(message: Wording.macCouldNotMake, suggestion: Wording.macCouldNotMakeSuggestion))
    }

    func testARelaunchKeepsTheVoiceOfABookOnTheMac() async throws {
        let first = rig()
        _ = try await handedOverInNatural(first)
        let again = rig(paths: first.paths)
        await again.model.restored()
        await settle()
        let job = try XCTUnwrap(again.model.queue.jobs.first)
        XCTAssertEqual(again.model.queue.request(of: job.id)?.voice, .natural)
    }

    func testWhenICloudRefusesABookInAMacVoiceItIsNotMadeInAnother() async throws {
        let blocked = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data().write(to: blocked)
        let s = rig(library: blocked)
        await s.model.open(markdown)
        s.model.chooseVoice(.natural)
        await s.model.make()
        await settle()
        XCTAssertEqual(s.recorder.requests.count, 0)
        XCTAssertEqual(s.model.queue.jobs.first?.state,
                       .failed(message: Wording.macCouldNotMake, suggestion: Wording.macCouldNotMakeSuggestion))
    }

    func testAMacVoicePickedWhileTheMacWasThereIsHandedOverEvenIfItWentQuiet() async throws {
        // Review: she picked Natural, the Mac slept before she tapped Make.
        let s = rig()
        macSeen = 1_000_000 - 30
        await s.model.open(markdown)
        s.model.chooseVoice(.natural)
        macSeen = nil
        await s.model.make()
        await settle()
        XCTAssertEqual(s.recorder.requests.count, 0, "never made in Quick on the phone")
        let following = try XCTUnwrap(s.model.handOffs.values.first)
        let folder = HandOff.folder(for: following.id, in: s.library)
        XCTAssertEqual(HandOff.read(HandOffRequest.self, named: HandOff.requestFile, in: folder)?.voice, "natural")
    }
}

extension Sequence {
    func asyncForEach(_ body: (Element) async -> Void) async {
        for element in self { await body(element) } // an async body cannot go through forEach
    }
}
