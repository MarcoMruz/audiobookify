import AudiobookifyKit
import Foundation
import Observation

protocol VoiceInstalling: Sendable {
    func isInstalled(language: String) -> Bool
    func install(language: String, progress: @escaping @Sendable (Int64, Int64?) -> Void) async throws
}

extension VoiceInstaller: VoiceInstalling {}

enum SetupState: Equatable {
    case checking, downloading(done: Int64, total: Int64?), failed(message: String, suggestion: String), ready
}

/// Everything the screens show, and everything they can ask for.
@MainActor
@Observable
final class AppModel {
    private(set) var setup: SetupState = .checking
    let paths: AppPaths
    let installer: VoiceInstalling
    let queue: ConversionQueue

    init(paths: AppPaths, installer: VoiceInstalling, run: ConversionQueue.Run? = nil) {
        self.paths = paths
        self.installer = installer
        let narrator = Converter.onDeviceNarrator(voices: paths.voices)
        queue = ConversionQueue(run: run ?? { request, progress in
            try await Converter(library: paths.library, workingRoot: paths.working, narrator: narrator)
                .convert(request, progress: progress)
        })
    }

    /// First run: the Slovak voice, with its megabytes. Afterwards: straight in.
    func prepare() async {
        guard !installer.isInstalled(language: Language.slovak) else { setup = .ready; return }
        setup = .downloading(done: 0, total: nil)
        do {
            try await installer.install(language: Language.slovak) { done, total in
                Task { @MainActor [weak self] in
                    guard case .downloading = self?.setup else { return }
                    self?.setup = .downloading(done: done, total: total)
                }
            }
            setup = .ready
        } catch let error as PlainError {
            setup = .failed(message: error.message, suggestion: error.suggestion)
        } catch {
            setup = .failed(message: ConversionError.voiceMissing.message, suggestion: ConversionError.voiceMissing.suggestion)
        }
    }
}
