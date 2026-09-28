import Foundation

/// The chapters of the audiobook being listened to, and which one is playing.
///
/// A chapter is a place to start from: a file, and a time inside it. That one
/// shape covers both kinds of audiobook -- a folder of chapter files, where
/// every chapter starts at the top of its own file, and one joined file, where
/// the chapters are times inside it -- so next and previous work the same way
/// for both.
struct PlaybackQueue: Equatable {
    struct Mark: Equatable {
        let file: URL
        let start: Double
        let title: String
    }

    /// Pressing "previous" this far into a chapter starts it again rather than
    /// going back one -- the way every music player behaves, so it is what the
    /// reader's hands already expect.
    static let restartThreshold: Double = 3

    let marks: [Mark]
    let current: Int

    init(marks: [Mark], current: Int) {
        self.marks = marks
        self.current = marks.isEmpty ? 0 : min(max(current, 0), marks.count - 1)
    }

    var currentMark: Mark? { marks.indices.contains(current) ? marks[current] : nil }

    func next() -> Int? {
        marks.indices.contains(current + 1) ? current + 1 : nil
    }

    func previous(elapsedInMark: Double) -> Int {
        elapsedInMark > Self.restartThreshold ? current : max(current - 1, 0)
    }

    /// A jump to a chapter lands on the nearest audio frame, which can be a
    /// hair before the chapter's start; that must not read as the chapter
    /// before it.
    static let startTolerance: Double = 0.25

    /// Which chapter a moment in a file belongs to: the last one that has
    /// started by then.
    func mark(in file: URL, at seconds: Double) -> Int? {
        marks.indices.last {
            marks[$0].file == file && marks[$0].start <= seconds + Self.startTolerance
        }
            ?? marks.firstIndex { $0.file == file }
    }

    func elapsed(inMark index: Int, at seconds: Double) -> Double {
        guard marks.indices.contains(index) else { return 0 }
        return max(seconds - marks[index].start, 0)
    }

    /// A chapter lasts until the next one starts in the same file, or until the
    /// file ends.
    func duration(ofMark index: Int, fileDuration: Double) -> Double {
        guard marks.indices.contains(index) else { return 0 }
        let mark = marks[index]
        let end = marks.indices.contains(index + 1) && marks[index + 1].file == mark.file
            ? marks[index + 1].start : fileDuration
        return max(end - mark.start, 0)
    }

    /// The time in the file for a point the reader dragged to in a chapter,
    /// kept inside that chapter: the very end of the bar is the end of this
    /// chapter, not the start of the next.
    func time(inMark index: Int, elapsed: Double, fileDuration: Double) -> Double {
        guard marks.indices.contains(index) else { return 0 }
        let length = duration(ofMark: index, fileDuration: fileDuration)
        let wanted = max(elapsed, 0)
        let last = max(length - Self.startTolerance * 2, 0)
        return marks[index].start + (length > 0 ? min(wanted, last) : wanted)
    }

    /// Whether the next chapter is a file of its own. When a file ends and the
    /// next chapter is inside that same file, the book is over -- going there
    /// would play the end again.
    var nextStartsNewFile: Bool {
        guard let next = next(), let mark = currentMark else { return false }
        return marks[next].file != mark.file
    }

    func moved(to index: Int) -> PlaybackQueue {
        PlaybackQueue(marks: marks, current: index)
    }
}

extension PlainError {
    static let nothingToPlay = PlainError(
        message: "There is nothing to play in this audiobook.",
        suggestion: "Try making it again from the book.")
    static let audioFileMissing = PlainError(
        message: "This chapter's file is no longer there.",
        suggestion: "It may have been moved or deleted. Make the audiobook again to get it back.")
    static let couldNotPlay = PlainError(
        message: "This chapter could not be played.",
        suggestion: "The file may be damaged. Make the audiobook again to get a fresh copy.")
}
