import Foundation

/// A book waiting or being made, with her choices, kept where a relaunch finds it:
/// iOS may end the app in the background without a word.
struct PendingJob: Codable, Equatable {
    let file: String
    let chapters: [Int]
    let language: String
    let speed: String
    let singleFile: Bool
    /// Set while her Mac is making the book; a relaunch follows the Mac instead of making it here.
    var handOffID: String? = nil
    /// Missing in jobs from before the phone had voices: those are Quick.
    var voice: String? = nil
}

enum PendingJobs {
    /// Moves the opened book into its own folder under `queue`, beside her choices.
    static func keep(_ draft: BookDraft, in queue: URL, handOffID: String? = nil) throws -> URL {
        let fm = FileManager.default
        var folder = queue.appendingPathComponent("\(Int(Date().timeIntervalSince1970 * 1000))-\(UUID().uuidString)")
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        // Half-made audio lives here while a book is paused; it is never worth backing up.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        let source = folder.appendingPathComponent(draft.source.lastPathComponent)
        try fm.moveItem(at: draft.source, to: source)
        let job = PendingJob(file: source.lastPathComponent, chapters: draft.chosen.sorted(), language: draft.language,
                             speed: draft.speed.rawValue, singleFile: draft.output.isSingleFile, handOffID: handOffID,
                             voice: draft.voice.rawValue)
        try JSONEncoder().encode(job).write(to: folder.appendingPathComponent("job.json"))
        try? fm.removeItem(at: draft.source.deletingLastPathComponent())
        return source
    }

    /// Taken back from the Mac: a relaunch makes it here.
    static func forgetHandOff(source: URL) {
        let file = source.deletingLastPathComponent().appendingPathComponent("job.json")
        guard let data = try? Data(contentsOf: file), var job = try? JSONDecoder().decode(PendingJob.self, from: data) else { return }
        job.handOffID = nil
        try? JSONEncoder().encode(job).write(to: file)
    }

    /// Oldest first. A folder missing its choices or its book is removed.
    static func restore(from queue: URL) -> [(source: URL, job: PendingJob)] {
        let fm = FileManager.default
        let names = ((try? fm.contentsOfDirectory(atPath: queue.path)) ?? []).sorted()
        return names.compactMap { name in
            let folder = queue.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: folder.appendingPathComponent("job.json")),
                  let job = try? JSONDecoder().decode(PendingJob.self, from: data),
                  fm.fileExists(atPath: folder.appendingPathComponent(job.file).path) else {
                try? fm.removeItem(at: folder)
                return nil
            }
            return (folder.appendingPathComponent(job.file), job)
        }
    }
}
