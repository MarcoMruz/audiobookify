import XCTest
@testable import AudiobookifyKit

final class WordingTests: XCTestCase {
    func testTheMacsWords() {
        XCTAssertEqual(SpeedPreset.allCases.map(Wording.speed), ["Slower", "Normal", "Faster"])
        XCTAssertEqual(Wording.language("sk"), "Slovak")
        XCTAssertEqual(Wording.language("en"), "English")
        XCTAssertEqual(Wording.language("de"), "English")
        XCTAssertEqual(OutputChoice.separateChapters.label, "One file per chapter")
        XCTAssertEqual(OutputChoice.singleFile.label, "Join into one file")
        XCTAssertEqual(Wording.waiting(position: 1), "Next to be made")
        XCTAssertEqual(Wording.waiting(position: 2), "Waiting — 2nd in line")
        XCTAssertEqual(Wording.waiting(position: 3), "Waiting — 3rd in line")
        XCTAssertEqual(Wording.waiting(position: 7), "Waiting — 7th in line")
        XCTAssertEqual(Wording.downloadDetail(done: 18_400_000, total: 63_201_294), "18 MB of 63 MB")
        XCTAssertEqual(Wording.downloadDetail(done: 0, total: nil), "This happens once. It can be used offline afterwards.")
        XCTAssertEqual(Wording.chaptersChosen(12, of: 12), "All 12")
        XCTAssertEqual(Wording.chaptersChosen(3, of: 12), "3 of 12")
        XCTAssertEqual(Wording.chaptersChosen(1, of: 1), "All")
    }

    func testProgressSaysWhatIsHappeningAndHowLongIsLeft() {
        XCTAssertEqual(Wording.progress(message: "Reading Úvod", secondsRemaining: nil), "Reading Úvod")
        XCTAssertEqual(Wording.progress(message: "Reading Úvod", secondsRemaining: 600), "Reading Úvod · About 10 minutes left")
    }

    func testNothingSheSeesUsesJargon() {
        let banned = ["piper", "onnx", "kokoro", "mlx", "espeak", "sidecar", "python", "json", "stdout",
                      "m4a", "m4b", "pcm", "aac", "sk_sk", "en_us"]
        let errors: [PlainError] = [ConversionError.voiceMissing, ConversionError.audioNotSaved, ConversionError.unexpected,
                                    ReadingError.drmProtected, ReadingError.unreadableFile, ReadingError.noTextFound,
                                    ReadingError.noChaptersChosen, ReadingError.scannedNotSupported, ReadingError.unsupportedFile,
                                    PlaybackError.nothingToPlay, PlaybackError.audioFileMissing, PlaybackError.couldNotPlay,
                                    CloudProblem.downloadFailed]
        let texts = Wording.all + OutputChoice.allCases.flatMap { [$0.label, $0.explanation] }
            + SpeedPreset.allCases.map(Wording.speed) + errors.flatMap { [$0.message, $0.suggestion] }
        for text in texts {
            let lower = text.lowercased()
            XCTAssertFalse(text.isEmpty)
            banned.forEach { XCTAssertFalse(lower.contains($0), "\"\(text)\" says \($0)") }
        }
    }

    func testTheBackgroundWordsAreCalm() {
        XCTAssertEqual(Wording.makingBook("Malý princ"), "Making “Malý princ”")
        XCTAssertEqual(Wording.moreWaiting(0), "")
        XCTAssertEqual(Wording.moreWaiting(1), "1 more waiting")
        XCTAssertEqual(Wording.moreWaiting(3), "3 more waiting")
        XCTAssertEqual(Wording.bookReady("Malý princ"), "“Malý princ” is ready.")
        XCTAssertEqual(Wording.couldNotMake("Malý princ"), "Couldn't make “Malý princ”.")
        XCTAssertEqual(Wording.pausedMaking("Malý princ"), "Paused making “Malý princ”.")
        XCTAssertTrue(Wording.all.contains(Wording.tapToListen))
        XCTAssertTrue(Wording.all.contains(Wording.openToCarryOn))
    }

    func testATappedNoticeExplainsWhereThingsStand() {
        XCTAssertEqual(Wording.couldNotBeMade("Malý princ"), "“Malý princ” couldn't be made")
        XCTAssertEqual(Wording.othersStillMaking(0), "")
        XCTAssertEqual(Wording.othersStillMaking(1), "The other book is still being made.")
        XCTAssertEqual(Wording.othersStillMaking(2), "The other 2 books are still being made.")
        XCTAssertEqual(Wording.makingAgain("Malý princ"), "Making “Malý princ” again")
        XCTAssertTrue(Wording.all.contains(Wording.nothingAdded))
        XCTAssertTrue(Wording.all.contains(Wording.pausedExplained))
    }

    func testAPausedBookSaysItCarriesOn() {
        XCTAssertTrue(Wording.pausedExplained.contains("from where it stopped"))
        XCTAssertFalse(Wording.pausedExplained.contains("beginning"))
    }
}
