import XCTest
@testable import AudiobookifyKit

final class EstimateTests: XCTestCase {
    let ref = AudioReference.load()

    func testProgressMatchesTheMac() {
        for c in ref.progress {
            let p = ReadingProgress(charactersDone: c.done, charactersTotal: c.total, elapsedSeconds: c.elapsed)
            let label = "\(c.done)/\(c.total) after \(c.elapsed)s"
            XCTAssertEqual(p.fraction, c.fraction, accuracy: 1e-12, label)
            switch (p.secondsRemaining, c.remaining) {
            case (nil, nil): break
            case let (ours?, theirs?): XCTAssertEqual(ours, theirs, accuracy: 1e-9, label)
            default: XCTFail("\(label): \(String(describing: p.secondsRemaining)) vs \(String(describing: c.remaining))")
            }
        }
    }

    func testTimeLeftIsWordedAsTheMacWordsIt() {
        for c in ref.humanise { XCTAssertEqual(Estimate.humanise(c.seconds), c.out, "\(String(describing: c.seconds))") }
    }
}
