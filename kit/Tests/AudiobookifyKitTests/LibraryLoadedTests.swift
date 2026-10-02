import XCTest
@testable import AudiobookifyKit

@MainActor
final class LibraryLoadedTests: XCTestCase {
    func testAFolderLibraryHasLoadedOnceItHasBeenListed() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let watcher = FolderWatcher(folder: folder)
        XCTAssertFalse(watcher.hasLoaded, "nothing is known before the first listing")
        watcher.start()
        XCTAssertTrue(watcher.hasLoaded)
    }

    func testAnICloudLibraryHasNotLoadedBeforeICloudAnswers() {
        XCTAssertFalse(CloudWatcher(library: URL(fileURLWithPath: "/c/Documents")).hasLoaded)
    }

    func testTheLoadingWordsAreInPlainLanguage() {
        XCTAssertTrue(Wording.all.contains(Wording.loadingLibrary))
    }
}
