import AudiobookifyKit
import CoreGraphics
import XCTest
@testable import Audiobookify

final class LookTests: XCTestCase {
    func testAPlaceholderCoverKeepsItsColourForATitle() {
        XCTAssertEqual(CoverColor.placeholderHue(for: "Povesti"), CoverColor.placeholderHue(for: "Povesti"))
        XCTAssertNotEqual(CoverColor.placeholderHue(for: "Povesti"), CoverColor.placeholderHue(for: "Alica"))
        XCTAssertTrue((0..<1).contains(CoverColor.placeholderHue(for: "")))
    }

    func testTheBackgroundTakesTheCoversColour() throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 0.8, green: 0.2, blue: 0.1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        let average = try XCTUnwrap(CoverColor.average(of: try XCTUnwrap(context.makeImage())))
        XCTAssertEqual(average.red, 0.8, accuracy: 0.02)
        XCTAssertEqual(average.green, 0.2, accuracy: 0.02)
        XCTAssertEqual(average.blue, 0.1, accuracy: 0.02)
    }

    func testTheSpeedChipGoesRoundItsSteps() {
        XCTAssertEqual(PlaybackRate.next(after: 1), 1.25)
        XCTAssertEqual(PlaybackRate.next(after: 1.25), 1.5)
        XCTAssertEqual(PlaybackRate.next(after: 1.5), 0.75)
        XCTAssertEqual(PlaybackRate.next(after: 0.75), 1)
        XCTAssertEqual(PlaybackRate.next(after: 1.1), 1, "an odd rate starts the round again")
        XCTAssertEqual(PlaybackRate.label(1), "1×")
        XCTAssertEqual(PlaybackRate.label(1.25), "1.25×")
        XCTAssertEqual(PlaybackRate.label(0.75), "0.75×")
    }

    func testASkipStaysInsideTheChapter() {
        XCTAssertEqual(Skip.target(elapsed: 40, by: -15, length: 600), 25)
        XCTAssertEqual(Skip.target(elapsed: 5, by: -15, length: 600), 0)
        XCTAssertEqual(Skip.target(elapsed: 590, by: 15, length: 600), 600)
        XCTAssertEqual(Skip.target(elapsed: 40, by: 15, length: 0), 55, "length not known yet: the skip still happens")
    }
}
