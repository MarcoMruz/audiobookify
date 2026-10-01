import AudiobookifyKit
import AVFoundation
import XCTest
@testable import Audiobookify

@MainActor
final class MemoryPositions: PositionKeeping {
    var saved: [String: ResumePosition] = [:]
    func position(for book: ListenableBook) -> ResumePosition? { saved[ListeningKey.book(book)] }
    func setPosition(_ position: ResumePosition?, for book: ListenableBook) { saved[ListeningKey.book(book)] = position }
}

@MainActor
final class PhonePlayerTests: XCTestCase {
    private func bookWithRealAudio(chapters: Int = 2, seconds: Double = 10) async throws -> LibraryBook {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let names = (1...chapters).map { "0\($0) Kapitola \($0).m4a" }
        for name in names {
            let spool = try PCMSpool(url: folder.appendingPathComponent(name + ".pcm"), sampleRate: 22050)
            try spool.append((0..<Int(seconds * 22050)).map { Float(0.2 * sin(Double($0) * 0.1)) })
            try spool.finish()
            try await AudioFileWriter.write([spool], gain: 1, to: folder.appendingPathComponent(name), fileType: .m4a,
                                            tags: AudioTags(title: name, album: "Povesti", artist: "A", track: nil, cover: nil, coverMime: nil),
                                            chapters: [])
            spool.remove()
        }
        return LibraryBook.sample(folder: folder, files: names)
    }

    private func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    func testPausingRemembersWhereSheStopped() async throws {
        let positions = MemoryPositions()
        let player = PhonePlayer(positions: positions, now: { 100 })
        let book = try await bookWithRealAudio()
        await player.play(book, chapter: 1)
        await wait(1.5)
        player.seek(toElapsed: 7)
        await wait(0.5)
        player.pause()
        let place = try XCTUnwrap(positions.saved[ListeningKey.book(book)])
        XCTAssertEqual(place.file, "02 Kapitola 2.m4a")
        XCTAssertEqual(place.seconds, 7, accuracy: 1)
        XCTAssertTrue(player.hasPlace(in: book))
    }

    func testContinueStartsJustBeforeTheSavedPlace() async throws {
        let positions = MemoryPositions()
        let book = try await bookWithRealAudio()
        positions.saved[ListeningKey.book(book)] = ResumePosition(file: "02 Kapitola 2.m4a", seconds: 6, at: 1)
        let player = PhonePlayer(positions: positions)
        await player.continueListening(book)
        await wait(1)
        XCTAssertEqual(player.queue.current, 1)
        XCTAssertEqual(player.elapsed, 4, accuracy: 1.2)
        player.stop()
    }

    func testAMomentsListenIsNotAPlace() async throws {
        let positions = MemoryPositions()
        let player = PhonePlayer(positions: positions)
        let book = try await bookWithRealAudio()
        await player.play(book)
        await wait(1)
        player.pause()
        XCTAssertNil(positions.saved[ListeningKey.book(book)])
    }

    func testReachingTheEndForgetsThePlace() async throws {
        let positions = MemoryPositions()
        let player = PhonePlayer(positions: positions)
        let book = try await bookWithRealAudio(chapters: 1, seconds: 3)
        positions.saved[ListeningKey.book(book)] = ResumePosition(file: "01 Kapitola 1.m4a", seconds: 1, at: 1)
        await player.continueListening(book)
        await wait(4)
        XCTAssertNil(positions.saved[ListeningKey.book(book)])
        XCTAssertNil(player.bookID)
    }

    func testAMissingFileIsAPlainProblem() async throws {
        let player = PhonePlayer(positions: MemoryPositions())
        await player.play(LibraryBook.sample(folder: URL(fileURLWithPath: "/tmp/nothing-\(UUID())")))
        XCTAssertEqual(player.problem, .audioFileMissing)
    }
}

@MainActor
final class PhonePlayerResumeTests: XCTestCase {
    func testContinueKeepsThePlaceUntilListeningMovesIt() async throws {
        let positions = MemoryPositions()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let names = ["01 Kapitola 1.m4a", "02 Kapitola 2.m4a"]
        for name in names {
            let spool = try PCMSpool(url: folder.appendingPathComponent(name + ".pcm"), sampleRate: 22050)
            try spool.append((0..<(30 * 22050)).map { Float(0.2 * sin(Double($0) * 0.1)) })
            try spool.finish()
            try await AudioFileWriter.write([spool], gain: 1, to: folder.appendingPathComponent(name), fileType: .m4a,
                                            tags: AudioTags(title: name, album: "P", artist: "A", track: nil, cover: nil, coverMime: nil),
                                            chapters: [])
            spool.remove()
        }
        let book = LibraryBook.sample(folder: folder, files: names)
        positions.saved[ListeningKey.book(book)] = ResumePosition(file: "02 Kapitola 2.m4a", seconds: 20, at: 1)
        let player = PhonePlayer(positions: positions)
        await player.continueListening(book)
        XCTAssertEqual(positions.saved[ListeningKey.book(book)]?.seconds ?? 0, 20, accuracy: 3)
        player.stop()
    }
}

