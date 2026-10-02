import Foundation
import AudiobookifyKit

/// One line of JSON from the converter process.
///
/// The sidecar is the only thing that knows about books, voices and audio; this
/// is the whole vocabulary the app understands. Unknown events decode to
/// `.unknown` rather than throwing, so a newer sidecar can add events without
/// breaking an older app.
enum SidecarEvent: Decodable, Sendable {
    case ready(protocolVersion: Int)
    case status(Status)
    case stage(Stage)
    case parsed(BookSummary)
    case progress(ConversionProgress)
    case failed(PlainError)
    case cancelled
    case preparing(Preparing)
    case prepared(language: String)
    case job(ConversionJob)
    case jobs([ConversionJob])
    case library(Library)
    case packaged(path: String)
    case updates(UpdateReport)
    case estimate(voice: String, workSeconds: Double, measured: Bool, reason: String, id: String?)
    /// The time could not be worked out; shown on the voice cards, never as a screen.
    case estimateError(id: String?)
    case unknown(name: String)

    struct Status: Decodable, Sendable, Equatable {
        let installed: [String]
        let ready: [String: Bool]
        /// What each language offers, Natural first. Older converters sent none.
        let voices: [BookLanguage: [VoiceOffer]]
        /// Seconds of work per character measured on this Mac, keyed `natural-en`.
        let paces: [String: Double]

        private enum CodingKeys: String, CodingKey { case installed, ready, voices, paces }
        private struct RawOffer: Decodable {
            let voice: String
            let installed: Bool
            let downloadMB: Int
            private enum CodingKeys: String, CodingKey { case voice, installed, downloadMB = "download_mb" }
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            installed = try container.decode([String].self, forKey: .installed)
            ready = try container.decode([String: Bool].self, forKey: .ready)
            paces = try container.decodeIfPresent([String: Double].self, forKey: .paces) ?? [:]
            let raw = try container.decodeIfPresent([String: [RawOffer]].self, forKey: .voices) ?? [:]
            voices = Dictionary(uniqueKeysWithValues: raw.compactMap { code, offers in
                BookLanguage(rawValue: code).map { language in
                    (language, offers.compactMap { offer in
                        VoiceChoice(rawValue: offer.voice).map {
                            VoiceOffer(choice: $0, installed: offer.installed, downloadMB: offer.downloadMB)
                        }
                    })
                }
            })
        }
    }

    struct Stage: Decodable, Sendable, Equatable {
        let stage: String
        let message: String
        let page: Int?
        let total: Int?
        let fraction: Double?
    }

    struct BookSummary: Decodable, Sendable, Equatable {
        let title: String
        let author: String
        let chapters: Int
        let characters: Int
        let language: String
        let scanned: Bool
        let hasCover: Bool
        /// Every chapter found, so the reader can choose among them. Older
        /// converters did not send this; an empty list simply means "no
        /// choice offered", never a book with no chapters.
        let chapterList: [ChapterSummary]

        private enum CodingKeys: String, CodingKey {
            case title, author, chapters, characters, language, scanned
            case hasCover = "has_cover"
            case chapterList = "chapter_list"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            title = try container.decode(String.self, forKey: .title)
            author = try container.decode(String.self, forKey: .author)
            chapters = try container.decode(Int.self, forKey: .chapters)
            characters = try container.decode(Int.self, forKey: .characters)
            language = try container.decode(String.self, forKey: .language)
            scanned = try container.decode(Bool.self, forKey: .scanned)
            hasCover = try container.decodeIfPresent(Bool.self, forKey: .hasCover) ?? false
            chapterList = try container.decodeIfPresent(
                [ChapterSummary].self, forKey: .chapterList) ?? []
        }
    }

    struct ChapterSummary: Decodable, Sendable, Equatable, Identifiable, Hashable {
        let index: Int
        let title: String
        let characters: Int
        let estimatedSeconds: Double

        var id: Int { index }

        private enum CodingKeys: String, CodingKey {
            case index, title, characters
            case estimatedSeconds = "estimated_seconds"
        }
    }

