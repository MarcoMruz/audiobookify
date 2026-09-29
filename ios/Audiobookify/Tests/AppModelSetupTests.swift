import AudiobookifyKit
import XCTest
@testable import Audiobookify

final class FakeInstaller: VoiceInstalling, @unchecked Sendable {
    var installed: Set<String> = []
    var failWith: Error?
    var installs: [String] = []
    /// When set, an install waits until `finishInstall()`.
    var hold = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    func isInstalled(language: String) -> Bool { installed.contains(language) }
    func install(language: String, progress: @escaping @Sendable (Int64, Int64?) -> Void) async throws {
        installs.append(language)
        progress(18_000_000, 63_000_000)
        if hold { await withCheckedContinuation { waiting.append($0) } }
        if let failWith { throw failWith }
        installed.insert(language)
    }
    func finishInstall() { let all = waiting; waiting = []; hold = false; all.forEach { $0.resume() } }
}

@MainActor
final class AppModelSetupTests: XCTestCase {
    func testFirstRunFetchesTheSlovakVoice() async {
        let installer = FakeInstaller()
        let model = AppModel(paths: .temporary(), installer: installer)
        await model.prepare()
        XCTAssertEqual(installer.installs, ["sk"])
        XCTAssertEqual(model.setup, .ready)
    }

    func testAnInstalledVoiceMeansStraightIn() async {
        let installer = FakeInstaller(); installer.installed = ["sk"]
        let model = AppModel(paths: .temporary(), installer: installer)
        await model.prepare()
        XCTAssertEqual(installer.installs, [])
        XCTAssertEqual(model.setup, .ready)
    }

    func testNoConnectionOnFirstRunSaysSoAndCanTryAgain() async {
        let installer = FakeInstaller(); installer.failWith = ConversionError.voiceMissing
        let model = AppModel(paths: .temporary(), installer: installer)
        await model.prepare()
        XCTAssertEqual(model.setup, .failed(message: ConversionError.voiceMissing.message,
                                            suggestion: ConversionError.voiceMissing.suggestion))
        installer.failWith = nil
        await model.prepare()
        XCTAssertEqual(model.setup, .ready)
    }
}
