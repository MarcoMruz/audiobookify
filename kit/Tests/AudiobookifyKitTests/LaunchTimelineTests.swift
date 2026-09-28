import CoreGraphics
import ImageIO
import XCTest
@testable import AudiobookifyKit

final class LaunchTimelineTests: XCTestCase {
    private let bars = 0..<LaunchTimeline.barCount

    func testItStartsExactlyAsTheLaunchScreenLooks() {
        XCTAssertTrue(bars.allSatisfy { LaunchTimeline.barScale($0, at: 0, reduceMotion: false) == 1 })
        XCTAssertEqual(LaunchTimeline.opacity(at: 0, reduceMotion: false), 1)
    }

    /// iOS fades its still launch image out over the app's first frames; bars
    /// that move during that fade show twice, a moving one over a still one.
    func testTheBarsHoldStillWhileTheSystemHandsOver() {
        for t in stride(from: 0.0, through: LaunchTimeline.handover, by: 0.01) {
            XCTAssertTrue(bars.allSatisfy { LaunchTimeline.barScale($0, at: t, reduceMotion: false) == 1 },
                          "moving at \(t)")
        }
        // Measured in the simulator: iOS's zoom from the icon runs about 0.4 s.
        XCTAssertGreaterThanOrEqual(LaunchTimeline.handover, 0.4)
    }

    func testTheBarsDipOneAfterAnother() {
        let early = LaunchTimeline.handover + 0.12
        let first = LaunchTimeline.barScale(0, at: early, reduceMotion: false)
        let last = LaunchTimeline.barScale(LaunchTimeline.barCount - 1, at: early, reduceMotion: false)
        XCTAssertLessThan(first, last)
        let deepest = stride(from: 0.0, to: LaunchTimeline.duration, by: 0.01)
            .map { LaunchTimeline.barScale(1, at: $0, reduceMotion: false) }.min()!
        XCTAssertLessThan(deepest, 0.6, "a dip someone can see")
    }

    func testItNeverKeepsHerWaitingPastItsLength() {
        // The first 0.4 s is iOS's own zoom from the icon, seen on every launch;
        // what is this app's own stays well under a second.
        XCTAssertLessThanOrEqual(LaunchTimeline.duration, 1.0)
        XCTAssertLessThanOrEqual(LaunchTimeline.duration - LaunchTimeline.handover, 0.6)
        XCTAssertEqual(LaunchTimeline.opacity(at: LaunchTimeline.duration, reduceMotion: false), 0)
        XCTAssertTrue(LaunchTimeline.isFinished(at: LaunchTimeline.duration))
        XCTAssertTrue(bars.allSatisfy { LaunchTimeline.barScale($0, at: LaunchTimeline.duration, reduceMotion: false) == 1 })
    }

    func testWithReduceMotionNothingMovesItOnlyFades() {
        for t in stride(from: 0.0, through: LaunchTimeline.duration, by: 0.05) {
            XCTAssertTrue(bars.allSatisfy { LaunchTimeline.barScale($0, at: t, reduceMotion: true) == 1 })
        }
        XCTAssertEqual(LaunchTimeline.opacity(at: LaunchTimeline.duration, reduceMotion: true), 0)
    }

    /// The animated bars are drawn over the still launch image, so they must
    /// sit exactly where its bars are.
    func testTheBarsLineUpWithTheLaunchImage() throws {
        let url = VoiceReference.root
            .appendingPathComponent("ios/Shared/Assets.xcassets/LaunchMark.imageset/LaunchMark.png")
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let alpha = try alphaPlane(image)
        func opaque(_ x: CGFloat, _ y: CGFloat) -> Bool {
            alpha[Int(y) * image.width + Int(x)] > 200
        }
        for index in bars {
            let bar = LaunchTimeline.barRect(index, canvas: CGFloat(image.width))
            XCTAssertTrue(opaque(bar.midX, bar.midY), "bar \(index) centre")
            XCTAssertTrue(opaque(bar.midX, bar.minY + 8), "bar \(index) top")
            XCTAssertFalse(opaque(bar.midX, bar.minY - 8), "above bar \(index)")
        }
    }

    private func alphaPlane(_ image: CGImage) throws -> [UInt8] {
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        // A bitmap context keeps row 0 at the top of the image, as SwiftUI counts.
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] }
    }
}