@MainActor
final class PhonePlayerTwoDeviceTests: XCTestCase {
    private func book() async throws -> LibraryBook {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let names = ["01 Kapitola 1.m4a", "02 Kapitola 2.m4a"]
        for name in names {
            let spool = try PCMSpool(url: folder.appendingPathComponent(name + ".pcm"), sampleRate: 22050)
            try spool.append((0..<(30 * 22050)).map { Float(0.2 * sin(Double($0) * 0.1)) })
            try spool.finish()
            try await AudioFileWriter.write([spool], gain: 1, to: folder.appendingPathComponent(name), fileType: .m4a,
                                            tags: AudioTags(title: name, album: "P", artist: "A", track: nil, cover: nil, coverMime: nil),
                                            chapters: [])
            spool.remove()
        }
        return LibraryBook.sample(folder: folder, files: names)
    }
    private func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    func testReopeningDoesNotBeatALaterPlaceFromTheOtherDevice() async throws {
        let positions = MemoryPositions()
        let book = try await book()
        let player = PhonePlayer(positions: positions)
        await player.play(book)
        await wait(1); player.seek(toElapsed: 10); await wait(0.5)
        player.pause()
        let later = ResumePosition(file: "02 Kapitola 2.m4a", seconds: 25, at: Date().timeIntervalSince1970 + 1000)
        positions.saved[ListeningKey.book(book)] = later
        player.rememberPlace()          // the app goes inactive, nothing moved
        XCTAssertEqual(positions.saved[ListeningKey.book(book)], later)
        player.stop()
    }

    func testContinueTakesALaterPlaceFromTheOtherDevice() async throws {
        let positions = MemoryPositions()
        let book = try await book()
        let player = PhonePlayer(positions: positions)
        await player.play(book)
        await wait(1); player.seek(toElapsed: 10); await wait(0.5)
        player.pause()
        positions.saved[ListeningKey.book(book)] = ResumePosition(file: "02 Kapitola 2.m4a", seconds: 25,
                                                                  at: Date().timeIntervalSince1970 + 1000)
        player.resume()
        await wait(1)
        XCTAssertEqual(player.queue.current, 1)
        XCTAssertEqual(player.elapsed, 23, accuracy: 1.5)
        player.stop()
    }
}

@MainActor
final class PhonePlayerSkipTests: XCTestCase {
    func testFifteenSecondsBackAndOnAndAFasterVoice() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let spool = try PCMSpool(url: folder.appendingPathComponent("tmp.pcm"), sampleRate: 22050)
        try spool.append((0..<(60 * 22050)).map { Float(0.2 * sin(Double($0) * 0.1)) })
        try spool.finish()
        try await AudioFileWriter.write([spool], gain: 1, to: folder.appendingPathComponent("01 K.m4a"), fileType: .m4a,
                                        tags: AudioTags(title: "K", album: "P", artist: "A", track: nil, cover: nil, coverMime: nil),
                                        chapters: [])
        spool.remove()
        let player = PhonePlayer(positions: MemoryPositions())
        await player.play(LibraryBook.sample(folder: folder, files: ["01 K.m4a"]))
        try await Task.sleep(for: .seconds(1))
        player.seek(toElapsed: 30)
        player.skip(by: 15)
        XCTAssertEqual(player.elapsed, 45, accuracy: 1)
        player.skip(by: -15); player.skip(by: -15)
        XCTAssertEqual(player.elapsed, 15, accuracy: 1)
        player.cycleRate()
        XCTAssertEqual(player.rate, 1.25)
        player.stop()
    }
}

extension LibraryBook {
    static func sample(folder: URL = URL(fileURLWithPath: "/tmp/Povesti"), files: [String] = ["01 Úvod.m4a"]) -> LibraryBook {
        LibraryBook(stableID: "66bd1f71168c42228e69bcd83c259edc", title: "Povesti", author: "Pavol Dobšinský", folder: folder,
                    kind: "chapters", chapterCount: files.count, totalSeconds: 600, created: "2026-09-29T07:00:00+00:00",
                    chapters: files.map { LibraryChapter(title: String($0.dropFirst(3).dropLast(4)), seconds: 10, file: $0) })
    }
}