    struct ConversionProgress: Decodable, Sendable, Equatable {
        let chapter: String
        let chapterIndex: Int
        let chapterCount: Int
        let fraction: Double
        /// Absent until the sidecar has seen enough work to guess honestly.
        let secondsRemaining: Double?

        private enum CodingKeys: String, CodingKey {
            case chapter, fraction
            case chapterIndex = "chapter_index"
            case chapterCount = "chapter_count"
            case secondsRemaining = "seconds_remaining"
        }
    }

    /// Progress of the one-time voice download. `fraction` is absent until the
    /// server has told us how big the file is.
    struct Preparing: Decodable, Sendable, Equatable {
        let language: String
        let fraction: Double?
        let downloadedBytes: Int?
        let totalBytes: Int?

        private enum CodingKeys: String, CodingKey {
            case language, fraction
            case downloadedBytes = "downloaded_bytes"
            case totalBytes = "total_bytes"
        }
    }

    struct Library: Decodable, Sendable, Equatable {
        let directory: String
        let books: [Book]

        struct Book: Decodable, Sendable, Equatable, Identifiable, Hashable {
            let title: String
            let author: String
            let folder: String
            let kind: String
            let chapterCount: Int
            let totalSeconds: Double
            let created: String
            /// One entry per audio file, in playing order. Empty when talking
            /// to a converter older than this list, which is why nothing here
            /// may assume it is populated.
            let chapters: [Chapter]
            /// Stamped by the converter when the book was made and never reused.
            /// Empty for a book made before that, or from an older converter.
            let stableID: String
            /// The chapters she can open and play: one per file, or for a joined
            /// book the chapters inside its one file.
            let playableChapters: [Chapter]
            let cover: URL?

            var isSingleFile: Bool { kind == "single" }

            /// Whether opening this audiobook should reveal anything. A joined
            /// file without chapters inside is already the whole book.
            var hasChaptersToShow: Bool { playableChapters.count > 1 }

            struct Chapter: Decodable, Sendable, Equatable, Hashable, Identifiable {
                let title: String
                let seconds: Double
                /// The file's name, not its path: the folder it sits in is the
                /// book's, and storing the path twice invites the two to drift.
                let file: String

                var id: String { file }

                func url(in book: Book) -> URL {
                    URL(fileURLWithPath: book.folder).appendingPathComponent(file)
                }
            }

            /// The folder is the one thing guaranteed unique per audiobook.
            var id: String { folder }

            private enum CodingKeys: String, CodingKey {
                case title, author, folder, kind, created, chapters
                case stableID = "id"
                case chapterCount = "chapter_count"
                case totalSeconds = "total_seconds"
            }

