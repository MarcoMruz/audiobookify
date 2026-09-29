import Foundation

/// File and folder names, exactly as the Mac makes them (sidecar._slug and friends).
public enum LibraryNames {
    private static let unsafe = PyRegex("[^\(PyText.wordClass)\\s-]")
    private static let spaces = PyRegex("\\s+")

    public static func slug(_ value: String) -> String {
        let kept = PyText.strip(unsafe.sub(value, with: ""))
        let spaced = spaces.sub(kept, with: " ")
        // Python's [:60] counts code points.
        let cut = String(String.UnicodeScalarView(spaced.unicodeScalars.prefix(60)))
        return cut.isEmpty ? "Audiobook" : cut
    }

    /// Never overwrite an audiobook that is already there.
    public static func uniqueFolder(in parent: URL, name: String, fileManager: FileManager = .default) -> URL {
        let names = [name] + (2..<100).map { "\(name) (\($0))" }
        return names.lazy.map { parent.appendingPathComponent($0) }
            .first { !fileManager.fileExists(atPath: $0.path) } ?? parent.appendingPathComponent(name)
    }

    public static func chapterFileName(index: Int, title: String) -> String {
        String(format: "%02d", index) + " \(slug(title)).m4a"
    }

    public static func joinedFileName(bookTitle: String) -> String { "\(slug(bookTitle)).m4b" }

    public static func workingFolderName(bookTitle: String, jobID: String) -> String {
        ".\(slug(bookTitle))-\(jobID)-working"
    }
}
