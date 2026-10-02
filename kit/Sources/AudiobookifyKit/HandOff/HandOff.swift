import Foundation

/// What the phone asks the Mac to make (spec: make-on-mac § 2).
public struct HandOffRequest: Codable, Equatable, Sendable {
    public let id: String
    public let file: String
    public let chapters: [Int]?
    public let language: String?
    public let speed: String
    public let singleFile: Bool
    public let requestedAt: Double
    /// Missing in requests from before the phone had voices: those are Quick.
    public let voice: String?

    public init(id: String, file: String, chapters: [Int]?, language: String?, speed: String, singleFile: Bool,
                requestedAt: Double, voice: String? = nil) {
        (self.id, self.file, self.chapters, self.language) = (id, file, chapters, language)
        (self.speed, self.singleFile, self.requestedAt, self.voice) = (speed, singleFile, requestedAt, voice)
    }

    public var readingVoice: ReadingVoice { voice.flatMap(ReadingVoice.init(rawValue:)) ?? .quick }
}

public struct HandOffClaim: Codable, Equatable, Sendable {
    public let updatedAt: Double
    public let fraction: Double?
    public init(updatedAt: Double, fraction: Double?) { (self.updatedAt, self.fraction) = (updatedAt, fraction) }
}

/// The Mac cannot make it after all (its converter stopped): the phone makes it, Mac or no Mac.
public struct HandOffReturn: Codable, Equatable, Sendable {
    public let at: Double
    public init(at: Double) { self.at = at }
}

public struct HandOffFailure: Codable, Equatable, Sendable {
    public let message: String
    public let suggestion: String
    public init(message: String, suggestion: String) { (self.message, self.suggestion) = (message, suggestion) }
}

/// The phone's books made on the Mac, through a folder in the shared library.
public enum HandOff {
    /// A dot-folder with no manifest, so the library listings skip it.
    public static let folderName = ".requests"
    public static let requestFile = "request.json"
    public static let claimFile = "claim.json"
    public static let failedFile = "failed.json"
    public static let returnedFile = "returned.json"
    public static let presenceKey = "macSeen"
    /// How long the phone waits for the Mac: to be seen, to claim, or to report again.
    public static let patience: TimeInterval = 180

    public static func folder(in library: URL) -> URL { library.appendingPathComponent(folderName, isDirectory: true) }

    public static func folder(for id: String, in library: URL) -> URL {
        folder(in: library).appendingPathComponent(id, isDirectory: true)
    }

    public static func isMacThere(seen: Double?, now: Date) -> Bool {
        guard let seen else { return false }
        return now.timeIntervalSince1970 - seen < patience
    }

    /// The book first, `request.json` last, so the Mac never sees a request without its book.
    @discardableResult
    public static func send(_ request: HandOffRequest, book: URL, into library: URL) throws -> URL {
        let target = folder(for: request.id, in: library)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try coordinatedWrite(at: target.appendingPathComponent(request.file.precomposedStringWithCanonicalMapping)) { url in
            let staged = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.copyItem(at: book, to: staged)
            _ = try ComposedNames.move(staged, to: url.deletingLastPathComponent(), named: url.lastPathComponent)
        }
        try write(request, named: requestFile, in: target)
        return target
    }

    /// Fails when the folder is gone: a claim must never bring back a request the phone took back.
    public static func write<T: Encodable>(_ value: T, named name: String, in folder: URL) throws {
        guard FileManager.default.fileExists(atPath: folder.path) else { throw CocoaError(.fileNoSuchFile) }
        let data = try JSONEncoder().encode(value)
        try coordinatedWrite(at: folder.appendingPathComponent(name)) { try data.write(to: $0, options: .atomic) }
    }

    public static func read<T: Decodable>(_ type: T.Type, named name: String, in folder: URL) -> T? {
        var coordination: NSError?
        var data: Data?
        NSFileCoordinator().coordinate(readingItemAt: folder.appendingPathComponent(name), options: [], error: &coordination) {
            data = try? Data(contentsOf: $0)
        }
        return data.flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    public static func remove(_ folder: URL) {
        var coordination: NSError?
        NSFileCoordinator().coordinate(writingItemAt: folder, options: .forDeleting, error: &coordination) {
            try? FileManager.default.removeItem(at: $0)
        }
    }

    private static func coordinatedWrite(at url: URL, _ body: (URL) throws -> Void) throws {
        var coordination: NSError?
        var outcome: Result<Void, Error> = .success(())
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordination) { target in
            outcome = Result { try body(target) }
        }
        if let coordination { throw coordination }
        try outcome.get()
    }
}
