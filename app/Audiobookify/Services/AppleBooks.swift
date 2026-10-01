import AppKit
import Foundation
import AudiobookifyKit

/// Handing a finished audiobook to Apple Books.
///
/// **Why `NSWorkspace` and not AppleScript.** Sending Books an Apple Event
/// needs `NSAppleEventsUsageDescription` and puts a system consent panel in
/// front of the reader, worded by macOS in terms of "controlling another
/// application" — which is exactly the kind of sentence this app exists to
/// avoid. Opening the file *with* Books asks for no permission at all and is
/// the same gesture as double-clicking it in Finder: Books takes a copy into
/// its own library.
///
/// Everything that makes a decision here is a pure function over a folder
/// listing, so it can be tested without a library on disk and without touching
/// the reader's real Apple Books.
enum AppleBooks {
    /// Read off `/System/Applications/Books.app` on this machine rather than
    /// remembered.
    static let bundleIdentifier = "com.apple.iBooksX"

    static let addButtonTitle = "Add to Apple Books"

    /// Apple Books copies what it is given into its own library and leaves the
    /// original alone, so adding an audiobook can never overwrite one. Stated
    /// as a fact the tests can hold onto, because "does this overwrite
    /// anything?" is the first question worth asking of an export.
    static let leavesTheOriginalWhereItIs = true

    static var isInstalled: Bool {
        NSWorkspace.shared.urlForApplication(
            withBundleIdentifier: bundleIdentifier) != nil
    }

    enum Readiness: Equatable {
        case ready(URL)
        case notPossible(PlainError)
    }

    /// The one file in an audiobook's folder that Apple Books understands.
    ///
    /// A folder of numbered chapter files is not an audiobook to Books — it is
    /// a pile of songs, and it lands in Music looking like an album. Only the
    /// joined file carries chapters and a remembered place, so it is the only
    /// thing offered.
    static func audiobookFile(among contents: [String]) -> String? {
        contents.first { $0.lowercased().hasSuffix(".m4b") }
    }

    static func readiness(for book: SidecarEvent.Library.Book,
                          contents: [String],
                          booksInstalled: Bool) -> Readiness {
        guard booksInstalled else { return .notPossible(.appleBooksMissing) }
        guard book.isSingleFile else { return .notPossible(.notAJoinedFile) }
        guard let name = audiobookFile(among: contents) else {
            return .notPossible(.joinedFileMissing)
        }
        return .ready(URL(fileURLWithPath: book.folder).appendingPathComponent(name))
    }

    /// One chapter file, on its own, can never go to Apple Books; a chapter
    /// inside a joined book goes as the whole joined file.
    ///
    /// Books wants a single joined audiobook. Handed one chapter of an
    /// audiobook it sees an audio file with no chapters and no place to
    /// remember, and Music claims it as a song. The button is still offered, so
    /// that pressing it explains the one thing to do about it rather than
    /// leaving the reader wondering where it went.
    static func readinessForChapter(
        of book: SidecarEvent.Library.Book) -> Readiness {
        book.isSingleFile ? readiness(for: book) : .notPossible(.notAJoinedFile)
    }

    /// The same question, answered against the folder as it actually is.
    static func readiness(for book: SidecarEvent.Library.Book) -> Readiness {
        let contents = (try? FileManager.default.contentsOfDirectory(
            atPath: book.folder)) ?? []
        return readiness(for: book, contents: contents, booksInstalled: isInstalled)
    }

    /// Hand the file to Books. Books copies it in; nothing here is moved or
    /// deleted, and nothing already in the library is replaced.
    static func add(_ audiobook: URL,
                   completion: @escaping (PlainError?) -> Void = { _ in }) {
        guard let books = NSWorkspace.shared.urlForApplication(
            withBundleIdentifier: bundleIdentifier) else {
            completion(.appleBooksMissing)
            return
        }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.open([audiobook], withApplicationAt: books,
                                configuration: configuration) { _, error in
            // The app never invents wording for a failure it did not cause, so
            // this is the one sentence it does own: it asked, and Books did not
            // take it.
            DispatchQueue.main.async {
                completion(error == nil ? nil : .appleBooksRefused)
            }
        }
    }
}

extension PlainError {
    static let appleBooksMissing = PlainError(
        message: "Apple Books isn't on this Mac.",
        suggestion: "You can still send this audiobook to your phone."
    )

    static let notAJoinedFile = PlainError(
        message: "Apple Books only takes an audiobook that is one joined file.",
        suggestion: "Make this book again and choose to join it into one file."
    )

    static let joinedFileMissing = PlainError(
        message: "The audiobook file isn't where it should be any more.",
        suggestion: "Make this book again."
    )

    static let appleBooksRefused = PlainError(
        message: "Apple Books didn't take the audiobook.",
        suggestion: "Open Apple Books yourself, then try again."
    )
}
