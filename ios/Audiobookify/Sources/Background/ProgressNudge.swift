import Foundation

/// Keeps iOS's bar moving between the converter's reports at the rate the book is
/// really going: iOS ends a task whose progress stands still for about 30 s, and in
/// the background one chunk of speech can take that long. Never more than two steps
/// past the last report, and never backwards.
struct ProgressNudge {
    private var last: (value: Int64, time: Double)?
    private var step: Int64 = 0
    private var rate = 0.0
    private var high: Int64 = 0

    /// A report never moves speech this far (about 0.07 % each); a bigger jump is a resumed
    /// book reaching its checkpoint, a new starting point rather than a speed.
    static let largestStep: Int64 = 10_000

    mutating func report(_ value: Int64, at time: Double) {
        if let last, value < last.value {
            // The next book, starting from nothing.
            (step, rate, high) = (0, 0, value)
        } else if let last, value - last.value > Self.largestStep {
            (step, rate) = (0, 0)
        } else if let last, time > last.time {
            step = value - last.value
            rate = Double(step) / (time - last.time)
        }
        last = (value, time)
        high = max(high, value)
    }

    mutating func shown(at time: Double) -> Int64 {
        guard let last else { return 0 }
        let ahead = min(Int64(rate * max(time - last.time, 0)), 2 * step)
        high = max(high, last.value + ahead)
        return high
    }
}
