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

    /// The field opens on the tap itself, not once the search screen has appeared.
    private var selection: Binding<MainTab> {
        Binding(get: { selected }, set: { tab in
            isSearching = tab == .search
            selected = tab
        })
    }

    var body: some View {
        TabView(selection: selection) {
            ForEach(LibraryTab.allCases, id: \.self) { tab in
                Tab(value: MainTab.list(tab)) {
                    NavigationStack { LibraryView(model: model, tab: tab).bookDestination(model) }
                } label: {
                    Label(tab.tabLabel, systemImage: tab.systemImage)
                }
            }
            Tab(value: MainTab.search, role: .search) {
                NavigationStack { SearchView(model: model, query: query).bookDestination(model) }
            }
        }
        .searchable(text: $query, isPresented: $isSearching, prompt: Wording.searchPrompt)
        .nowPlayingAccessory(model: model, showsPlayer: $showsPlayer)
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
