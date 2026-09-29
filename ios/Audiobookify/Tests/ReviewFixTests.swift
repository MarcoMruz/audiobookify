import AudiobookifyKit
import XCTest
@testable import Audiobookify

@MainActor
final class ReviewFixTests: XCTestCase {
    let markdown = AppModelBookTests.fixtures.appendingPathComponent("ukazka.md")
    private func settle() async { for _ in 0..<40 { await Task.yield() } }

    func testChoosingADifferentBookDuringTheVoiceDownloadMakesNothing() async {
        let installer = FakeInstaller(); installer.installed = ["sk"]; installer.hold = true
        let recorder = Recorder()
        let model = AppModel(paths: .temporary(), installer: installer, run: recorder.run)
        await model.open(markdown)
        model.draft?.language = "en"
        let making = Task { await model.make() }
        await settle()
        model.discardDraft()
        await model.open(markdown)
        let second = model.draft?.source
        installer.finishInstall()
        await making.value
        await settle()
        XCTAssertEqual(recorder.requests.count, 0, "the book she cancelled was made")
        XCTAssertEqual(model.draft?.source, second, "her next book was cleared")
    }

    func testTwoBooksNeedingTheSameVoiceFetchItOnce() async {
        let installer = FakeInstaller(); installer.installed = ["sk"]; installer.hold = true
        let recorder = Recorder()
        let model = AppModel(paths: .temporary(), installer: installer, run: recorder.run)
        await model.open(markdown); model.draft?.language = "en"
        let first = Task { await model.make() }
        await settle()
        model.discardDraft()
        await model.open(markdown); model.draft?.language = "en"
        let second = Task { await model.make() }
        await settle()
        installer.finishInstall()
        await first.value; await second.value; await settle()
        XCTAssertEqual(installer.installs, ["en"])
        XCTAssertEqual(recorder.requests.count, 1)
    }

    func testDownloadingAVoiceKeepsTheScreenAwake() async {
        let installer = FakeInstaller(); installer.hold = true
        let model = AppModel(paths: .temporary(), installer: installer)
        let preparing = Task { await model.prepare() }
        await settle()
        XCTAssertTrue(model.keepsScreenAwake)
        installer.finishInstall()
        await preparing.value
        XCTAssertFalse(model.keepsScreenAwake)
    }

    func testAMailCopyInTheLibraryIsNotLeftThere() async throws {
        let paths = AppPaths.temporary()
        let model = AppModel(paths: paths, installer: FakeInstaller())
        let mailInbox = paths.library.appendingPathComponent("Inbox")
        try FileManager.default.createDirectory(at: mailInbox, withIntermediateDirectories: true)
        let delivered = mailInbox.appendingPathComponent("ukazka.md")
        try FileManager.default.copyItem(at: markdown, to: delivered)
        await model.open(delivered)
        XCTAssertNotNil(model.draft)
        XCTAssertFalse(FileManager.default.fileExists(atPath: delivered.path))
    }

    func testLeftoversFromAnEndedAppAreClearedAtLaunch() throws {
        let paths = AppPaths.temporary()
        let leftovers = [paths.working.appendingPathComponent(".Kniha-1-working/pcm/001.pcm"),
                         paths.inbox.appendingPathComponent("x/Kniha.epub"),
                         paths.library.appendingPathComponent("Inbox/Kniha.epub")]
        try leftovers.forEach {
            try FileManager.default.createDirectory(at: $0.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: $0)
        }
        _ = AppModel(paths: paths, installer: FakeInstaller())
        leftovers.forEach { XCTAssertFalse(FileManager.default.fileExists(atPath: $0.path), $0.lastPathComponent) }
        let values = try paths.working.resourceValues(forKeys: [.isExcludedFromBackupKey])
        XCTAssertEqual(values.isExcludedFromBackup, true)
    }
}
