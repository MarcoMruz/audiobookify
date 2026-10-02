import XCTest
@testable import AudiobookifyKit

final class ReadingVoiceTests: XCTestCase {
    // Offers
    func testAloneThePhoneOffersQuickOnly() {
        XCTAssertEqual(VoiceOffers.onPhone(language: "sk", macThere: false), [.quick])
        XCTAssertEqual(VoiceOffers.onPhone(language: "en", macThere: false), [.quick])
    }

    func testWithTheMacThereItsVoicesAreOfferedNaturalFirst() {
        XCTAssertEqual(VoiceOffers.onPhone(language: "sk", macThere: true), [.natural, .quick])
        XCTAssertEqual(VoiceOffers.onPhone(language: "en", macThere: true), [.natural, .quick, .expressive])
    }

    func testOnlyQuickIsMadeOnThePhone() {
        XCTAssertFalse(ReadingVoice.quick.isMacOnly)
        XCTAssertTrue(ReadingVoice.natural.isMacOnly)
        XCTAssertTrue(ReadingVoice.expressive.isMacOnly)
    }

    // Memory
    private func defaults() -> UserDefaults { UserDefaults(suiteName: UUID().uuidString)! }

    func testFirstTimeOnThePhoneIsQuick() {
        XCTAssertEqual(VoiceMemory(defaults: defaults()).choice(for: "en", offered: [.natural, .quick]), .quick)
    }

    func testHerPickIsRememberedPerLanguage() {
        let memory = VoiceMemory(defaults: defaults())
        memory.set(.natural, for: "en")
        XCTAssertEqual(memory.choice(for: "en", offered: [.natural, .quick]), .natural)
        XCTAssertEqual(memory.choice(for: "sk", offered: [.natural, .quick]), .quick)
    }

    func testAPickNotOfferedNowFallsBackButIsKept() {
        let memory = VoiceMemory(defaults: defaults())
        memory.set(.natural, for: "en")
        XCTAssertEqual(memory.choice(for: "en", offered: [.quick]), .quick)
        XCTAssertEqual(memory.choice(for: "en", offered: [.natural, .quick]), .natural, "kept for when the Mac is back")
    }

    // The Mac's voices
    func testTheMacsVoicesRoundTrip() {
        let voices = [MacVoices.key(.natural, "en"): MacVoice(installed: true, secondsPerCharacter: 0.01),
                      MacVoices.key(.quick, "sk"): MacVoice(installed: true, secondsPerCharacter: nil)]
        XCTAssertEqual(MacVoices.decode(MacVoices.encode(voices)), voices)
        XCTAssertEqual(MacVoices.key(.natural, "sk"), "natural-sk")
    }

    func testNothingOrGarbageIsNoVoices() {
        XCTAssertEqual(MacVoices.decode(nil), [:])
        XCTAssertEqual(MacVoices.decode(Data("not json".utf8)), [:])
    }

    // Requests
    func testAnOldRequestWithoutAVoiceStillReads() throws {
        let old = #"{"id":"a","file":"k.md","chapters":null,"language":"sk","speed":"normal","singleFile":false,"requestedAt":1}"#
        let request = try JSONDecoder().decode(HandOffRequest.self, from: Data(old.utf8))
        XCTAssertNil(request.voice)
        XCTAssertEqual(request.readingVoice, .quick)
    }

    func testARequestCarriesItsVoice() throws {
        let sent = HandOffRequest(id: "a", file: "k.md", chapters: nil, language: "en", speed: "normal", singleFile: false,
                                  requestedAt: 1, voice: "natural")
        let read = try JSONDecoder().decode(HandOffRequest.self, from: JSONEncoder().encode(sent))
        XCTAssertEqual(read.readingVoice, .natural)
    }

    // Wording
    func testTheVoiceWordsArePlainAndListed() {
        XCTAssertEqual(ReadingVoice.natural.label, "Natural")
        XCTAssertEqual(ReadingVoice.quick.blurb, "Clear, a little machine-like.")
        [Wording.voice, Wording.chooseVoice, Wording.listen, Wording.madeOnMac, Wording.waitingForMac,
         Wording.macCouldNotMake, Wording.macCouldNotMakeSuggestion].forEach { XCTAssertTrue(Wording.all.contains($0), $0) }
    }

    func testThisBooksTimeOnACard() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let noon = Date(timeIntervalSince1970: 1_789_992_000)
        XCTAssertEqual(Wording.thisBook(seconds: 16_200, now: noon, calendar: calendar),
                       "This book: about 4 hours and 30 minutes · ready around 16:30")
    }
}
