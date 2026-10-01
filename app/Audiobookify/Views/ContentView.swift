import SwiftUI
import AudiobookifyKit

struct ContentView: View {
    @Bindable var model: ConversionModel
    let player: AudiobookPlayer
    let listening: ListeningStore

    @State private var isSharing = false
    @State private var shareItems: [URL] = []

    var body: some View {
        NavigationSplitView {
            LibrarySidebar(model: model, listening: listening)
                .frame(minWidth: 230, idealWidth: 260)
        } detail: {
            detail
                .padding(28)
                // Pausing must never depend on finding the right page again.
                .safeAreaInset(edge: .bottom) {
                    NowPlayingBar(model: model, player: player, listening: listening)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 14)
                }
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
        // The detail's own height sits under the toolbar, so the window needs
        // that much more or the foot of the page and the player bar are cut off.
        .frame(minHeight: 660)
        .animation(.easeInOut(duration: 0.2), value: model.screen)
        .onChange(of: model.library) { _, books in
            // An audiobook deleted from the library must not go on talking with
            // nothing on screen to stop it.
            if let playing = player.bookID, !books.contains(where: { $0.id == playing }) {
                player.stop()
            }
        }
        // Shown from here rather than from the library pages, because a chapter
        // can fail while the reader is on any screen at all.
        .alert(player.problem?.message ?? "",
               isPresented: Binding(get: { player.problem != nil },
                                    set: { if !$0 { player.problem = nil } })) {
            Button("All right") { player.problem = nil }
        } message: {
            Text(player.problem?.suggestion ?? "")
        }
        .alert(model.notice ?? "", isPresented: Binding(get: { model.notice != nil },
                                                        set: { if !$0 { model.notice = nil } })) {
            Button("All right") { model.notice = nil }
        }
        // A book that could not be moved into the library has no page of its own to
        // show the problem on, so it is shown here when nothing is selected.
        .alert(model.libraryProblem?.message ?? "",
               isPresented: Binding(get: { model.libraryProblem != nil && model.selection == nil },
                                    set: { if !$0 { model.libraryProblem = nil } })) {
            Button(Wording.allRight) { model.libraryProblem = nil }
        } message: { Text(model.libraryProblem?.suggestion ?? "") }
        // Back from another app, or from her iPhone: a later place there is taken.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            player.adoptNewerPlace()
        }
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
        switch model.selection {
        case .book(let book):
            LibraryDetailView(book: book, model: model, player: player, listening: listening)
        case .chapter(let book, let index):
            ChapterDetailView(book: book, index: index, model: model, player: player,
                              listening: listening)
        case nil:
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
