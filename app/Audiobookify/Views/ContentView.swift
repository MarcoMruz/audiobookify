import SwiftUI

struct ContentView: View {
    @Bindable var model: ConversionModel

    @State private var isSharing = false
    @State private var shareItems: [URL] = []

    var body: some View {
        NavigationSplitView {
            LibrarySidebar(model: model)
                .frame(minWidth: 230, idealWidth: 260)
        } detail: {
            detail
                .padding(28)
                // Tall enough that the busiest screen -- a book with a chapter
                // list -- still shows its Convert button. A window that can be
                // resized into a state where the reader cannot start is a bug,
                // not a preference.
                .frame(minWidth: 480, minHeight: 600)
                .background(
                    ShareAnchor(isPresented: $isSharing, items: shareItems)
                        .frame(width: 1, height: 1),
                    alignment: .bottom)
        }
        .frame(minHeight: 620)
        .animation(.easeInOut(duration: 0.2), value: model.screen)
        .onChange(of: model.shareRequest) { _, request in
            guard let request else { return }
            shareItems = [request]
            isSharing = true
            model.shareRequest = nil
        }
    }

    /// A selected audiobook wins over the conversion flow. Conversions no
    /// longer take over the window at all -- they run in the sidebar, so the
    /// reader can queue another book or browse the library while they work.
    @ViewBuilder
    private var detail: some View {
        if let book = model.selected {
            LibraryDetailView(book: book, model: model)
        } else {
            conversion
        }
    }

    @ViewBuilder
    private var conversion: some View {
        switch model.screen {
        case .settingUp(let state):
            SettingUpView(state: state)

        case .waitingForBook:
            DropZoneView { model.offer(url: $0) }

        case .bookReady(let book):
            BookReadyView(book: book, model: model)

        case .problem(let problem):
            ProblemView(problem: problem) { model.startOver() }
        }
    }
}
