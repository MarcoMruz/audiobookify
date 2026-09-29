import Foundation

/// An error the reader sees verbatim: what went wrong, then what to do (errors.py).
public protocol PlainError: Error {
    var message: String { get }
    var suggestion: String { get }
}

public enum ConversionError: PlainError, Equatable {
    case voiceMissing, audioNotSaved, unexpected

    public var message: String {
        switch self {
        case .voiceMissing: return "The reading voice hasn't finished downloading yet."
        case .audioNotSaved: return "The audio couldn't be saved."
        case .unexpected: return "Something unexpected went wrong."
        }
    }

    public var suggestion: String {
        switch self {
        case .voiceMissing:
            return "Connect to the internet and open the app once to finish setting it up. "
                + "After that, books can be made without a connection."
        case .audioNotSaved: return "Make sure there's enough free space on the disk, then try again."
        case .unexpected: return "Please try again. If it keeps happening, try a different book."
        }
    }
}

extension ReadingError: PlainError {
    public var message: String {
        switch self {
        case .drmProtected: return "This book is copy-protected, so it can't be opened."
        case .unreadableFile: return "This file looks damaged and can't be read."
        case .noTextFound: return "No readable words were found in this book."
        case .noChaptersChosen: return "No chapters were chosen, so there's nothing to read."
        case .scannedNotSupported: return "This book is made of photos of pages, which only the Mac can read."
        case .unsupportedFile: return "This kind of file can't be turned into an audiobook."
        }
    }

    public var suggestion: String {
        switch self {
        case .drmProtected:
            return "Books bought from most stores are protected this way. "
                + "Try a book you downloaded as a plain file, or one from your own library."
        case .unreadableFile: return "Try downloading or copying it again, then add it once more."
        case .noTextFound:
            return "If it's a book made of scanned photos of pages, the pages may be too blurry to read. "
                + "Try a clearer copy."
        case .noChaptersChosen: return "Tick at least one chapter, then try again."
        case .scannedNotSupported: return "Open it in Audiobookify on your Mac instead."
        case .unsupportedFile: return "Use a file ending in .epub, .pdf or .md."
        }
    }
}
