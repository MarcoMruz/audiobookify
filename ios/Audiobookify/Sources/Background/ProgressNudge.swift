import Foundation

/// Keeps iOS's bar moving between the converter's reports at the rate the book is
/// really going: iOS ends a task whose progress stands still for about 30 s, and in
/// the background one chunk of speech can take that long. At the rate so far for up to
/// two steps past the last report, then a slow creep; never backwards.
struct ProgressNudge {
    private var last: (value: Int64, time: Double)?
    private var step: Int64 = 0
    private var rate = 0.0
    private var high: Int64 = 0

    /// A report never moves speech this far (about 0.07 % each); a bigger jump is a resumed
    /// book reaching its checkpoint, a new starting point rather than a speed.
    static let largestStep: Int64 = 10_000
    /// Past the two-step cap, or before a speed is known, a warm phone can go a minute
    /// without a report. 0.12 % a minute: under her background speed, over iOS's notice.
    static let creep = 20.0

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
        let since = max(time - last.time, 0)
        let capped = rate > 0 ? Double(2 * step) / rate : 0
        let ahead = since < capped ? Int64(rate * since) : 2 * step + Int64(Self.creep * (since - capped))
        high = max(high, last.value + ahead)
        return high
    }
}
