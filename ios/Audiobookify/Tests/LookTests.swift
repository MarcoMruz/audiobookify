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
}
