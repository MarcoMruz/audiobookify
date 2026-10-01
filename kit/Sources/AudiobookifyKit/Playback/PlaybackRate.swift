import Foundation

/// Listening faster or slower, one tap on the chip at a time.
public enum PlaybackRate {
    public static let steps: [Float] = [1, 1.25, 1.5, 0.75]
    /// The same speeds for a menu, where they read in order.
    public static let slowestFirst = steps.sorted()

    public static func next(after rate: Float) -> Float {
        guard let index = steps.firstIndex(of: rate) else { return 1 }
        return steps[(index + 1) % steps.count]
    }

    public static func label(_ rate: Float) -> String {
        let number = rate.rounded() == rate ? String(Int(rate)) : String(format: "%g", rate)
        return number + "×"
    }
}

/// Fifteen seconds back or on, inside the chapter playing.
public enum Skip {
    public static let seconds = 15.0

    public static func target(elapsed: Double, by delta: Double, length: Double) -> Double {
        let wanted = max(elapsed + delta, 0)
        return length > 0 ? min(wanted, length) : wanted
    }
}