            init(title: String, author: String, folder: String, kind: String, chapterCount: Int,
                 totalSeconds: Double, created: String, chapters: [Chapter], stableID: String,
                 playableChapters: [Chapter]? = nil, cover: URL? = nil) {
                (self.title, self.author, self.folder, self.kind) = (title, author, folder, kind)
                (self.chapterCount, self.totalSeconds, self.created) = (chapterCount, totalSeconds, created)
                (self.chapters, self.stableID) = (chapters, stableID)
                (self.playableChapters, self.cover) = (playableChapters ?? chapters, cover)
            }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                title = try container.decode(String.self, forKey: .title)
                author = try container.decode(String.self, forKey: .author)
                folder = try container.decode(String.self, forKey: .folder)
                kind = try container.decode(String.self, forKey: .kind)
                created = try container.decode(String.self, forKey: .created)
                chapterCount = try container.decode(Int.self, forKey: .chapterCount)
                totalSeconds = try container.decode(Double.self, forKey: .totalSeconds)
                chapters = try container.decodeIfPresent([Chapter].self,
                                                        forKey: .chapters) ?? []
                stableID = try container.decodeIfPresent(String.self, forKey: .stableID) ?? ""
                playableChapters = chapters
                cover = nil
            }
        }
    }

    struct UpdateReport: Decodable, Sendable, Equatable {
        let offline: Bool
        let checked: Bool
        let outdated: [String]
        let missing: [String]
    }

    private enum CodingKeys: String, CodingKey {
        case event, protocolVersion = "protocol", language, path, jobs
        case voice, workSeconds = "work_seconds", measured, reason, id
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let name = try container.decode(String.self, forKey: .event)
        let single = decoder

        switch name {
        case "ready":
            self = .ready(protocolVersion:
                try container.decodeIfPresent(Int.self, forKey: .protocolVersion) ?? 1)
        case "status":
            self = .status(try Status(from: single))
        case "stage":
            self = .stage(try Stage(from: single))
        case "parsed":
            self = .parsed(try BookSummary(from: single))
        case "progress":
            self = .progress(try ConversionProgress(from: single))
        case "error":
            self = .failed(try PlainError(from: single))
        case "cancelled":
            self = .cancelled
        case "preparing":
            self = .preparing(try Preparing(from: single))
        case "prepared":
            self = .prepared(language: try container.decode(String.self, forKey: .language))
        case "job":
            self = .job(try ConversionJob(from: single))
        case "jobs":
            self = .jobs(try container.decode([ConversionJob].self, forKey: .jobs))
        case "library":
            self = .library(try Library(from: single))
        case "packaged":
            self = .packaged(path: try container.decode(String.self, forKey: .path))
        case "updates":
            self = .updates(try UpdateReport(from: single))
        case "estimate":
            self = .estimate(
                voice: try container.decode(String.self, forKey: .voice),
                workSeconds: try container.decode(Double.self, forKey: .workSeconds),
                measured: try container.decode(Bool.self, forKey: .measured),
                reason: try container.decodeIfPresent(String.self, forKey: .reason) ?? "measured",
                id: try container.decodeIfPresent(String.self, forKey: .id))
        case "estimate_error":
            self = .estimateError(id: try container.decodeIfPresent(String.self, forKey: .id))
        default:
            self = .unknown(name: name)
        }
    }
}

/// An error already written for a person to read. The sidecar composes these;
/// the app never invents its own wording for a failure it did not cause.
struct PlainError: Decodable, Sendable, Equatable, Hashable, Identifiable {
    let message: String
    let suggestion: String

    var id: String { message + suggestion }

    init(message: String, suggestion: String) {
        self.message = message
        self.suggestion = suggestion
    }

    private enum CodingKeys: String, CodingKey { case message, suggestion }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        message = try container.decode(String.self, forKey: .message)
        suggestion = try container.decodeIfPresent(String.self, forKey: .suggestion) ?? ""
    }
}

extension PlainError {
    static let converterUnavailable = PlainError(
        message: "The audiobook maker couldn't start.",
        suggestion: "Try quitting and opening the app again."
    )

    static let converterStopped = PlainError(
        message: "The audiobook maker stopped unexpectedly.",
        suggestion: "Try again. If it keeps happening, try a different book."
    )

    static let unsupportedFile = PlainError(
        message: "That kind of file can't be turned into an audiobook.",
        suggestion: "Use a file ending in .epub, .pdf or .md."
    )
}

// MARK: - the kit's rules on the Mac's book

extension SidecarEvent.Library.Book: ListenableBook {
    var folderName: String { URL(fileURLWithPath: folder).lastPathComponent.precomposedStringWithCanonicalMapping }
    var chapterFiles: [String] { chapters.map(\.file) }
}

extension Phrasing {
    static func summary(_ book: SidecarEvent.Library.Book) -> String {
        summary(chapterCount: book.chapterCount, totalSeconds: book.totalSeconds, isSingleFile: book.isSingleFile)
    }
}

extension PlainError {
    /// A problem worded by the kit, shown the way the Mac shows its own.
    init(_ plain: AudiobookifyKit.PlainError) { self.init(message: plain.message, suggestion: plain.suggestion) }

    static let nothingToPlay = PlainError(PlaybackError.nothingToPlay)
    static let audioFileMissing = PlainError(PlaybackError.audioFileMissing)
    static let couldNotPlay = PlainError(PlaybackError.couldNotPlay)
}
