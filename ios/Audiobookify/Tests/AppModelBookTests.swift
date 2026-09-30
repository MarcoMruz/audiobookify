import AudiobookifyKit
import XCTest
@testable import Audiobookify

@MainActor
final class AppModelBookTests: XCTestCase {
    static let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../../fixtures/reading/books").standardized
    let markdown = fixtures.appendingPathComponent("ukazka.md")

    private func model(installed: Set<String> = ["sk", "en"]) -> (AppModel, FakeInstaller, Recorder) {
        let installer = FakeInstaller(); installer.installed = installed
        let recorder = Recorder()
        return (AppModel(paths: .temporary(), installer: installer, run: recorder.run), installer, recorder)
    }

    func testOpeningABookOffersItWithSensibleChoices() async {
        let (model, _, _) = model()
        await model.open(markdown)
        let draft = try! XCTUnwrap(model.draft)
        XCTAssertEqual(draft.chosen, Set(draft.book.chapters.indices))
        XCTAssertEqual(draft.language, "sk")
        XCTAssertEqual(draft.speed, .normal)
        XCTAssertEqual(draft.output, .separateChapters)
        XCTAssertTrue(draft.canMake)
        XCTAssertNotEqual(draft.source.deletingLastPathComponent(), markdown.deletingLastPathComponent(), "read from a private copy")
    }

    func testChoosingNoChaptersCannotMakeAnything() async {
        let (model, _, _) = model()
        await model.open(markdown)
        model.draft?.chosen = []
        XCTAssertFalse(model.draft!.canMake)
    }

    func testMakingQueuesExactlyTheChoices() async {
        let (model, _, recorder) = model()
        await model.open(markdown)
        model.draft?.chosen = [1]; model.draft?.speed = .slower; model.draft?.output = .singleFile
        await model.make()
        await settle()
        let request = try! XCTUnwrap(recorder.requests.first)
        XCTAssertEqual(request.chapters, [1]); XCTAssertEqual(request.speed, .slower)
        XCTAssertTrue(request.singleFile); XCTAssertEqual(request.language, "sk")
        XCTAssertNil(model.draft)
    }

    func testAnEnglishBookFetchesTheEnglishVoiceFirst() async {
        let (model, installer, recorder) = model(installed: ["sk"])
        await model.open(markdown)
        model.draft?.language = "en"
        await model.make()
        await settle()
        XCTAssertEqual(installer.installs, ["en"])
        XCTAssertEqual(recorder.requests.count, 1)
    }

    func testNoConnectionForTheEnglishVoiceKeepsHerChoices() async {
        let (model, installer, recorder) = model(installed: ["sk"])
        installer.failWith = ConversionError.voiceMissing
        await model.open(markdown)
        model.draft?.language = "en"
        await model.make()
        XCTAssertEqual(model.problem?.message, ConversionError.voiceMissing.message)
        XCTAssertNotNil(model.draft)
        XCTAssertEqual(recorder.requests.count, 0)
    }

    func testAnUnreadableFileIsAPlainProblem() async throws {
        let (model, _, _) = model()
        let broken = FileManager.default.temporaryDirectory.appendingPathComponent("Zlá kniha (1).epub")
        try Data("not a zip".utf8).write(to: broken)
        await model.open(broken)
        XCTAssertNil(model.draft)
        XCTAssertEqual(model.problem?.message, ReadingError.unreadableFile.message)
    }

    func testAFileOfTheWrongKindIsAPlainProblem() async throws {
        let (model, _, _) = model()
        let text = FileManager.default.temporaryDirectory.appendingPathComponent("notes.docx")
        try Data("x".utf8).write(to: text)
        await model.open(text)
        XCTAssertEqual(model.problem?.message, "This kind of file can't be turned into an audiobook.")
    }

    func testASecondBookWaitsForTheFirst() async {
        let (model, _, recorder) = model()
        recorder.hold = true
        await model.open(markdown); await model.make(); await settle()
        await model.open(markdown); await model.make(); await settle()
        XCTAssertEqual(recorder.requests.count, 1)
        XCTAssertEqual(model.queue.waiting.map { model.queue.status(of: $0) }, ["Next to be made"])
    }

    func testTheInboxIsEmptiedAfterConverting() async throws {
        let (model, _, recorder) = model()
        await model.open(markdown)
        let copy = model.draft!.source
        await model.make(); await settle(); recorder.release(); await settle()
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
    }

