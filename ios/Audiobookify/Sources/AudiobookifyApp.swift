import AudiobookifyKit
import SwiftUI

@main
struct AudiobookifyApp: App {
    @State private var model: AppModel?

    var body: some Scene {
        WindowGroup {
            WithLaunchAnimation {
                Group {
                    if let model { RootView(model: model) } else { Color("LaunchBackground").ignoresSafeArea() }
                }
                .task { if model == nil { model = await Self.makeModel() } }
            }
        }
    }

    /// Finding iCloud can take a moment and must not hold up the main thread,
    /// so it happens while the launch animation plays.
    private static func makeModel() async -> AppModel {
        let paths = AppPaths.standard()
        let location = await Task.detached {
            LibraryLocation.resolve(onDevice: paths.library, container: {
                FileManager.default.url(forUbiquityContainerIdentifier: LibraryLocation.containerID)
            })
        }.value
        return AppModel(paths: paths, installer: VoiceInstaller(directory: paths.voices), location: location)
    }
}
