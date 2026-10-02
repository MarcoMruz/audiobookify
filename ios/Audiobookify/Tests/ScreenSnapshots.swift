import AudiobookifyKit
import SwiftUI
import XCTest
@testable import Audiobookify

/// Renders the screens that cannot be reached without tapping, into the
/// temporary folder, so they can be looked at. Each must draw something.
@MainActor
final class ScreenSnapshots: XCTestCase {
    private func snapshot<V: View>(_ view: V, named name: String) throws -> URL {
        // Only a window in the app's scene draws on iOS 26.
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("abk-\(name).png")
        try XCTUnwrap(image.pngData()).write(to: url)
        XCTAssertGreaterThan(Self.inkedPixels(image), 2_000, "\(name) drew nothing")
        window.isHidden = true
        print("SNAPSHOT \(url.path)")
        return url
    }

    func testTheLoadingSkeletonsDraw() throws {
        _ = try snapshot(NavigationStack { ScrollView { ShelvesSkeleton() } }, named: "shelves-loading")
        _ = try snapshot(NavigationStack { ScrollView { SearchSkeleton() } }, named: "search-loading")
        let plain = LibraryBook.sample()
        let coming = LibraryBook(stableID: "c", title: "Na ceste", author: "A", folder: plain.folder, kind: "chapters",
                                 chapterCount: 1, totalSeconds: 60, created: "", chapters: plain.chapters, coverComing: true)
        _ = try snapshot(HStack(alignment: .top, spacing: 14) { ShelfBookCard(book: coming); ShelfBookCard(book: plain) }
            .padding(20), named: "cover-loading")
    }

    func testTheVoiceSheetDraws() async throws {
        let library = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let model = AppModel(paths: .temporary(), installer: FakeInstaller(), location: .cloud(library), watcher: FakeWatcher(),
                             listening: ListeningStore(local: MemoryShelf(), cloud: MemoryShelf()),
                             defaults: UserDefaults(suiteName: UUID().uuidString)!,
                             macSeen: { Date().timeIntervalSince1970 - 30 }, requests: FolderRequestWatcher(library: library),
                             macVoicesData: { MacVoices.encode(["natural-en": MacVoice(installed: true, secondsPerCharacter: 0.02),
                                                                 "quick-en": MacVoice(installed: true, secondsPerCharacter: 0.0004)]) })
        await model.open(AppModelBookTests.fixtures.appendingPathComponent("ukazka.md"))
        model.draft?.language = Language.english
        model.languageChanged()
        _ = try snapshot(NavigationStack { VoiceSheet(model: model) }, named: "voices")
        _ = try snapshot(NavigationStack { ConfirmView(model: model, draft: Binding(get: { model.draft! }, set: { model.draft = $0 }),
                                                       isFetchingVoice: nil, onMake: {}, onCancel: {}) }, named: "confirm")
    }

    func testTheBookAndPlayerScreensDraw() async throws {
        let paths = AppPaths.temporary()
        let model = AppModel(paths: paths, installer: FakeInstaller())
        let book = LibraryBook.sample(files: ["01 Úvod.m4a", "02 Soľ nad zlato.m4a", "03 Koniec.m4a"])
        let urls = [try snapshot(NavigationStack { BookView(model: model, book: book) }, named: "book"),
                    try snapshot(PlayerSheet(model: model), named: "player"),
                    try snapshot(NavigationStack { LibraryView(model: model) }, named: "library"),
                    try snapshot(NavigationStack { ShelvesView(model: model) }, named: "shelves"),
                    try snapshot(NavigationStack { ShelfView(model: model, name: "Rozprávky") }, named: "shelf")]
        XCTAssertEqual(urls.count, 5)
    }

    /// Pixels clearly darker than a blank screen.
    private static func inkedPixels(_ image: UIImage) -> Int {
        guard let cg = image.cgImage, let data = cg.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { return 0 }
        let step = cg.bitsPerPixel / 8
        return stride(from: 0, to: CFDataGetLength(data) - step, by: step).filter { Int(bytes[$0]) < 128 }.count
    }
}
