import XCTest
@testable import AudiobookifyKit

final class HandOffTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000_000)
    private func temp() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    private func request(at time: Double = 1_000_000) -> HandOffRequest {
        HandOffRequest(id: "abc", file: "kniha.epub", chapters: [0, 2], language: "sk", speed: "normal",
                       singleFile: false, requestedAt: time)
    }

    // Presence
    func testTheMacSeenUnderThreeMinutesAgoIsThere() {
        XCTAssertTrue(HandOff.isMacThere(seen: now.timeIntervalSince1970 - 179, now: now))
        XCTAssertFalse(HandOff.isMacThere(seen: now.timeIntervalSince1970 - 181, now: now))
        XCTAssertFalse(HandOff.isMacThere(seen: nil, now: now))
    }

    // Records
    func testRequestAndClaimRoundTrip() throws {
        let folder = try temp()
        try HandOff.write(request(), named: HandOff.requestFile, in: folder)
        try HandOff.write(HandOffClaim(updatedAt: 5, fraction: 0.4), named: HandOff.claimFile, in: folder)
        XCTAssertEqual(HandOff.read(HandOffRequest.self, named: HandOff.requestFile, in: folder), request())
        XCTAssertEqual(HandOff.read(HandOffClaim.self, named: HandOff.claimFile, in: folder), HandOffClaim(updatedAt: 5, fraction: 0.4))
    }

    func testARequestMissingAFieldIsIgnored() throws {
        let folder = try temp()
        try Data(#"{"id":"abc","file":"kniha.epub"}"#.utf8).write(to: folder.appendingPathComponent(HandOff.requestFile))
        XCTAssertNil(HandOff.read(HandOffRequest.self, named: HandOff.requestFile, in: folder))
    }

    func testWritingIntoAFolderThatIsGoneFails() throws {
        let gone = try temp().appendingPathComponent("gone")
        XCTAssertThrowsError(try HandOff.write(HandOffClaim(updatedAt: 1, fraction: nil), named: HandOff.claimFile, in: gone))
        XCTAssertFalse(FileManager.default.fileExists(atPath: gone.path), "a claim never brings a folder back")
    }

    func testSendingCopiesTheBookThenWritesTheRequest() throws {
        let library = try temp(), here = try temp()
        let book = here.appendingPathComponent("Ľúbostná kniha.md")
        try Data("# Kniha".utf8).write(to: book)
        let sent = HandOffRequest(id: "abc", file: book.lastPathComponent, chapters: nil, language: nil,
                                  speed: "normal", singleFile: true, requestedAt: 1)
        let folder = try HandOff.send(sent, book: book, into: library)
        XCTAssertEqual(folder, HandOff.folder(for: "abc", in: library))
        XCTAssertEqual(Set(ComposedNames.namesOnDisk(in: folder)),
                       [book.lastPathComponent.precomposedStringWithCanonicalMapping, HandOff.requestFile])
        XCTAssertEqual(HandOff.read(HandOffRequest.self, named: HandOff.requestFile, in: folder), sent)
        XCTAssertTrue(FileManager.default.fileExists(atPath: book.path), "the phone keeps its own copy")
    }

    func testRemovingAFolderThatIsGoneIsQuiet() throws {
        HandOff.remove(try temp().appendingPathComponent("gone"))
    }

    // Status (phone)
    private func status(_ snapshot: HandOffSnapshot, listed: Bool = false, lastHeard: Double = 1_000_000,
                        macThere: Bool = false, at time: Double) -> HandOffStatus {
        HandOff.status(snapshot, bookListed: listed, lastHeard: Date(timeIntervalSince1970: lastHeard),
                       macThere: macThere, now: Date(timeIntervalSince1970: time))
    }

    func testAStaleClaimIsNotTakenBackSoonAfterThePhoneLooksAgain() {
        // Back from a long sleep, the phone's copy of claim.json is old until iCloud brings the new one.
        let stale = HandOffSnapshot(request: request(), claim: HandOffClaim(updatedAt: 1_000_000, fraction: 0.2), failure: nil)
        XCTAssertEqual(status(stale, lastHeard: 1_005_000, at: 1_005_010), .making(fraction: 0.2))
        XCTAssertEqual(status(stale, lastHeard: 1_005_000, at: 1_005_180), .takeBack)
    }

    func testAGoneFolderWaitsAsLongAsTheMacIsThere() {
        // A big book takes a while to upload after the Mac removes the request.
        XCTAssertEqual(status(.gone, lastHeard: 1_000_500, macThere: true, at: 1_009_000), .finishing)
    }

    func testUnclaimedForThreeMinutesIsTakenBack() {
        let sent = HandOffSnapshot(request: request(), claim: nil, failure: nil)
        XCTAssertEqual(status(sent, at: 1_000_179), .sent)
        XCTAssertEqual(status(sent, at: 1_000_180), .takeBack)
    }

    func testAFreshClaimShowsItsFraction() {
        let claimed = HandOffSnapshot(request: request(), claim: HandOffClaim(updatedAt: 1_000_500, fraction: 0.4), failure: nil)
        XCTAssertEqual(status(claimed, at: 1_000_600), .making(fraction: 0.4))
    }

    func testAClaimStaleForThreeMinutesIsTakenBack() {
        let claimed = HandOffSnapshot(request: request(), claim: HandOffClaim(updatedAt: 1_000_500, fraction: 0.4), failure: nil)
        XCTAssertEqual(status(claimed, at: 1_000_680), .takeBack)
    }

    func testAFailureEndsIt() {
        let failed = HandOffSnapshot(request: request(), claim: nil, failure: HandOffFailure(message: "m", suggestion: "s"))
        XCTAssertEqual(status(failed, at: 1_000_001), .failed(message: "m", suggestion: "s"))
    }

    func testTheBookListedIsDoneWhateverTheFolderSays() {
        let failed = HandOffSnapshot(request: request(), claim: nil, failure: HandOffFailure(message: "m", suggestion: "s"))
        XCTAssertEqual(status(failed, listed: true, at: 1_000_001), .done)
        XCTAssertEqual(status(.gone, listed: true, at: 1_000_001), .done)
    }

    func testAGoneFolderWaitsForTheBook() {
        XCTAssertEqual(status(.gone, lastHeard: 1_000_500, at: 1_000_600), .finishing)
        XCTAssertEqual(status(.gone, lastHeard: 1_000_500, at: 1_000_680), .takeBack)
    }

    func testLastHeardMovesWithAFresherClaim() {
        let previous = Date(timeIntervalSince1970: 100)
        let claimed = HandOffSnapshot(request: request(), claim: HandOffClaim(updatedAt: 200, fraction: nil), failure: nil)
        XCTAssertEqual(HandOff.lastHeard(previous, claimed), Date(timeIntervalSince1970: 200))
        XCTAssertEqual(HandOff.lastHeard(Date(timeIntervalSince1970: 300), claimed), Date(timeIntervalSince1970: 300))
        XCTAssertEqual(HandOff.lastHeard(previous, .gone), previous)
    }

    // Claim rule (Mac)
    func testOnlyCompleteUnfailedRequestsNotTakenAreClaimed() {
        let folders: [String: RequestFolderFacts] = [
            "new": .init(hasRequest: true, hasFailure: false),
            "halfSynced": .init(hasRequest: false, hasFailure: false),
            "failed": .init(hasRequest: true, hasFailure: true),
            "mine": .init(hasRequest: true, hasFailure: false),
        ]
        XCTAssertEqual(MacTake.toClaim(folders, taken: ["mine"]), ["new"])
    }

    func testARequestClaimedByAnEarlierRunIsClaimedAgain() {
        // A claim.json left by a Mac app that quit is not this run's claim.
        XCTAssertEqual(MacTake.toClaim(["old": .init(hasRequest: true, hasFailure: false)], taken: []), ["old"])
    }

    func testAFolderGoneWhileTakenIsCancelled() {
        XCTAssertEqual(MacTake.gone(["a", "b"], present: ["b", "c"]), ["a"])
    }

    // Wording
    func testOnMacWording() {
        XCTAssertEqual(Wording.onMac(fraction: nil), "Being made on your Mac")
        XCTAssertEqual(Wording.onMac(fraction: 0.4), "Being made on your Mac · 40 %")
        XCTAssertTrue(Wording.all.contains(Wording.fromIPhone))
    }

    // Request folders
    private let library = URL(fileURLWithPath: "/c/Documents")
    private func item(_ path: String, downloaded: Bool = true) -> CloudItem {
        CloudItem(url: library.appendingPathComponent(path), isDownloaded: downloaded, isDownloading: false, percent: 0)
    }

    func testRequestFoldersAreFoundAndBooksAreNot() {
        let folders = RequestIndex.folders(from: [
            item(".requests/abc/request.json"), item(".requests/abc/kniha.epub", downloaded: false),
            item("Kniha/audiobook.json"), item(".requests/abc"),
        ], in: library)
        XCTAssertEqual(Array(folders.keys), ["abc"])
        XCTAssertEqual(folders["abc"]?.downloaded, ["request.json"])
        XCTAssertEqual(folders["abc"]?.present, ["request.json", "kniha.epub"])
        XCTAssertEqual(folders["abc"]?.facts, RequestFolderFacts(hasRequest: true, hasFailure: false))
    }

    func testARequestStillInICloudIsNotYetARequest() {
        let folders = RequestIndex.folders(from: [item(".requests/abc/request.json", downloaded: false)], in: library)
        XCTAssertEqual(folders["abc"]?.facts.hasRequest, false)
    }

    func testTheRecordsAreFetchedAndTheBookOnlyOnTheMac() {
        let items = [item(".requests/abc/request.json", downloaded: false), item(".requests/abc/kniha.epub", downloaded: false),
                     item(".requests/abc/claim.json")]
        XCTAssertEqual(RequestIndex.toFetch(items, in: library, books: false).map(\.lastPathComponent), ["request.json"])
        XCTAssertEqual(Set(RequestIndex.toFetch(items, in: library, books: true).map(\.lastPathComponent)),
                       ["request.json", "kniha.epub"])
    }

    @MainActor
    func testAFolderWatcherReadsTheRecords() throws {
        let library = try temp()
        let folder = HandOff.folder(for: "abc", in: library)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try HandOff.write(request(), named: HandOff.requestFile, in: folder)
        try HandOff.write(HandOffClaim(updatedAt: 7, fraction: 0.5), named: HandOff.claimFile, in: folder)
        let watcher = FolderRequestWatcher(library: library)
        watcher.refresh()
        XCTAssertEqual(watcher.folders["abc"]?.snapshot(),
                       HandOffSnapshot(request: request(), claim: HandOffClaim(updatedAt: 7, fraction: 0.5), failure: nil))
    }

    func testARecordWithANewerVersionInICloudIsFetchedAgain() {
        // Seen on the phone: claim.json fetched once kept its first version, so the Mac looked gone.
        let stale = CloudItem(url: library.appendingPathComponent(".requests/abc/claim.json"), isDownloaded: true,
                              isDownloading: false, percent: 100, isCurrent: false)
        let current = CloudItem(url: library.appendingPathComponent(".requests/abc/request.json"), isDownloaded: true,
                                isDownloading: false, percent: 100, isCurrent: true)
        XCTAssertEqual(RequestIndex.toFetch([stale, current], in: library, books: false).map(\.lastPathComponent), ["claim.json"])
    }

    // While the Mac is there it makes the book: the phone makes it only once the Mac is gone.
    func testWhileTheMacIsThereAQuietClaimIsNotTakenBack() {
        let quiet = HandOffSnapshot(request: request(), claim: HandOffClaim(updatedAt: 1_000_000, fraction: 0.3), failure: nil)
        XCTAssertEqual(status(quiet, macThere: true, at: 1_009_000), .making(fraction: 0.3))
    }

    func testWhileTheMacIsThereAnUnclaimedRequestWaits() {
        let sent = HandOffSnapshot(request: request(), claim: nil, failure: nil)
        XCTAssertEqual(status(sent, macThere: true, at: 1_009_000), .sent)
    }

    func testABookTheMacGaveBackIsMadeHereEvenWithTheMacThere() {
        let returned = HandOffSnapshot(request: request(), claim: nil, failure: nil, returned: true)
        XCTAssertEqual(status(returned, macThere: true, at: 1_000_001), .takeBack)
    }

    func testAReturnedRecordRoundTrips() throws {
        let folder = try temp()
        try HandOff.write(HandOffReturn(at: 5), named: HandOff.returnedFile, in: folder)
        let read = RequestFolder(id: "x", url: folder, downloaded: [HandOff.returnedFile], present: [HandOff.returnedFile]).snapshot()
        XCTAssertTrue(read.returned)
    }

    func testABookGivenBackIsNotClaimedAgainAfterARestart() {
        let folders: [String: RequestFolderFacts] = ["back": .init(hasRequest: true, hasFailure: false, hasReturn: true)]
        XCTAssertEqual(MacTake.toClaim(folders, taken: []), [])
    }
}
