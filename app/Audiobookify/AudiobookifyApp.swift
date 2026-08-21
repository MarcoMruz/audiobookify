import SwiftUI

@main
struct AudiobookifyApp: App {
    @State private var model = ConversionModel()

    var body: some Scene {
        Window("Audiobooks", id: "main") {
            ContentView(model: model)
                .task {
                    Notifier.requestPermission()
                    model.start()
                }
                .onDisappear { model.shutDown() }
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) { }
        }
    }
}
