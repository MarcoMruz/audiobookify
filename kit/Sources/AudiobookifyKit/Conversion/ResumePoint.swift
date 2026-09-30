import Foundation

/// How far a book got: what a later run needs to carry on without redoing anything
/// but the chunk that was being spoken.
public struct ResumePoint: Codable, Equatable, Sendable {
    /// Seconds of each finished chapter, in order.
    public var finished: [Double]
    /// The chapter in progress; always `finished.count`.
    public var chapter: Int
    /// The next chunk to speak in it: 0 is its title, its chunk count means all spoken.
    public var position: Int
    /// Samples of that chapter on disk at this checkpoint.
    public var samples: Int
    /// Characters spoken across the book so far.
    public var characters: Int
    /// Chunk count per chapter, title included, so another plan's checkpoint is never used.
    public var shape: [Int]

    public init(finished: [Double], chapter: Int, position: Int, samples: Int, characters: Int, shape: [Int]) {
        (self.finished, self.chapter, self.position, self.samples, self.characters, self.shape) =
            (finished, chapter, position, samples, characters, shape)
    }
}

public enum ResumeFile {
    static let name = "resume.json"

    /// Nil when there is none, it doesn't parse, or it belongs to another plan.
    public static func read(_ folder: URL, fitting shape: [Int]) -> ResumePoint? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(name)),
              let point = try? JSONDecoder().decode(ResumePoint.self, from: data),
              point.shape == shape, point.finished.count == point.chapter,
              shape.indices.contains(point.chapter), point.position <= shape[point.chapter],
              point.samples >= 0, point.characters >= 0 else { return nil }
        return point
    }

    public static func write(_ point: ResumePoint, to folder: URL) throws {
        try JSONEncoder().encode(point).write(to: folder.appendingPathComponent(name), options: .atomic)
    }
}
