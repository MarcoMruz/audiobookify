import Foundation
import AudiobookifyKit

/// A book's cover picture in its folder, looked for under the same names the iPhone uses.
enum BookCover {
    static func file(in folder: URL,
                     exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> URL? {
        LibraryListing.coverNames
            .map { folder.appendingPathComponent($0) }
            .first { exists($0.path) }
    }
}
