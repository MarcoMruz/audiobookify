import AudiobookifyKit
import SwiftUI

struct RootView: View {
    static let readyScreen = LibraryView.self
    @Bindable var model: AppModel
    @Environment(\.scenePhase) private var phase
    @State private var showsPlayer = false

    var body: some View {
        Group {
            if model.setup == .ready {
                NavigationStack {
                    LibraryView(model: model)
                        .navigationDestination(for: LibraryBook.self) { BookView(model: model, book: $0) }
                }
                .safeAreaInset(edge: .bottom) {
                    if model.player.bookID != nil { MiniPlayer(player: model.player) { showsPlayer = true } }
                }
                .sheet(isPresented: $showsPlayer) { PlayerSheet(player: model.player) }
                .alert(model.player.problem?.message ?? "",
                       isPresented: Binding(get: { model.player.problem != nil }, set: { if !$0 { model.player.problem = nil } })) {
                    Button(Wording.allRight) { model.player.problem = nil }
                } message: { Text(model.player.problem?.suggestion ?? "") }
                .sheet(item: Binding(get: { model.draft.map(DraftID.init) }, set: { if $0 == nil { model.discardDraft() } })) { _ in
                    NavigationStack {
                        if let binding = Binding($model.draft) {
                            ConfirmView(draft: binding, isFetchingVoice: model.voiceDownload,
                                        onMake: { Task { await model.make() } }, onCancel: model.discardDraft)
                        }
                    }
                }
                .overlay { if model.isOpening { ProgressView(Wording.openingTheBook).padding().background(.regularMaterial, in: .rect(cornerRadius: 12)) } }
            } else {
                SetupView(state: model.setup) { Task { await model.prepare() } }
            }
        }
        .alert(model.problem?.message ?? "", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button(Wording.allRight) { model.problem = nil }
        } message: { Text(model.problem?.suggestion ?? "") }
        .onOpenURL { url in Task { await model.open(url) } }
        .onChange(of: model.keepsScreenAwake, initial: true) { _, awake in UIApplication.shared.isIdleTimerDisabled = awake }
        .onChange(of: phase) { _, now in
            if now == .active { model.refreshLibrary() } else { model.player.rememberPlace() }
        }
        .task { await model.prepare() }
    }
}

private struct DraftID: Identifiable { let id: URL; init(_ draft: BookDraft) { id = draft.source } }
