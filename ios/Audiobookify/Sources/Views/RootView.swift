import AudiobookifyKit
import SwiftUI

struct RootView: View {
    static let readyScreen = LibraryView.self
    @Bindable var model: AppModel
    @Environment(\.scenePhase) private var phase
    @State private var showsPlayer = false

    private var playerProblem: Binding<PlaybackError?> {
        Binding(get: { model.player.problem }, set: { model.player.problem = $0 })
    }

    var body: some View {
        Group {
            if model.setup == .ready {
                NavigationStack {
                    LibraryView(model: model)
                        .navigationDestination(for: LibraryBook.self) { BookView(model: model, book: $0) }
                }
                .safeAreaInset(edge: .bottom) {
                    if model.player.bookID != nil { MiniPlayer(player: model.player, onOpen: { showsPlayer = true },
                                                               onSwipe: { direction in Task { await model.swipe(direction) } }) }
                }
                .sheet(isPresented: $showsPlayer) {
                    PlayerSheet(player: model.player).problemAlert(playerProblem)
                }
                .problemAlert(showsPlayer ? .constant(nil) : playerProblem)
                .sheet(item: Binding(get: { model.draft.map(DraftID.init) }, set: { if $0 == nil { model.discardDraft() } })) { _ in
                    NavigationStack {
                        if let binding = Binding($model.draft) {
                            ConfirmView(draft: binding, isFetchingVoice: model.voiceDownload,
                                        onMake: { Task { await model.make() } }, onCancel: model.discardDraft)
                        }
                    }
                    // An alert behind an open sheet may never show; this one is on the sheet.
                    .problemAlert($model.problem)
                }
                .overlay { if model.isOpening { ProgressView(Wording.openingTheBook).padding().background(.regularMaterial, in: .rect(cornerRadius: 12)) } }
            } else {
                SetupView(state: model.setup) { Task { await model.prepare() } }
            }
        }
        .problemAlert(model.draft == nil ? $model.problem : .constant(nil))
        .alert(model.notice ?? "", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
            Button(Wording.allRight) { model.notice = nil }
        }
        .onChange(of: model.keepsScreenAwake, initial: true) { _, awake in UIApplication.shared.isIdleTimerDisabled = awake }
        .onChange(of: phase) { _, now in
            if now == .active {
                model.refreshLibrary()
                model.player.adoptNewerPlace()
            } else {
                model.player.rememberPlace()
            }
        }
        .task { await model.prepare() }
    }
}

private struct DraftID: Identifiable { let id: URL; init(_ draft: BookDraft) { id = draft.source } }

extension View {
    /// A plain problem in the converter's words, with one button to put it away.
    func problemAlert<P: PlainError>(_ problem: Binding<P?>) -> some View {
        alert(problem.wrappedValue?.message ?? "",
              isPresented: Binding(get: { problem.wrappedValue != nil }, set: { if !$0 { problem.wrappedValue = nil } })) {
            Button(Wording.allRight) { problem.wrappedValue = nil }
        } message: { Text(problem.wrappedValue?.suggestion ?? "") }
    }
}
