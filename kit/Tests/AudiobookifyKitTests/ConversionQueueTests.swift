import XCTest
@testable import AudiobookifyKit

/// A conversion that runs until the test lets it finish.
@MainActor
private final class Gate {
    private var waiters: [String: CheckedContinuation<Void, Error>] = [:]
    private(set) var started: [String] = []
    var progressFor: [String: @Sendable (ConversionProgress) -> Void] = [:]

    func run(_ request: ConversionRequest, progress: @escaping @Sendable (ConversionProgress) -> Void) async throws -> ConvertedBook {
        let title = request.book.title
        started.append(title)
        progressFor[title] = progress
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { waiters[title] = $0 }
        } onCancel: {
            Task { @MainActor in self.waiters.removeValue(forKey: title)?.resume(throwing: CancellationError()) }
        }
        return ConvertedBook(folder: URL(fileURLWithPath: "/tmp/\(title)"), files: [],
                             manifest: Manifest.make(title: title, author: "A", language: "sk", kind: "chapters", chapters: []))
    }

    func finish(_ title: String) { waiters.removeValue(forKey: title)?.resume() }
    func fail(_ title: String, _ error: Error) { waiters.removeValue(forKey: title)?.resume(throwing: error) }
}

@MainActor
final class ConversionQueueTests: XCTestCase {
    private func request(_ title: String) -> ConversionRequest {
        ConversionRequest(book: Book(title: title, author: "A", chapters: [Chapter(title: "T", text: "Veta.")], language: "sk"),
                          chapters: nil, language: nil, speed: .normal, singleFile: false)
    }
    private func settle() async { for _ in 0..<20 { await Task.yield() } }

    func testASecondBookWaitsForTheFirst() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        queue.add(request("Prvá")); queue.add(request("Druhá")); queue.add(request("Tretia"))
        await settle()
        XCTAssertEqual(gate.started, ["Prvá"])
        XCTAssertEqual(queue.waiting.map { queue.status(of: $0) }, ["Next to be made", "Waiting — 2nd in line"])
        gate.finish("Prvá"); await settle()
        XCTAssertEqual(gate.started, ["Prvá", "Druhá"])
        XCTAssertEqual(queue.finished.map { queue.status(of: $0) }, ["Ready to listen to"])
    }

    func testProgressIsShownOnTheRunningBook() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        queue.add(request("Prvá")); await settle()
        XCTAssertEqual(queue.status(of: queue.making[0]), "Starting")
        gate.progressFor["Prvá"]?(ConversionProgress(fraction: 0.5, secondsRemaining: 600, message: "Reading Úvod"))
        await settle()
        XCTAssertEqual(queue.status(of: queue.making[0]), "Reading Úvod · About 10 minutes left")
    }

    func testStoppingTheRunningBookStartsTheNext() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        let first = queue.add(request("Prvá")); queue.add(request("Druhá")); await settle()
        queue.stop(first); await settle()
        XCTAssertEqual(queue.jobs.first { $0.id == first }?.state, .stopped)
        XCTAssertEqual(gate.started, ["Prvá", "Druhá"])
    }

    func testStoppingAWaitingBookNeverStartsIt() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        queue.add(request("Prvá")); let second = queue.add(request("Druhá")); await settle()
        queue.stop(second); gate.finish("Prvá"); await settle()
        XCTAssertEqual(gate.started, ["Prvá"])
        XCTAssertEqual(queue.status(of: queue.jobs.first { $0.id == second }!), "Stopped")
    }

    func testAFailureIsShownInPlainWords() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        queue.add(request("Prvá")); await settle()
        gate.fail("Prvá", ConversionError.audioNotSaved); await settle()
        XCTAssertEqual(queue.finished.first?.state, .failed(message: "The audio couldn't be saved.",
            suggestion: "Make sure there's enough free space on the disk, then try again."))
    }

    func testAnUnplainFailureStillSaysSomethingPlain() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        queue.add(request("Prvá")); await settle()
        gate.fail("Prvá", URLError(.unknown)); await settle()
        XCTAssertEqual(queue.status(of: queue.finished[0]), ConversionError.unexpected.message)
    }

    func testFinishedBooksAreAnnouncedAndCanBeCleared() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        var announced: [String] = []
        queue.onFinished = { announced.append($0.manifest.title) }
        queue.add(request("Prvá")); await settle(); gate.finish("Prvá"); await settle()
        XCTAssertEqual(announced, ["Prvá"])
        queue.clearFinished()
        XCTAssertEqual(queue.jobs, [])
        XCTAssertFalse(queue.isConverting)
    }
}
