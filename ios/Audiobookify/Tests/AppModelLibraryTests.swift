import AudiobookifyKit
import UniformTypeIdentifiers
import XCTest
@testable import Audiobookify

@MainActor
final class AppModelLibraryTests: XCTestCase {
    private func makeBook(in library: URL, title: String, created: String) throws {
        let folder = library.appendingPathComponent(title)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appendingPathComponent("01 Úvod.m4a"))
        var manifest = Manifest.make(title: title, author: "A", language: "sk", kind: "chapters", chapters: [("Úvod", 60)])
        manifest.created = created
        try manifest.write(into: folder)
    }

    func testTheLibraryListsWhatIsOnThePhoneNewestFirst() throws {
        let paths = AppPaths.temporary()
        try makeBook(in: paths.library, title: "Staršia", created: "2026-09-01T10:00:00+00:00")
        try makeBook(in: paths.library, title: "Novšia", created: "2026-09-29T10:00:00+00:00")
        let model = AppModel(paths: paths, installer: FakeInstaller())
        model.refreshLibrary()
        XCTAssertEqual(model.library.map(\.title), ["Novšia", "Staršia"])
    }

    func testAFinishedBookAppearsWithoutAnythingElse() async throws {
        let paths = AppPaths.temporary()
        let recorder = Recorder()
        let model = AppModel(paths: paths, installer: { let i = FakeInstaller(); i.installed = ["sk"]; return i }(),
                             run: { request, progress in
            try self.makeBook(in: paths.library, title: request.book.title, created: "2026-09-29T11:00:00+00:00")
            return try await recorder.run(request, progress: progress)
        })
        await model.open(AppModelBookTests.fixtures.appendingPathComponent("ukazka.md"))
        await model.make()
        for _ in 0..<50 { await Task.yield() }
        XCTAssertEqual(model.library.count, 1)
    }

    func testConvertingKeepsTheScreenAwake() async {
        let recorder = Recorder(); recorder.hold = true
        let model = AppModel(paths: .temporary(), installer: { let i = FakeInstaller(); i.installed = ["sk"]; return i }(),
                             run: recorder.run)
        XCTAssertFalse(model.keepsScreenAwake)
        await model.open(AppModelBookTests.fixtures.appendingPathComponent("ukazka.md"))
        await model.make()
        for _ in 0..<30 { await Task.yield() }
        XCTAssertTrue(model.keepsScreenAwake)
        recorder.release()
        for _ in 0..<30 { await Task.yield() }
        XCTAssertFalse(model.keepsScreenAwake)
    }

    func testOnlyBooksCanBeChosen() {
        let types = AppModel(paths: .temporary(), installer: FakeInstaller()).importTypes
        XCTAssertTrue(types.contains(.pdf))
        XCTAssertTrue(types.contains(UTType("org.idpf.epub-container")!))
        XCTAssertTrue(types.contains(UTType(filenameExtension: "md")!))
    }

    func testTheAppOpensOnTheLibrary() {
        XCTAssertTrue(String(describing: RootView.readyScreen).contains("LibraryView"))
    }
}
