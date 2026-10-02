import Foundation
import AudiobookifyKit

/// Runs the converter as a child process and turns its output into events.
///
/// The transport is newline-delimited JSON over stdin/stdout. Reads arrive in
/// arbitrary chunks that split lines wherever they like, so output is buffered
/// and only complete lines are decoded — the single most common way a protocol
/// like this breaks.
actor Sidecar {
    private var process: Process?
    private var input: FileHandle?
    private var buffer = Data()
    /// Events from the converter. One stream for the lifetime of the process.
    nonisolated let events: AsyncStream<SidecarEvent>
    private nonisolated let continuation: AsyncStream<SidecarEvent>.Continuation

    init() {
        (events, continuation) = AsyncStream<SidecarEvent>.makeStream()
    }

    // MARK: - Lifetime

    func start() throws {
        guard process == nil else { return }

        let python = try SidecarLocator.pythonExecutable()
        let task = Process()
        task.executableURL = python.interpreter
        task.arguments = ["-m", "audiobookify.sidecar"]
        task.currentDirectoryURL = python.workingDirectory

        var environment = ProcessInfo.processInfo.environment
        environment["PYTHONUNBUFFERED"] = "1"
        // Never write .pyc into the app bundle: it would invalidate the code
        // signature seal on first run. Bytecode is pre-compiled at build time.
        environment["PYTHONDONTWRITEBYTECODE"] = "1"

        // The bundled ffmpeg must win. A GUI app inherits no shell PATH, and a
        // released build must never quietly depend on whatever the user happens
        // to have installed - that is the difference between "works here" and
        // "works on her Mac". Homebrew stays on the end purely so a development
        // build still runs before anything has been bundled.
        var searchPath: [String] = []
        if let bundled = Bundle.main.resourceURL?
            .appendingPathComponent("ffmpeg", isDirectory: true),
           FileManager.default.fileExists(atPath: bundled.appendingPathComponent("ffmpeg").path) {
            searchPath.append(bundled.path)
        }
        searchPath += ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
        environment["PATH"] = searchPath.joined(separator: ":")
        task.environment = environment

        let stdin = Pipe()
        let stdout = Pipe()
        let stderr = Pipe()
        task.standardInput = stdin
        task.standardOutput = stdout
        task.standardError = stderr

        stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else { return }
            Task { await self?.ingest(chunk) }
        }

        // stderr is for us, not the user: a Python traceback is never shown.
        stderr.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty,
                  let text = String(data: chunk, encoding: .utf8) else { return }
            FileHandle.standardError.write(Data("[converter] \(text)".utf8))
        }

        task.terminationHandler = { [weak self] _ in
            Task { await self?.handleTermination() }
        }

        try task.run()
        process = task
        input = stdin.fileHandleForWriting
    }

    func stop() {
        guard let task = process else { return }
        // Ask politely first so the sidecar can clean up its working folder.
        try? send(["command": "quit"])
        process = nil
        input = nil

        DispatchQueue.global().asyncAfter(deadline: .now() + 2) {
            if task.isRunning { task.terminate() }
        }
        continuation.finish()
    }

    // MARK: - Requests

    func send(_ request: [String: Any]) throws {
        guard let input else { throw SidecarError.notRunning }
        var line = try JSONSerialization.data(withJSONObject: request)
        line.append(0x0A)
        try input.write(contentsOf: line)
    }

    func inspect(url: URL) throws {
        try send(["command": "inspect", "input": url.path])
    }

    /// `chapters` nil is the whole book; `id` names the job and the finished book's manifest.
    func convert(url: URL, outputDirectory: URL, speed: String,
                 singleFile: Bool, language: String, chapters: [Int]?,
                 voice: String, naturalSteps: Int, id: String? = nil) throws {
        var request: [String: Any] = [
            "command": "convert",
            "input": url.path,
            "output_dir": outputDirectory.path,
            "speed": speed,
            "single_file": singleFile,
            "language": language,
            "voice": voice,
            "natural_steps": naturalSteps,
        ]
        if let chapters { request["chapters"] = chapters }
        if let id { request["id"] = id }
        try send(request)
    }

    func estimate(url: URL, language: String, chapters: [Int], speed: String,
                  naturalSteps: Int, id: String) throws {
        try send([
            "command": "estimate",
            "input": url.path,
            "language": language,
            "chapters": chapters,
            "speed": speed,
            "natural_steps": naturalSteps,
            "id": id,
        ])
    }

    func requestStatus() throws { try send(["command": "status"]) }
    func requestLibrary() throws { try send(["command": "library"]) }
    func requestJobs() throws { try send(["command": "jobs"]) }
    func clearFinishedJobs() throws { try send(["command": "clear_finished"]) }

    func cancel(job: String?) throws {
        var request: [String: Any] = ["command": "cancel"]
        if let job { request["job"] = job }
        try send(request)
    }

    func package(folder: String) throws {
        try send(["command": "package", "folder": folder])
    }

    func prepareVoices() throws { try send(["command": "prepare"]) }
    func checkForUpdates() throws { try send(["command": "check_updates"]) }
    func cancel() throws { try send(["command": "cancel"]) }

    // MARK: - Reading

    /// Accumulate bytes and emit only whole lines.
    private func ingest(_ chunk: Data) {
        buffer.append(chunk)

        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = Data(buffer[buffer.startIndex..<newline])
            buffer.removeSubrange(buffer.startIndex...newline)

            guard !line.isEmpty else { continue }
            if let event = try? JSONDecoder().decode(SidecarEvent.self, from: line) {
                continuation.yield(event)
            }
        }
    }

    private func handleTermination() {
        guard process != nil else { return }   // an expected stop()
        process = nil
        input = nil
        continuation.yield(.failed(.converterStopped))
    }
}

enum SidecarError: Error {
    case notRunning
    case pythonNotFound
}

/// Finds the Python that runs the converter.
///
/// Phase 4 will bundle a frozen interpreter inside the app; until then the
/// development virtualenv is used. The lookup order makes that transition a
/// no-op: the bundled copy always wins once it exists.
enum SidecarLocator {
    struct Resolved {
        let interpreter: URL
        let workingDirectory: URL
    }

    static func pythonExecutable() throws -> Resolved {
        for candidate in candidates() where FileManager.default.isExecutableFile(atPath: candidate.interpreter.path) {
            return candidate
        }
        throw SidecarError.pythonNotFound
    }

    private static func candidates() -> [Resolved] {
        var found: [Resolved] = []

        // 1. Bundled with the app (Phase 4).
        if let resources = Bundle.main.resourceURL {
            let root = resources.appendingPathComponent("sidecar")
            found.append(Resolved(interpreter: root.appendingPathComponent("bin/python3"),
                                  workingDirectory: root))
        }

        // 2. Explicit override, for testing a different build.
        let environment = ProcessInfo.processInfo.environment
        if let path = environment["AUDIOBOOKIFY_PYTHON"],
           let root = environment["AUDIOBOOKIFY_SIDECAR_ROOT"] {
            found.append(Resolved(interpreter: URL(fileURLWithPath: path),
                                  workingDirectory: URL(fileURLWithPath: root)))
        }

        // 3. The development checkout.
        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Services
            .deletingLastPathComponent()   // Audiobookify
            .deletingLastPathComponent()   // app
            .deletingLastPathComponent()   // tts-app
            .appendingPathComponent("cli")
        found.append(Resolved(interpreter: repository.appendingPathComponent(".venv/bin/python3"),
                              workingDirectory: repository))

        return found
    }
}
