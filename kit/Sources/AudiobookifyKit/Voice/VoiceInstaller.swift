import Foundation

/// Where Piper publishes its voices (piper.download_voices.URL_FORMAT).
public enum VoiceCatalogue {
    private static let base = "https://huggingface.co/rhasspy/piper-voices/resolve/main"

    public static func urls(for name: String) throws -> [(file: String, url: URL)] {
        // lang_family _ lang_region - voice_name - voice_quality
        let parts = name.split(separator: "-", maxSplits: 2).map(String.init)
        let language = parts.first?.split(separator: "_").map(String.init) ?? []
        guard parts.count == 3, language.count == 2 else { throw ConversionError.voiceMissing }
        let folder = "\(base)/\(language[0])/\(parts[0])/\(parts[1])/\(parts[2])"
        return [".onnx", ".onnx.json"].map { ext in
            ("\(name)\(ext)", URL(string: "\(folder)/\(name)\(ext)?download=true")!)
        }
    }
}

/// Fetches a voice once, ahead of time, so converting never needs the network.
/// Each file is written as `.part` and renamed only when complete, so a cut
/// download is never mistaken for an installed voice (voices.py).
public final class VoiceInstaller: Sendable {
    private static let chunk = 256 * 1024
    private let directory: URL
    private let session: URLSession

    public init(directory: URL, session: URLSession = .shared) {
        self.directory = directory
        self.session = session
    }

    public func isInstalled(language: String) -> Bool {
        (try? Voices.modelURL(language: language, in: directory)) != nil
    }

    public func install(language: String, progress: @escaping @Sendable (Int64, Int64?) -> Void) async throws {
        guard !isInstalled(language: language) else { return }
        let name = Voices.forLanguage[language] ?? Voices.forLanguage[Language.fallback]!
        let files = try VoiceCatalogue.urls(for: name)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            // Sequential on purpose: the model first, so the bar tracks the bytes that matter.
            for (index, file) in files.enumerated() {
                try await download(file.url, to: directory.appendingPathComponent(file.file),
                                   progress: index == 0 ? progress : nil)
            }
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var folder = directory
            try? folder.setResourceValues(values)
        } catch is CancellationError {
            removePartial(files)
            throw CancellationError()
        } catch {
            removePartial(files)
            throw ConversionError.voiceMissing
        }
        guard isInstalled(language: language) else { removePartial(files); throw ConversionError.voiceMissing }
    }

    private func download(_ url: URL, to target: URL, progress: (@Sendable (Int64, Int64?) -> Void)?) async throws {
        let partial = target.appendingPathExtension("part")
        let (bytes, response) = try await session.bytes(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let total = response.expectedContentLength > 0 ? response.expectedContentLength : nil
        FileManager.default.createFile(atPath: partial.path, contents: nil)
        let handle = try FileHandle(forWritingTo: partial)
        defer { try? handle.close() }
        var buffer = Data(capacity: Self.chunk)
        var done: Int64 = 0
        // Byte by byte from the stream, flushed in chunks so the bar moves several times a second.
        for try await byte in bytes {
            buffer.append(byte)
            if buffer.count == Self.chunk {
                try handle.write(contentsOf: buffer)
                done += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                progress?(done, total)
            }
        }
        try handle.write(contentsOf: buffer)
        done += Int64(buffer.count)
        if let total, done != total { throw URLError(.networkConnectionLost) }
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: partial, to: target)
        progress?(done, total ?? done)
    }

    private func removePartial(_ files: [(file: String, url: URL)]) {
        files.forEach {
            let target = directory.appendingPathComponent($0.file)
            try? FileManager.default.removeItem(at: target.appendingPathExtension("part"))
            try? FileManager.default.removeItem(at: target)
        }
        if (try? FileManager.default.contentsOfDirectory(atPath: directory.path))?.isEmpty == true {
            try? FileManager.default.removeItem(at: directory)
        }
    }
}
