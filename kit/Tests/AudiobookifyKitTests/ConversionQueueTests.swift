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

    func testPausingPutsTheRunningBookBackFirstAndStartsNothing() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        var paused: [String] = []
        queue.onPaused = { paused.append($0.title) }
        queue.add(request("Prvá")); queue.add(request("Druhá")); await settle()
        queue.pause(); await settle()
        XCTAssertTrue(queue.isPaused)
        XCTAssertEqual(queue.waiting.map(\.title), ["Prvá", "Druhá"])
        XCTAssertEqual(paused, ["Prvá"])
        XCTAssertEqual(gate.started, ["Prvá"], "nothing new starts while paused")
        queue.resume(); await settle()
        XCTAssertEqual(gate.started, ["Prvá", "Prvá"], "the paused book starts again")
    }

    func testAReportAfterPausingDoesNotReopenTheBook() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        queue.add(request("Prvá")); await settle()
        let late = gate.progressFor["Prvá"]
        queue.pause(); await settle()
        late?(ConversionProgress(fraction: 0.4, secondsRemaining: 60, message: "Reading"))
        await settle()
        XCTAssertEqual(queue.waiting.map(\.title), ["Prvá"])
        XCTAssertNil(queue.current)
    }

    func testPausingWithNothingRunningHoldsTheNextBook() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        queue.pause()
        queue.add(request("Prvá")); await settle()
        XCTAssertEqual(gate.started, [])
        queue.resume(); await settle()
        XCTAssertEqual(gate.started, ["Prvá"])
    }

    func testEveryEndIsReportedButAPauseIsNot() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        var ended: [String] = []
        queue.onEnded = { request, state in ended.append("\(request.book.title) \(state == .stopped ? "stopped" : "other")") }
        queue.add(request("Prvá")); queue.add(request("Druhá")); await settle()
        queue.pause(); await settle()
        XCTAssertEqual(ended, [])
        queue.resume(); await settle()
        gate.finish("Prvá"); await settle()
        queue.stop(queue.current!.id); await settle()
        XCTAssertEqual(ended, ["Prvá other", "Druhá stopped"])
    }

    func testStoppingAWaitingBookEndsIt() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        var ended: [String] = []
        queue.onEnded = { request, _ in ended.append(request.book.title) }
        queue.add(request("Prvá")); queue.add(request("Druhá")); await settle()
        queue.stop(queue.waiting[0].id)
        XCTAssertEqual(ended, ["Druhá"])
    }

    func testChangesAreAnnouncedAndProgressIsReadable() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        var changes = 0
        queue.onChange = { changes += 1 }
        queue.add(request("Prvá")); await settle()
        gate.progressFor["Prvá"]?(ConversionProgress(fraction: 0.25, secondsRemaining: nil, message: "Reading"))
        await settle()
        XCTAssertEqual(queue.fraction, 0.25)
        XCTAssertGreaterThanOrEqual(changes, 3, "added, started, progressed")
    }

    func testTheLastChangeSeesTheQueueIdle() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        var seenIdle = false
        queue.onChange = { seenIdle = !queue.isConverting && queue.waiting.isEmpty }
        queue.add(request("Prvá")); await settle()
        gate.finish("Prvá"); await settle()
        XCTAssertTrue(seenIdle, "a watcher learns that nothing is left")
    }

    func testABookOnTheMacIsNotMadeHere() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        let id = queue.addOnMac(request("Na Macu"))
        await settle()
        XCTAssertEqual(gate.started, [])
        XCTAssertEqual(queue.jobs.first?.state, .onMac(nil))
        XCTAssertFalse(queue.isConverting)
        XCTAssertEqual(queue.making.map(\.id), [id])
        XCTAssertEqual(queue.status(of: queue.jobs[0]), "Being made on your Mac")
    }

    func testTheMacsProgressShows() {
        let queue = ConversionQueue(run: Gate().run)
        let id = queue.addOnMac(request("Na Macu"))
        queue.macProgress(id, fraction: 0.4)
        XCTAssertEqual(queue.status(of: queue.jobs[0]), "Being made on your Mac · 40 %")
    }

    func testFinishedOnTheMacEndsTheJob() {
        let queue = ConversionQueue(run: Gate().run)
        var ended: [ConversionQueue.State] = []
        queue.onEnded = { _, state in ended.append(state) }
        let id = queue.addOnMac(request("Na Macu"))
        queue.macFinished(id, folder: URL(fileURLWithPath: "/lib/Na Macu"))
        XCTAssertEqual(ended, [.done(URL(fileURLWithPath: "/lib/Na Macu"))])
        queue.macFinished(id, folder: URL(fileURLWithPath: "/lib/Na Macu"))
        XCTAssertEqual(ended.count, 1, "a second report changes nothing")
    }

    func testFailedOnTheMacEndsTheJob() {
        let queue = ConversionQueue(run: Gate().run)
        var ended: [ConversionQueue.State] = []
        queue.onEnded = { _, state in ended.append(state) }
        let id = queue.addOnMac(request("Na Macu"))
        queue.macFailed(id, message: "m", suggestion: "s")
        XCTAssertEqual(ended, [.failed(message: "m", suggestion: "s")])
    }

    func testTakenBackItIsMadeHereFirst() async {
        let gate = Gate()
        let queue = ConversionQueue(run: gate.run)
        queue.add(request("Prvá"))
        queue.add(request("Druhá"))
        let id = queue.addOnMac(request("Na Macu"))
        await settle()
        queue.takeBack(id)
        gate.finish("Prvá")
        await settle()
        XCTAssertEqual(gate.started, ["Prvá", "Na Macu"])
    }

    func testStoppingABookOnTheMacEndsIt() {
        let queue = ConversionQueue(run: Gate().run)
        var ended: [ConversionQueue.State] = []
        queue.onEnded = { _, state in ended.append(state) }
        let id = queue.addOnMac(request("Na Macu"))
        queue.stop(id)
        XCTAssertEqual(ended, [.stopped])
        XCTAssertEqual(queue.jobs.first?.state, .stopped)
    }

    func testABookWaitingForTheMacSaysSoAndCarriesOnWhenItIsBack() {
        let queue = ConversionQueue(run: Gate().run)
        let id = queue.addOnMac(request("Na Macu"))
        queue.macWaiting(id)
        XCTAssertEqual(queue.status(of: queue.jobs[0]), "Waiting for your Mac")
        XCTAssertFalse(queue.isConverting)
        queue.macProgress(id, fraction: 0.5)
        XCTAssertEqual(queue.status(of: queue.jobs[0]), "Being made on your Mac · 50 %")
    }
}
