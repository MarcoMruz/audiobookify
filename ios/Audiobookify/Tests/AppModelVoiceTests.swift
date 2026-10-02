import AudiobookifyKit
import XCTest
@testable import Audiobookify

@MainActor
final class AppModelVoiceTests: XCTestCase {
    let markdown = AppModelBookTests.fixtures.appendingPathComponent("ukazka.md")
    var macSeen: Double?
    var macVoices: [String: MacVoice] = [:]
    let defaults = UserDefaults(suiteName: UUID().uuidString)!

    private func model() -> AppModel {
        let library = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return AppModel(paths: .temporary(), installer: FakeInstaller(), run: Recorder().run, location: .cloud(library),
                        watcher: FakeWatcher(), listening: ListeningStore(local: MemoryShelf(), cloud: MemoryShelf()),
                        defaults: defaults, macSeen: { [unowned self] in self.macSeen },
                        requests: FolderRequestWatcher(library: library),
                        macVoicesData: { [unowned self] in MacVoices.encode(self.macVoices) })
    }

    func testAloneTheVoiceLineIsHiddenAndTheBookIsQuick() async {
        macSeen = nil
        let model = model()
        await model.open(markdown)
        XCTAssertEqual(model.offeredVoices, [.quick])
        XCTAssertFalse(model.showsVoiceLine)
        XCTAssertEqual(model.draft?.voice, .quick)
    }

    func testWithTheMacThereItsVoicesAreOffered() async {
        macSeen = Date().timeIntervalSince1970 - 30
        let model = model()
        await model.open(markdown)
        model.draft?.language = Language.english
        XCTAssertEqual(model.offeredVoices, [.natural, .quick, .expressive])
        XCTAssertTrue(model.showsVoiceLine)
    }

    func testHerPickIsUsedWhenOfferedAndRemembered() async {
        macSeen = Date().timeIntervalSince1970 - 30
        let first = model()
        await first.open(markdown)
        first.chooseVoice(.natural)
        XCTAssertEqual(first.draft?.voice, .natural)
        let again = model()
        await again.open(markdown)
        XCTAssertEqual(again.draft?.voice, .natural, "remembered for this language")
    }

    func testAPickNotOfferedNowIsKeptButNotUsed() async {
        macSeen = Date().timeIntervalSince1970 - 30
        let first = model()
        await first.open(markdown)
        first.chooseVoice(.natural)
        macSeen = nil
        let away = model()
        await away.open(markdown)
        XCTAssertEqual(away.draft?.voice, .quick, "the Mac is not there to make it")
        macSeen = Date().timeIntervalSince1970 - 30
        let back = model()
        await back.open(markdown)
        XCTAssertEqual(back.draft?.voice, .natural)
    }

    func testChangingTheLanguagePicksThatLanguagesVoice() async {
        macSeen = Date().timeIntervalSince1970 - 30
        let model = model()
        await model.open(markdown)
        model.draft?.language = Language.english
        model.chooseVoice(.expressive)
        model.draft?.language = Language.slovak
        model.languageChanged()
        XCTAssertEqual(model.draft?.voice, .quick, "Slovak has no Expressive")
    }

    func testTheMakingRequestCarriesTheVoice() async {
        macSeen = nil
        let model = model()
        await model.open(markdown)
        XCTAssertEqual(model.draft?.request().voice, .quick)
    }

    // Cards
    func testACardSaysWhatTheVoiceIsAndHowLongThisBookTakesOnTheMac() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let noon = Date(timeIntervalSince1970: 1_789_992_000)
        let lines = VoiceCards.lines(.natural, characters: 100_000, macVoice: MacVoice(installed: true, secondsPerCharacter: 0.162),
                                     now: noon, calendar: calendar)
        XCTAssertEqual(lines, ["Sounds like a person reading.", "This book: about 4 hours and 30 minutes · ready around 16:30"])
    }

    func testWithoutTheMacsPaceACardSaysNoTime() {
        XCTAssertEqual(VoiceCards.lines(.quick, characters: 100_000, macVoice: nil, now: Date(), calendar: .current),
                       ["Clear, a little machine-like."])
    }
}
