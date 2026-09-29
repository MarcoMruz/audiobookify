import Darwin
import XCTest
@testable import AudiobookifyKit

private struct Broken: Error {}

/// Speaks every text as a short tone; can fail on a chosen call, or report
/// how many chapter spools sit on disk each time it is asked to speak.
private final class ProbeNarrator: Narrator {
    let sampleRate = 22050
    var failOnCall: Int?
    var watch: URL?
    private(set) var mostSpoolsAtOnce = 0
    private var calls = 0

    func say(_ text: String, lengthScale: Float) async throws -> [Float] {
        calls += 1
        if calls == failOnCall { throw Broken() }
        if let watch {
            let spools = (FileManager.default.enumerator(atPath: watch.path)?.allObjects as? [String] ?? [])
                .filter { $0.hasSuffix(".pcm") }
            mostSpoolsAtOnce = max(mostSpoolsAtOnce, spools.count)
        }
        return (0..<(PyText.count(text) * 50)).map { Float(0.5 * sin(Double($0) * 0.2)) }
    }
}

final class ReviewFixTests: XCTestCase {
    private var library: URL!
    override func setUp() {
        library = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: library) }

    private func book(chapters: Int = 3) -> Book {
        Book(title: "Kniha", author: "Autor",
             chapters: (1...chapters).map { Chapter(title: "Kapitola \($0)", text: "Veta číslo \($0).") }, language: "sk")
    }
    private func request(_ book: Book, single: Bool = false) -> ConversionRequest {
        ConversionRequest(book: book, chapters: nil, language: nil, speed: .normal, singleFile: single)
    }

    func testAJoinedBookWithManyChaptersNeedsFewOpenFiles() async throws {
        var limit = rlimit()
        getrlimit(RLIMIT_NOFILE, &limit)
        let saved = limit
        let open = (0..<Int32(4096)).filter { fcntl($0, F_GETFD) != -1 }.count
        limit.rlim_cur = rlim_t(open + 40)
        setrlimit(RLIMIT_NOFILE, &limit)
        defer { var restore = saved; setrlimit(RLIMIT_NOFILE, &restore) }
        let result = try await Converter(library: library, narrator: { _ in ProbeNarrator() })
            .convert(request(book(chapters: 80), single: true), progress: { _ in })
        XCTAssertEqual(result.manifest.chapters.count, 80)
    }

    func testAFailingVoiceIsNotCalledADiskProblem() async throws {
        let narrator = ProbeNarrator(); narrator.failOnCall = 2
        do {
            _ = try await Converter(library: library, narrator: { _ in narrator }).convert(request(book()), progress: { _ in })
            XCTFail("expected an error")
        } catch { XCTAssertEqual(error as? ConversionError, .unexpected) }
        XCTAssertEqual(ConversionError.unexpected.message, "Something unexpected went wrong.")
        XCTAssertEqual(ConversionError.unexpected.suggestion, "Please try again. If it keeps happening, try a different book.")
    }

    func testAVoiceThatFailsToLoadIsAPlainError() async throws {
        do {
            _ = try await Converter(library: library, narrator: { _ in throw Broken() }).convert(request(book()), progress: { _ in })
            XCTFail("expected an error")
        } catch { XCTAssertEqual(error as? ConversionError, .unexpected) }
    }

    func testAMissingVoiceStaysAMissingVoice() async throws {
        let convert = Converter(library: library, narrator: Converter.onDeviceNarrator(voices: library))
        do {
            _ = try await convert.convert(request(book()), progress: { _ in })
            XCTFail("expected an error")
        } catch { XCTAssertEqual(error as? ConversionError, .voiceMissing) }
    }

    func testChapterFilesAreMadeAsEachChapterEnds() async throws {
        let narrator = ProbeNarrator(); narrator.watch = library
        _ = try await Converter(library: library, narrator: { _ in narrator }).convert(request(book(chapters: 4)), progress: { _ in })
        XCTAssertEqual(narrator.mostSpoolsAtOnce, 1)
    }

    func testSpoolsTakeTwoBytesASample() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pcm")
        let spool = try PCMSpool(url: url, sampleRate: 22050)
        defer { spool.remove() }
        try spool.append([0.5, -0.5, 1, -1, 0])
        try spool.finish()
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int, 10)
        let back = Array(try spool.blocks(of: 8)).flatMap { $0 }
        zip(back, [0.5, -0.5, 1, -1, 0] as [Float]).forEach { XCTAssertEqual($0, $1, accuracy: 1.0 / 32767) }
    }
}
