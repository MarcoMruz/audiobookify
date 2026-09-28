import Foundation

/// Where espeak-ng reads its data from.
///
/// espeak-ng keeps its data path in a fixed 160-byte buffer. Given a longer
/// one, it falls back to a path compiled in on someone else's machine and
/// produces no sound at all, without an error. An app's bundle path on an
/// iPhone is long enough to hit this, so a long path is mirrored somewhere
/// short first.
enum EspeakData {
    static let maxPathBytes = 150

    static func resolve(bundled: URL, shortRoot: URL) throws -> URL {
        guard bundled.path.utf8.count > maxPathBytes else { return bundled }
        let target = shortRoot.appendingPathComponent("espeak-ng-data")
        let fm = FileManager.default
        if fm.fileExists(atPath: target.appendingPathComponent("phontab").path) { return target }
        try? fm.removeItem(at: target)
        try fm.createDirectory(at: shortRoot, withIntermediateDirectories: true)
        try fm.copyItem(at: bundled, to: target)
        return target
    }
}
