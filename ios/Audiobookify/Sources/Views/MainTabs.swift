import AudiobookifyKit
import SwiftUI

/// The Liquid Glass bar along the bottom: four lists, and search as its own button
/// on the right. What is playing sits in the bar's accessory, above the tabs.
struct MainTabs: View {
    @Bindable var model: AppModel
    @Binding var showsPlayer: Bool
    @State private var selected: MainTab = .list(.all)
    @State private var isSearching = false
    @State private var query = ""

    var body: some View {
        TabView(selection: $selected) {
            ForEach(LibraryTab.allCases, id: \.self) { tab in
                Tab(value: MainTab.list(tab)) {
                    NavigationStack {
                        Group {
                            if tab == .all { ShelvesView(model: model) } else { LibraryView(model: model, tab: tab) }
                        }
                        .bookDestination(model)
                    }
                } label: {
                    Label(tab.tabLabel, systemImage: tab.systemImage)
                }
            }
            Tab(value: MainTab.search, role: .search) {
                // Asked for once the screen is in the window: asked for on the tap, the
                // field opened, closed and opened again.
                NavigationStack { SearchView(model: model, query: query).bookDestination(model) }
                    // A tap anywhere but the field puts the keyboard away; a tapped book still opens.
                    .simultaneousGesture(TapGesture().onEnded(putKeyboardAway))
                    // Closed on the way out, so coming back opens it again.
                    .onAppear { isSearching = true }
                    .onChange(of: isSearching) { _, open in if open { SearchField.focus() } }
                    .onDisappear { isSearching = false }
            }
        }
        .searchable(text: $query, isPresented: $isSearching, prompt: Wording.searchPrompt)
        .nowPlayingAccessory(model: model, showsPlayer: $showsPlayer)
    }

    private func putKeyboardAway() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

/// Every list and the search results with their titles filtered as she types.
struct SearchView: View {
    @Bindable var model: AppModel
    let query: String

    var body: some View {
        let found = LibraryTabs.search(query, in: model.library)
        List(found) { book in
            NavigationLink(value: book) {
                BookRow(book: book, state: model.state(of: book), isFinished: model.listening.isFinished(book))
            }
        }
        .overlay {
            if found.isEmpty && !query.trimmingCharacters(in: .whitespaces).isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .navigationTitle(Wording.libraryTitle)
    }
}

extension View {
    func bookDestination(_ model: AppModel) -> some View {
        navigationDestination(for: LibraryBook.self) { BookView(model: model, book: $0) }
    }

    /// The now-playing bar in the tab bar's accessory, only while something plays.
    @ViewBuilder
    func nowPlayingAccessory(model: AppModel, showsPlayer: Binding<Bool>) -> some View {
        let bar = MiniPlayer(player: model.player, onOpen: { showsPlayer.wrappedValue = true },
                             onSwipe: { direction in Task { await model.swipe(direction) } })
        if #available(iOS 26.1, *) {
            tabViewBottomAccessory(isEnabled: model.player.bookID != nil) { bar }
        } else if model.player.bookID != nil {
            tabViewBottomAccessory { bar }
        } else {
            self
        }
    }
}
