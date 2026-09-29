import AudiobookifyKit
import SwiftUI

@main
struct AudiobookifyApp: App {
    @State private var model = AppModel(paths: .standard(), installer: VoiceInstaller(directory: AppPaths.standard().voices))

    var body: some Scene {
        WindowGroup {
            WithLaunchAnimation { RootView(model: model) }
        }
    }
}
