import XCTest
@testable import AudiobookifyKit

struct ListenedBook: ListenableBook {
    var stableID = "66bd1f71168c42228e69bcd83c259edc"
    var folderName = "Povesti"
    var chapterFiles = ["01.m4a", "02.m4a"]
}

final class ListeningTests: XCTestCase {
    let povesti = ListenedBook()

    func testMarksAsTheMacKeepsThem() {
        var record = ListeningRecord()
        XCTAssertFalse(record.isFavourite)
        XCTAssertFalse(record.isFinished(povesti))
        record = record.finishing(chapter: "01.m4a", at: 10)
        XCTAssertTrue(record.isFinished(chapter: "01.m4a"))
        XCTAssertFalse(record.isFinished(povesti))
        record = record.finishing(chapter: "02.m4a", at: 11)
        XCTAssertTrue(record.isFinished(povesti))
        XCTAssertFalse(record.unfinishing(chapter: "02.m4a", at: 12).isFinished(povesti))
        let whole = ListeningRecord().finishingBook(povesti, at: 20)
        XCTAssertTrue(whole.isFinished(povesti))
        XCTAssertFalse(whole.unfinishingBook(povesti, at: 21).isFinished(chapter: "01.m4a"))
        XCTAssertFalse(ListeningRecord().isFinished(ListenedBook(chapterFiles: [])))
    }

    func testAChosenGenreIsKeptAndTheLaterChoiceWins() throws {
        XCTAssertNil(ListeningRecord().genre)
        let phone = ListeningRecord().choosingGenre("Rozprávky", at: 10)
        let mac = ListeningRecord().choosingGenre("Detektívky", at: 20)
        XCTAssertEqual(phone.merged(with: mac).genre, "Detektívky")
        XCTAssertEqual(mac.merged(with: phone).genre, "Detektívky")
        XCTAssertNil(mac.choosingGenre(nil, at: 30).merged(with: mac).genre, "going back to the book's own genre wins too")
        let same = ListeningRecord().choosingGenre("B", at: 5).merged(with: ListeningRecord().choosingGenre("A", at: 5))
        XCTAssertEqual(same, ListeningRecord().choosingGenre("A", at: 5).merged(with: ListeningRecord().choosingGenre("B", at: 5)),
                       "both devices reach the same answer")
        XCTAssertEqual(ListeningRecord.decode(phone.encoded())?.genre, "Rozprávky")
    }

    func testBothDevicesChangesSurvive() {
        let mac = ListeningRecord().finishing(chapter: "02.m4a", at: 100)
        let phone = ListeningRecord().favouriting(true, at: 200)
        for merged in [mac.merged(with: phone), phone.merged(with: mac)] {
            XCTAssertTrue(merged.isFavourite); XCTAssertTrue(merged.isFinished(chapter: "02.m4a"))
        }
        let older = ListeningRecord().favouriting(true, at: 100), newer = ListeningRecord().favouriting(false, at: 200)
        XCTAssertFalse(older.merged(with: newer).isFavourite); XCTAssertFalse(newer.merged(with: older).isFavourite)
        let tieA = ListeningRecord().favouriting(true, at: 50), tieB = ListeningRecord().favouriting(false, at: 50)
        XCTAssertEqual(tieA.merged(with: tieB), tieB.merged(with: tieA))
    }

    func testAnOlderPlaceNeverRewindsHer() {
        let here = ListeningRecord().placing(ResumePosition(file: "02.m4a", seconds: 300, at: 200))
        let stale = ListeningRecord().placing(ResumePosition(file: "01.m4a", seconds: 10, at: 100))
        XCTAssertEqual(here.merged(with: stale).position?.seconds, 300)
        XCTAssertEqual(stale.merged(with: here).position?.seconds, 300)
    }

    func testFinishingTheBookOnOneDeviceClearsThePlaceOnBoth() {
        let placed = ListeningRecord().placing(ResumePosition(file: "02.m4a", seconds: 300, at: 200))
        let cleared = placed.placing(nil, at: 250)
        XCTAssertNil(cleared.position)
        XCTAssertNil(placed.merged(with: cleared).position)
        XCTAssertNil(cleared.merged(with: placed).position)
    }

    func testOldRecordsWithoutAPlaceStillRead() {
        let mac = #"{"favourite":{"isOn":true,"at":5},"chapters":{"01.mp3":{"isOn":true,"at":6}}}"#
        let record = ListeningRecord.decode(Data(mac.utf8))
        XCTAssertEqual(record?.isFavourite, true)
        XCTAssertNil(record?.position)
        XCTAssertNil(ListeningRecord.decode(Data("{nonsense".utf8)))
        XCTAssertNil(ListeningRecord.decode(Data(#"{"a format":"from a newer version"}"#.utf8)),
                     "a newer version's data must not read as an empty record, or it would be overwritten")
    }

    @MainActor
    func testTheStoreKeepsTheChosenGenreOnBothDevices() {
        let local = MemoryShelf(), cloud = MemoryShelf()
        let store = ListeningStore(local: local, cloud: cloud, now: { 100 })
        XCTAssertNil(store.chosenGenre(for: povesti))
        store.setGenre("Rozprávky", for: povesti)
        XCTAssertEqual(ListeningStore(local: MemoryShelf(), cloud: cloud, now: { 100 }).chosenGenre(for: povesti), "Rozprávky")
        store.setGenre(nil, for: povesti)
        XCTAssertNil(store.chosenGenre(for: povesti))
    }

    @MainActor
    func testTheStoreKeepsHereAndMirrorsToICloud() {
        var clock = 1000.0
        let local = MemoryShelf(), cloud = MemoryShelf()
        let store = ListeningStore(local: local, cloud: cloud, now: { clock })
        store.setFavourite(true, for: povesti)
        let key = ListeningKey.book(povesti)
        XCTAssertNotNil(local.data(forKey: key)); XCTAssertEqual(cloud.data(forKey: key), local.data(forKey: key))
        store.setPosition(ResumePosition(file: "02.m4a", seconds: 42, at: clock), for: povesti)
        XCTAssertEqual(ListeningStore(local: local, cloud: MemoryShelf(), now: { clock }).position(for: povesti)?.seconds, 42)
        clock += 10
        cloud.set(ListeningRecord().favouriting(false, at: clock + 50).encoded(), forKey: key)
        store.cloudChanged(keys: [key])
        XCTAssertFalse(store.isFavourite(povesti))
        XCTAssertEqual(store.position(for: povesti)?.seconds, 42, "the other device's change did not wipe the place")
    }

    @MainActor
    func testReachingTheEndMarksTheChapterOnce() {
        let cloud = MemoryShelf()
        let store = ListeningStore(local: MemoryShelf(), cloud: cloud, now: { 1 })
        store.finished(chapter: "01.m4a", of: povesti)
        let first = cloud.data(forKey: ListeningKey.book(povesti))
        store.finished(chapter: "01.m4a", of: povesti)
        XCTAssertEqual(cloud.data(forKey: ListeningKey.book(povesti)), first)
        XCTAssertTrue(store.isFinished(chapter: "01.m4a", of: povesti))
    }

    func testTheKitKeyIsTheMacKey() {
        XCTAssertEqual(ListeningKey.book(povesti), "book:32fcd9de1b9f09ebf699e21f9c7bff83")
        XCTAssertEqual(ListeningKey.book(ListenedBook(stableID: "", folderName: "Povesti (2)")), "book:7cbb774d31e3fb951997a474378d0ed7")
    }
}