    func testChoosingADifferentBookForgetsTheCopy() async {
        let (model, _, _) = model()
        await model.open(markdown)
        let copy = model.draft!.source
        model.discardDraft()
        XCTAssertNil(model.draft)
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
    }

    func testMakingKeepsTheBookAndItsChoicesUntilItEnds() async throws {
        let (model, _, recorder) = model()
        recorder.hold = true
        await model.open(markdown)
        model.draft?.chosen = [0]
        await model.make(); await settle()
        let source = try XCTUnwrap(recorder.requests.first?.source)
        XCTAssertTrue(source.path.hasPrefix(model.paths.queue.path), "kept where a relaunch finds it")
        let job = try JSONDecoder().decode(PendingJob.self, from: Data(contentsOf: source.deletingLastPathComponent().appendingPathComponent("job.json")))
        XCTAssertEqual(job.chapters, [0])
        recorder.release(); await settle()
        XCTAssertFalse(FileManager.default.fileExists(atPath: source.deletingLastPathComponent().path), "gone once made")
    }

    func testStoppingDeletesTheJobFolder() async throws {
        let (model, _, recorder) = model()
        recorder.hold = true
        await model.open(markdown); await model.make(); await settle()
        await model.open(markdown); await model.make(); await settle()
        let second = try XCTUnwrap(model.queue.waiting.first)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: model.paths.queue.path).count, 2)
        model.queue.stop(second.id)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: model.paths.queue.path).count, 1)
    }

    func testAPausedBookKeepsItsFolder() async throws {
        let (model, _, recorder) = model()
        recorder.hold = true
        await model.open(markdown); await model.make(); await settle()
        model.queue.pause(); await settle()
        XCTAssertEqual(model.queue.waiting.count, 1)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: model.paths.queue.path).count, 1)
    }

    func testARelaunchQueuesWhatWasLeft() async throws {
        let paths = AppPaths.temporary()
        let folder = paths.queue.appendingPathComponent("1000-a")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: markdown, to: folder.appendingPathComponent("ukazka.md"))
        try JSONEncoder().encode(PendingJob(file: "ukazka.md", chapters: [1], language: "sk", speed: "normal", singleFile: false))
            .write(to: folder.appendingPathComponent("job.json"))
        let installer = FakeInstaller(); installer.installed = ["sk"]
        let recorder = Recorder(); recorder.hold = true
        let model = AppModel(paths: paths, installer: installer, run: recorder.run, restore: false)
        await model.restorePending(); await settle()
        XCTAssertEqual(model.queue.jobs.count, 1)
        XCTAssertEqual(recorder.requests.first?.chapters, [1])
    }

    func testABookWaitingToBeMadeIsNeverBackedUp() async throws {
        let (model, _, recorder) = model()
        recorder.hold = true
        await model.open(markdown); await model.make(); await settle()
        let folder = try XCTUnwrap(recorder.requests.first?.source?.deletingLastPathComponent())
        XCTAssertEqual(try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }

    func testEachBookWorksInsideItsOwnJobFolder() {
        XCTAssertEqual(AppModel.workingRoot(for: URL(fileURLWithPath: "/q/1000-a/kniha.md"), fallback: URL(fileURLWithPath: "/w")).path,
                       "/q/1000-a")
        XCTAssertEqual(AppModel.workingRoot(for: nil, fallback: URL(fileURLWithPath: "/w")).path, "/w")
    }

    private func settle() async { for _ in 0..<30 { await Task.yield() } }
}

/// Records what would be converted; can hold a conversion open.
@MainActor
final class Recorder {
    var requests: [ConversionRequest] = []
    var hold = false
    private var waiting: CheckedContinuation<Void, Never>?

    func run(_ request: ConversionRequest, progress: @escaping @Sendable (ConversionProgress) -> Void) async throws -> ConvertedBook {
        requests.append(request)
        if hold {
            await withTaskCancellationHandler {
                await withCheckedContinuation { waiting = $0 }
            } onCancel: {
                Task { @MainActor in self.release() }
            }
            try Task.checkCancellation()
        }
        return ConvertedBook(folder: URL(fileURLWithPath: "/tmp/x"), files: [],
                             manifest: Manifest.make(title: request.book.title, author: "A", language: "sk", kind: "chapters", chapters: []))
    }

    func release() { waiting?.resume(); waiting = nil; hold = false }
}
