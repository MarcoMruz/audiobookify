import SwiftUI

struct RootView: View {
    @Bindable var model: AppModel

    var body: some View {
        Group {
            if model.setup == .ready {
                Text("")   // replaced by LibraryView in Task 9
            } else {
                SetupView(state: model.setup) { Task { await model.prepare() } }
            }
        }
        .task { await model.prepare() }
    }
}
