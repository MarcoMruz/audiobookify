import Foundation

/// The chapters of the audiobook being listened to, and which one is playing.
///
/// A chapter is a place to start from: a file, and a time inside it. That one
/// shape covers both kinds of audiobook -- a folder of chapter files, where
/// every chapter starts at the top of its own file, and one joined file, where
/// the chapters are times inside it -- so next and previous work the same way
/// for both.
public struct PlaybackQueue: Equatable, Sendable {
    public struct Mark: Equatable, Sendable {
        public let file: URL
        public let start: Double
        public let title: String

        public init(file: URL, start: Double, title: String) { (self.file, self.start, self.title) = (file, start, title) }
    }

    /// Pressing "previous" this far into a chapter starts it again rather than
    /// going back one -- the way every music player behaves, so it is what the
    /// reader's hands already expect.
    public static let restartThreshold: Double = 3

    public let marks: [Mark]
    public let current: Int

    public init(marks: [Mark], current: Int) {
        self.marks = marks
        self.current = marks.isEmpty ? 0 : min(max(current, 0), marks.count - 1)
    }

    public var currentMark: Mark? { marks.indices.contains(current) ? marks[current] : nil }

    public func next() -> Int? {
        marks.indices.contains(current + 1) ? current + 1 : nil
    }

    public func previous(elapsedInMark: Double) -> Int {
        elapsedInMark > Self.restartThreshold ? current : max(current - 1, 0)
    }

    /// A jump to a chapter lands on the nearest audio frame, which can be a
    /// hair before the chapter's start; that must not read as the chapter
    /// before it.
    public static let startTolerance: Double = 0.25

    /// Which chapter a moment in a file belongs to: the last one that has
    /// started by then.
    public func mark(in file: URL, at seconds: Double) -> Int? {
        marks.indices.last {
            marks[$0].file == file && marks[$0].start <= seconds + Self.startTolerance
        }
            ?? marks.firstIndex { $0.file == file }
    }

    public func elapsed(inMark index: Int, at seconds: Double) -> Double {
        guard marks.indices.contains(index) else { return 0 }
        return max(seconds - marks[index].start, 0)
    }

    /// A chapter lasts until the next one starts in the same file, or until the
    /// file ends.
    public func duration(ofMark index: Int, fileDuration: Double) -> Double {
        guard marks.indices.contains(index) else { return 0 }
        let mark = marks[index]
        let end = marks.indices.contains(index + 1) && marks[index + 1].file == mark.file
            ? marks[index + 1].start : fileDuration
        return max(end - mark.start, 0)
    }

    /// The time in the file for a point the reader dragged to in a chapter,
    /// kept inside that chapter: the very end of the bar is the end of this
    /// chapter, not the start of the next.
    public func time(inMark index: Int, elapsed: Double, fileDuration: Double) -> Double {
        guard marks.indices.contains(index) else { return 0 }
        let length = duration(ofMark: index, fileDuration: fileDuration)
        let wanted = max(elapsed, 0)
        let last = max(length - Self.startTolerance * 2, 0)
        return marks[index].start + (length > 0 ? min(wanted, last) : wanted)
    }

    /// Whether the next chapter is a file of its own. When a file ends and the
    /// next chapter is inside that same file, the book is over -- going there
    /// would play the end again.
    public var nextStartsNewFile: Bool {
        guard let next = next(), let mark = currentMark else { return false }
        return marks[next].file != mark.file
    }

    public func moved(to index: Int) -> PlaybackQueue {
        PlaybackQueue(marks: marks, current: index)
    }
}

/// What can go wrong pressing play, in the Mac's words.
public enum PlaybackError: PlainError, Equatable {
    case nothingToPlay, audioFileMissing, couldNotPlay

    public var message: String {
        switch self {
        case .nothingToPlay: return "There is nothing to play in this audiobook."
        case .audioFileMissing: return "This chapter's file is no longer there."
        case .couldNotPlay: return "This chapter could not be played."
        }
    }

    public var suggestion: String {
        switch self {
        case .nothingToPlay: return "Try making it again from the book."
        case .audioFileMissing: return "It may have been moved or deleted. Make the audiobook again to get it back."
        case .couldNotPlay: return "The file may be damaged. Make the audiobook again to get a fresh copy."
        }
    }
}
