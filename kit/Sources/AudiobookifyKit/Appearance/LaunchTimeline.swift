import CoreGraphics
import Foundation

/// The mark's short animation as the app opens: the four sound bars dip one
/// after another, like a level meter settling, then the mark fades into the app.
///
/// It starts exactly as the still launch screen looks, holds still through
/// iOS's own zoom from the icon, and is over 0.6 s after that, so it is never
/// something she has to wait through. With Reduce Motion the
/// bars stay still and the mark only fades.
public enum LaunchTimeline {
    public static let duration: Double = 1.0
    public static let barCount = 4
    /// iOS fades its still launch image out during its zoom from the icon,
    /// about 0.4 s. Moving the bars before then shows them twice, so they hold.
    public static let handover: Double = 0.4

    private static let dipLength = 0.3
    private static let stagger = 0.05
    private static let dipDepth = 0.55
    private static let fadeStart = 0.8

    /// How tall bar `index` is at time `t`, as a share of its full height.
    public static func barScale(_ index: Int, at t: Double, reduceMotion: Bool) -> Double {
        guard !reduceMotion else { return 1 }
        let progress = (t - handover - Double(index) * stagger) / dipLength
        guard progress > 0, progress < 1 else { return 1 }
        return 1 - dipDepth * sin(.pi * progress)
    }

    public static func opacity(at t: Double, reduceMotion: Bool) -> Double {
        let start = reduceMotion ? handover : fadeStart
        guard t > start else { return 1 }
        return max(0, 1 - (t - start) / (duration - start))
    }

    public static func isFinished(at t: Double) -> Bool { t >= duration }

    // MARK: - where the bars are

    // The same numbers packaging/make-icon.py draws the icon with, so the bars
    // drawn here land exactly on the still launch image's bars.
    private static let heights: [CGFloat] = [150, 250, 186, 104]
    private static let width: CGFloat = 62
    private static let spacing: CGFloat = 96
    private static let base: CGFloat = 566
    private static let scale: CGFloat = 1.14
    private static let drop: CGFloat = 24
    private static let master: CGFloat = 1024

    /// Bar `index` at full height, in a square of side `canvas`, measured from
    /// the top-left as SwiftUI does.
    public static func barRect(_ index: Int, canvas: CGFloat) -> CGRect {
        let centre = master / 2
        let firstX = centre - spacing * CGFloat(heights.count - 1) / 2
        let x = firstX + CGFloat(index) * spacing - width / 2

        // make-icon.py draws in Core Graphics' bottom-up space, scaled about
        // the centre and nudged down by `drop`.
        func placed(_ value: CGFloat, _ origin: CGFloat) -> CGFloat {
            origin + scale * (value - centre)
        }
        let left = placed(x, centre)
        let bottomUp = placed(base, centre - drop)
        let height = heights[index] * scale
        let top = master - (bottomUp + height)
        let factor = canvas / master
        return CGRect(x: left * factor, y: top * factor,
                      width: width * scale * factor, height: height * factor)
    }
}
