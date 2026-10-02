import Foundation
import Observation

/// Books waiting to be made, made one at a time (spec: one conversion at a time
/// on the phone; the others are listed as waiting).
@MainActor
@Observable
public final class ConversionQueue {
    public typealias Run = (ConversionRequest, @escaping @Sendable (ConversionProgress) -> Void) async throws -> ConvertedBook

    public struct Job: Identifiable, Equatable {
        public let id: UUID
        public let title: String
        public internal(set) var state: State
    }

    public enum State: Equatable {
        case waiting, converting(ConversionProgress?), onMac(Double?), done(URL),
             failed(message: String, suggestion: String), stopped
    }

    public private(set) var jobs: [Job] = []
    public var onFinished: ((ConvertedBook) -> Void)?
    /// The running book was put back first in line, by `pause()`.
    public var onPaused: ((Job) -> Void)?
    /// A book is done, failed or stopped; never called for a pause.
    public var onEnded: ((ConversionRequest, State) -> Void)?
    public var onChange: (() -> Void)?
    public private(set) var isPaused = false

    private let run: Run
    private var requests: [UUID: ConversionRequest] = [:]
    private var task: Task<Void, Never>?
    private var runningID: UUID?
    private var pausing: UUID?
    private var waitingForMac: Set<UUID> = []

    public init(run: @escaping Run) { self.run = run }

    @discardableResult
    public func add(_ request: ConversionRequest) -> UUID {
        let id = UUID()
        requests[id] = request
        jobs.append(Job(id: id, title: request.book.title, state: .waiting))
        onChange?()
        startNext()
        return id
    }

    /// A book her Mac is making: listed and stoppable, never run here unless taken back.
    @discardableResult
    public func addOnMac(_ request: ConversionRequest) -> UUID {
        let id = UUID()
        requests[id] = request
        jobs.append(Job(id: id, title: request.book.title, state: .onMac(nil)))
        onChange?()
        return id
    }

    public func macProgress(_ id: UUID, fraction: Double?) {
        guard isOnMac(id) else { return }
        waitingForMac.remove(id)
        update(id, .onMac(fraction))
    }

    /// The Mac went away with a book only it can make: it waits for the Mac, never made here.
    public func macWaiting(_ id: UUID) {
        guard isOnMac(id), !waitingForMac.contains(id) else { return }
        waitingForMac.insert(id)
        update(id, .onMac(nil))
    }

    public func macFinished(_ id: UUID, folder: URL) { endOnMac(id, .done(folder)) }

    public func macFailed(_ id: UUID, message: String, suggestion: String) {
        endOnMac(id, .failed(message: message, suggestion: suggestion))
    }

    /// The Mac went away: made here, ahead of the books already waiting.
    public func takeBack(_ id: UUID) {
        guard isOnMac(id), let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        let job = Job(id: id, title: jobs[index].title, state: .waiting)
        let rest = jobs.filter { $0.id != id }
        let front = rest.firstIndex { $0.state == .waiting } ?? rest.endIndex
        jobs = Array(rest[..<front]) + [job] + Array(rest[front...])
        onChange?()
        startNext()
    }

    public func stop(_ id: UUID) {
        if id == runningID { task?.cancel(); return }
        if isOnMac(id) { endOnMac(id, .stopped); return }
        guard let index = jobs.firstIndex(where: { $0.id == id }), jobs[index].state == .waiting else { return }
        jobs[index].state = .stopped
        if let request = requests[id] { onEnded?(request, .stopped) }
        requests[id] = nil
        onChange?()
    }

    /// iOS ended the background work: the running book goes back first in line and
    /// nothing new starts until `resume()`.
    public func pause() {
        isPaused = true
        guard let runningID else { return }
        pausing = runningID
        task?.cancel()
    }

    public func resume() {
        isPaused = false
        startNext()
    }

    public func clearFinished() {
        jobs = jobs.filter { !Self.isFinished($0.state) }
        onChange?()
    }

    /// What a job was asked to make, while it waits or is made.
    public func request(of id: UUID) -> ConversionRequest? { requests[id] }

    public var current: Job? { runningID.flatMap { id in jobs.first { $0.id == id } } }
    public var fraction: Double? {
        if case .converting(let progress?) = current?.state { return progress.fraction }
        return nil
    }

    public var isConverting: Bool { runningID != nil }
    public var making: [Job] {
        jobs.filter {
            switch $0.state { case .converting, .onMac: return true; default: return false }
        }
    }
    public var waiting: [Job] { jobs.filter { $0.state == .waiting } }
    public var finished: [Job] { jobs.filter { Self.isFinished($0.state) } }

    public func status(of job: Job) -> String {
        switch job.state {
        case .waiting: return Wording.waiting(position: (waiting.firstIndex(of: job) ?? 0) + 1)
        case .converting(let progress?): return Wording.progress(message: progress.message, secondsRemaining: progress.secondsRemaining)
        case .converting(nil): return Wording.starting
        case .onMac(let fraction): return waitingForMac.contains(job.id) ? Wording.waitingForMac : Wording.onMac(fraction: fraction)
        case .done: return Wording.readyToListen
        case .failed(let message, _): return message
        case .stopped: return Wording.stopped
        }
    }

    private func startNext() {
        guard !isPaused, runningID == nil, let job = waiting.first, let request = requests[job.id] else { return }
        runningID = job.id
        update(job.id, .converting(nil))
        task = Task { [weak self] in
            guard let self else { return }
            let id = job.id
            do {
                let book = try await run(request) { progress in
                    Task { @MainActor [weak self] in
                        // A late report must not reopen a book that has finished.
                        guard self?.runningID == id else { return }
                        self?.update(id, .converting(progress))
                    }
                }
                update(id, .done(book.folder))
                onFinished?(book)
            } catch is CancellationError where pausing == id {
                // Running jobs are always ahead of waiting ones, so it is first in line again.
                pausing = nil
                update(id, .waiting)
                runningID = nil
                if let job = jobs.first(where: { $0.id == id }) { onPaused?(job) }
                onChange?()
                startNext()
                return
            } catch is CancellationError {
                update(id, .stopped)
            } catch let error as PlainError {
                update(id, .failed(message: error.message, suggestion: error.suggestion))
            } catch {
                update(id, .failed(message: ConversionError.unexpected.message, suggestion: ConversionError.unexpected.suggestion))
            }
            if let state = jobs.first(where: { $0.id == id })?.state { onEnded?(request, state) }
            requests[id] = nil
            runningID = nil
            onChange?()
            startNext()
        }
    }

    private func isOnMac(_ id: UUID) -> Bool {
        guard case .onMac = jobs.first(where: { $0.id == id })?.state else { return false }
        return true
    }

    private func endOnMac(_ id: UUID, _ state: State) {
        guard isOnMac(id), let request = requests[id] else { return }
        update(id, state)
        onEnded?(request, state)
        requests[id] = nil
        onChange?()
    }

    private func update(_ id: UUID, _ state: State) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        jobs[index].state = state
        onChange?()
    }

    private static func isFinished(_ state: State) -> Bool {
        switch state {
        case .done, .failed, .stopped: return true
        case .waiting, .converting, .onMac: return false
        }
    }
}
