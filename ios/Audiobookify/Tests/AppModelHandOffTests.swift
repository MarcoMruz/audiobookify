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

    func rig(macSeen: Double? = 1_000_000 - 30, cloud: Bool = true, installed: Set<String> = ["sk", "en"],
               paths: AppPaths = .temporary()) -> Setup {
        let library = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        let installer = FakeInstaller(); installer.installed = installed
        let recorder = Recorder(), watcher = FakeWatcher(), requests = FolderRequestWatcher(library: library)
        let model = AppModel(paths: paths, installer: installer, run: recorder.run,
                             location: cloud ? .cloud(library) : .onDevice(library), watcher: watcher,
                             listening: ListeningStore(local: MemoryShelf(), cloud: MemoryShelf()),
                             defaults: UserDefaults(suiteName: UUID().uuidString)!,
                             macSeen: { macSeen }, requests: requests, now: { [unowned self] in self.clock })
        return Setup(model: model, recorder: recorder, library: library, requests: requests, watcher: watcher,
                     paths: paths, installer: installer)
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
}
