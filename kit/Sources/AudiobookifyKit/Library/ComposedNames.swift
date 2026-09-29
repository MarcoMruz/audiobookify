import Darwin
import Foundation

/// File names written as the Mac writes them. Foundation decomposes accented
/// names on the way to disk ("ľ" becomes "l" + caron); the POSIX calls do not.
public enum ComposedNames {
    public static func move(_ source: URL, to directory: URL, named name: String) throws -> URL {
        let composed = name.precomposedStringWithCanonicalMapping
        let target = directory.path + "/" + composed
        guard rename(source.path, target) == 0 else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: target,
                                                           NSUnderlyingErrorKey: POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)])
        }
        return directory.appendingPathComponent(composed)
    }

    public static func namesOnDisk(in directory: URL) -> [String] {
        guard let dir = opendir(directory.path) else { return [] }
        defer { closedir(dir) }
        var names: [String] = []
        // readdir is a cursor; a loop is the only way through it.
        while let entry = readdir(dir) {
            let name = withUnsafeBytes(of: entry.pointee.d_name) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
            if name != "." && name != ".." { names.append(name) }
        }
        return names.sorted()
    }
}
