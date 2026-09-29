import XCTest
@testable import AudiobookifyKit

/// Serves canned bytes for the voice URLs, or fails, without the network.
final class FakeVoiceServer: URLProtocol {
    nonisolated(unsafe) static var bodies: [String: Data] = [:]
    nonisolated(unsafe) static var cutAfter: Int?
    nonisolated(unsafe) static var requested: [URL] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let url = request.url!
        Self.requested.append(url)
        guard let body = Self.bodies[url.lastPathComponent] else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return
        }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil,
                                       headerFields: ["Content-Length": "\(body.count)"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        let sent = Self.cutAfter.map { body.prefix($0) } ?? body
        client?.urlProtocol(self, didLoad: Data(sent))
        if Self.cutAfter != nil { client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost)) }
        else { client?.urlProtocolDidFinishLoading(self) }
    }
    override func stopLoading() {}
}

final class VoiceInstallerTests: XCTestCase {
    private var directory: URL!
    private var installer: VoiceInstaller!

    override func setUp() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FakeVoiceServer.self]
        installer = VoiceInstaller(directory: directory, session: URLSession(configuration: config))
        FakeVoiceServer.bodies = ["sk_SK-lili-medium.onnx": Data(repeating: 7, count: 700_000),
                                  "sk_SK-lili-medium.onnx.json": Data("{}".utf8)]
        FakeVoiceServer.cutAfter = nil
        FakeVoiceServer.requested = []
    }
    override func tearDown() { try? FileManager.default.removeItem(at: directory) }

    func testTheURLsArePipersModelFirst() throws {
        XCTAssertEqual(try VoiceCatalogue.urls(for: "sk_SK-lili-medium").map(\.url.absoluteString), [
            "https://huggingface.co/rhasspy/piper-voices/resolve/main/sk/sk_SK/lili/medium/sk_SK-lili-medium.onnx?download=true",
            "https://huggingface.co/rhasspy/piper-voices/resolve/main/sk/sk_SK/lili/medium/sk_SK-lili-medium.onnx.json?download=true",
        ])
    }

    func testAVoiceIsInstalledWithItsProgress() async throws {
        let seen = Seen()
        try await installer.install(language: "sk") { done, total in seen.add(done, total) }
        XCTAssertTrue(installer.isInstalled(language: "sk"))
        XCTAssertEqual(seen.last?.0, 700_000)
        XCTAssertEqual(seen.last?.1, 700_000)
        XCTAssertEqual(seen.values.map(\.0), seen.values.map(\.0).sorted())
        XCTAssertNoThrow(try Voices.modelURL(language: "sk", in: directory))
    }

    func testACutDownloadLeavesNothingInstalled() async throws {
        FakeVoiceServer.cutAfter = 300_000
        do { try await installer.install(language: "sk") { _, _ in }; XCTFail("expected an error") }
        catch { XCTAssertEqual(error as? ConversionError, .voiceMissing) }
        XCTAssertFalse(installer.isInstalled(language: "sk"))
        let left = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        XCTAssertEqual(left, [])
    }

    func testNoConnectionIsAPlainError() async throws {
        FakeVoiceServer.bodies = [:]
        do { try await installer.install(language: "sk") { _, _ in }; XCTFail("expected an error") }
        catch { XCTAssertEqual(error as? ConversionError, .voiceMissing) }
    }

    func testAnInstalledVoiceIsNotFetchedAgain() async throws {
        try await installer.install(language: "sk") { _, _ in }
        FakeVoiceServer.requested = []
        try await installer.install(language: "sk") { _, _ in }
        XCTAssertEqual(FakeVoiceServer.requested, [])
    }
}

private final class Seen: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var values: [(Int64, Int64?)] = []
    var last: (Int64, Int64?)? { lock.withLock { values.last } }
    func add(_ done: Int64, _ total: Int64?) { lock.withLock { values.append((done, total)) } }
}
