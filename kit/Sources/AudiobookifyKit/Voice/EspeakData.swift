import Foundation

enum EspeakDataError: Error { case noShortPath }

/// Where espeak-ng reads its data from.
///
/// espeak-ng keeps its data path in a fixed 160-byte buffer. Given a longer
/// one, it falls back to a path compiled in on someone else's machine and
/// produces no sound at all, without an error. An app's bundle path on an
/// iPhone is long enough to hit this, so a long path is mirrored somewhere
/// short first -- and on the simulator even the app's temporary folder is too
/// long, so there is more than one place to try.
enum EspeakData {
    static let maxPathBytes = 150

    /// The places to try, shortest-lived first: the app's own temporary
    /// folder (short enough on an iPhone), then `/tmp` (the simulator).
    static var defaultShortRoots: [URL] {
        [FileManager.default.temporaryDirectory.appendingPathComponent("abk"),
         URL(fileURLWithPath: "/tmp/abk")]
    }

    static func resolve(bundled: URL, shortRoots: [URL] = defaultShortRoots) throws -> URL {
        guard fits(bundled) else {
            let fm = FileManager.default
            for root in shortRoots {
                let target = root.appendingPathComponent("espeak-ng-data")
                guard fits(target) else { continue }
                if fm.fileExists(atPath: target.appendingPathComponent("phontab").path) { return target }
                do {
                    try? fm.removeItem(at: target)
                    try fm.createDirectory(at: root, withIntermediateDirectories: true)
                    try fm.copyItem(at: bundled, to: target)
                    return target
                } catch {
                    continue
                }
            }
            throw EspeakDataError.noShortPath
        }
        return bundled
    }

    private static func fits(_ url: URL) -> Bool { url.path.utf8.count <= maxPathBytes }
}
