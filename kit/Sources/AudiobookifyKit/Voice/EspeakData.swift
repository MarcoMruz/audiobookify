import CryptoKit
import Foundation

enum EspeakDataError: Error, Equatable { case noShortPath, incomplete }

/// Where espeak-ng reads its data from.
///
/// espeak-ng keeps its data path in a fixed 160-byte buffer. Given a longer
/// one, it falls back to a path compiled in on someone else's machine and
/// produces no sound at all, without an error. An app's bundle path on an
/// iPhone is long enough to hit this, so a long path is mirrored somewhere
/// short first -- and on the simulator even the app's temporary folder is too
/// long, so there is more than one place to try.
///
/// The data is checked here, before espeak-ng sees it, because a damaged file
/// is something espeak-ng reports by ending the whole app.
enum EspeakData {
    static let maxPathBytes = 150
    static let requiredFiles = ["phondata", "phonindex", "phontab", "intonations",
                                "sk_dict", "en_dict"]
    /// Written last into a mirror, naming the data it was copied from. A mirror
    /// without it was cut short; one with another name is from an older build.
    private static let stampName = ".abk-stamp"

    /// The places to try, in order: the app's own temporary folder (short
    /// enough on an iPhone), then `/tmp` (the simulator).
    static var defaultShortRoots: [URL] {
        [FileManager.default.temporaryDirectory.appendingPathComponent("abk"),
         URL(fileURLWithPath: "/tmp/abk")]
    }

    static func isComplete(_ directory: URL) -> Bool {
        requiredFiles.allSatisfy {
            FileManager.default.fileExists(atPath: directory.appendingPathComponent($0).path)
        }
    }

    static func resolve(bundled: URL, shortRoots: [URL] = defaultShortRoots) throws -> URL {
        guard isComplete(bundled) else { throw EspeakDataError.incomplete }
        guard !fits(bundled) else { return bundled }

        let stamp = try fingerprint(of: bundled)
        for root in shortRoots {
            let target = root.appendingPathComponent("espeak-ng-data")
            guard fits(target) else { continue }
            if isCurrent(target, stamp: stamp) { return target }
            if (try? mirror(bundled, to: target, stamp: stamp)) != nil { return target }
        }
        throw EspeakDataError.noShortPath
    }

    private static func fits(_ url: URL) -> Bool { url.path.utf8.count <= maxPathBytes }

    private static func isCurrent(_ target: URL, stamp: String) -> Bool {
        let written = try? String(contentsOf: target.appendingPathComponent(stampName), encoding: .utf8)
        return written == stamp && isComplete(target)
    }

    /// Copied under a name of its own, then moved into place, so a copy cut
    /// short never looks like a finished one.
    private static func mirror(_ bundled: URL, to target: URL, stamp: String) throws {
        let fm = FileManager.default
        let root = target.deletingLastPathComponent()
        let staging = root.appendingPathComponent("espeak-ng-data.\(UUID().uuidString)")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        try fm.copyItem(at: bundled, to: staging)
        try stamp.write(to: staging.appendingPathComponent(stampName), atomically: true, encoding: .utf8)
        try? fm.removeItem(at: target)
        try fm.moveItem(at: staging, to: target)
    }

    /// Names the data by its files' contents, so any change to it is noticed.
    private static func fingerprint(of directory: URL) throws -> String {
        var hasher = SHA256()
        for name in requiredFiles {
            hasher.update(data: Data(name.utf8))
            hasher.update(data: try Data(contentsOf: directory.appendingPathComponent(name)))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
