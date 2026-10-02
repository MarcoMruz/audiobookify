import Foundation
import AudiobookifyKit

/// One book being converted. The converter sends the job's whole state on every
/// change, so this is replaced wholesale by id rather than patched.
struct ConversionJob: Decodable, Sendable, Equatable, Identifiable, Hashable {
    let id: String
    let state: State
    let title: String
    let author: String
    let chapterCount: Int
    let scanned: Bool
    let fraction: Double
    let secondsRemaining: Double?
    let message: String
    /// Where the finished book is. Rewritten by the app once it moves the book
    /// from the converter's staging folder into the library.
    var outputs: [String]
    let audioSeconds: Double
    let singleFile: Bool
    let error: PlainError?
    /// 1 for the next book in line, 2 for the one after it. 0 once a worker has
    /// picked it up or it has finished.
    let queuePosition: Int
    /// "gpu" for Natural books made one at a time, "cpu" for the rest. Each
    /// line is numbered on its own.
    let lane: String

    enum State: String, Decodable, Sendable {
        case queued, reading, converting, saving, done, failed, cancelled

        /// Finished, one way or another, and will never change again.
        var isSettled: Bool {
            self == .done || self == .failed || self == .cancelled
        }

        var isRunning: Bool { !isSettled && self != .queued }
    }

    /// A bar only makes sense once there is something to measure. Reading a
    /// scanned PDF and waiting in the queue have no meaningful fraction.
    var showsProgressBar: Bool { state == .converting || state == .saving }

    var canBeStopped: Bool { !state.isSettled }

    /// Waiting its turn: no worker has touched it yet.
    var isWaiting: Bool { state == .queued }

    private enum CodingKeys: String, CodingKey {
        case id, state, title, author, scanned, fraction, message, outputs, error
        case chapterCount = "chapter_count"
        case secondsRemaining = "seconds_remaining"
        case audioSeconds = "audio_seconds"
        case singleFile = "single_file"
        case queuePosition = "queue_position"
        case lane
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        // An unfamiliar state from a newer converter is treated as running
        // rather than throwing the whole job away.
        state = (try? container.decode(State.self, forKey: .state)) ?? .converting
        title = try container.decode(String.self, forKey: .title)
        author = try container.decodeIfPresent(String.self, forKey: .author) ?? ""
        chapterCount = try container.decodeIfPresent(Int.self, forKey: .chapterCount) ?? 0
        scanned = try container.decodeIfPresent(Bool.self, forKey: .scanned) ?? false
        fraction = try container.decodeIfPresent(Double.self, forKey: .fraction) ?? 0
        secondsRemaining = try container.decodeIfPresent(Double.self, forKey: .secondsRemaining)
        message = try container.decodeIfPresent(String.self, forKey: .message) ?? ""
        outputs = try container.decodeIfPresent([String].self, forKey: .outputs) ?? []
        audioSeconds = try container.decodeIfPresent(Double.self, forKey: .audioSeconds) ?? 0
        singleFile = try container.decodeIfPresent(Bool.self, forKey: .singleFile) ?? false
        error = try container.decodeIfPresent(PlainError.self, forKey: .error)
        queuePosition = try container.decodeIfPresent(Int.self, forKey: .queuePosition) ?? 0
        lane = try container.decodeIfPresent(String.self, forKey: .lane) ?? "cpu"
    }
}

/// What the sidebar row says under the book's name.
enum JobPhrasing {
    /// `placeInLine` is the book's position within the waiting list as the app
    /// is drawing it, not the number the converter last sent.
    ///
    /// The converter announces each moved job as its own event, so for a few
    /// milliseconds between two events its numbers can disagree with each
    /// other -- two books both claiming to be next. Numbering from the list
    /// being drawn cannot produce that.
    static func status(_ job: ConversionJob, placeInLine line: Int? = nil,
                       now: Date = .now, calendar: Calendar = .current) -> String {
        switch job.state {
        case .queued:    return placeInLine(line ?? job.queuePosition)
        case .reading:   return job.scanned
            ? "Reading the pages first, this book is scanned" : "Opening the book"
        case .converting: return remaining(job, now: now, calendar: calendar)
        case .saving:    return "Almost done"
        case .done:      return "Ready to listen to"
        case .cancelled: return "Stopped"
        case .failed:    return job.error?.message ?? "Something went wrong"
        }
    }

    /// Where a waiting book sits in the queue, said plainly.
    ///
    /// The point is that it has not started. "Waiting" with a position is
    /// honest; a spinner or a progress bar at zero would suggest work is
    /// happening when nothing is.
    static func placeInLine(_ position: Int) -> String {
        switch position {
        case ..<1:  return "Waiting"
        case 1:     return "Next to be made"
        case 2:     return "Waiting — 2nd in line"
        case 3:     return "Waiting — 3rd in line"
        default:    return "Waiting — \(position)th in line"
        }
    }

    private static func remaining(_ job: ConversionJob, now: Date, calendar: Calendar) -> String {
        // Before reading starts the converter's own words say why: a first
        // download, the voice loading, or another Natural book on the GPU.
        guard let seconds = job.secondsRemaining else { return job.message.isEmpty ? "Starting" : job.message }
        return ConversionModel.timeRemaining(seconds) + " · "
            + Phrasing.readyAround(seconds: seconds, now: now, calendar: calendar)
    }
}
