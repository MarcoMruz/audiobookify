import SwiftUI
import AudiobookifyKit

@main
struct AudiobookifyApp: App {
    @State private var model = ConversionModel()
    @State private var player = AudiobookPlayer()
    @State private var listening = ListeningStore(local: DefaultsShelf(), cloud: Self.cloud)
    @State private var cloudWatch: NSObjectProtocol?

    private static let cloud = CloudShelf()

    var body: some Scene {
        Window("Audiobooks", id: "main") {
            ContentView(model: model, player: player, listening: listening)
                .task {
                    Notifier.requestPermission()
                    player.positions = listening
                    player.onChapterChange = { [model] book, index, previous in
                        model.follow(playingChapter: index, of: book, from: previous)
                    }
                    player.onChapterFinished = { [model, listening] bookID, file in
                        guard let book = model.library.first(where: { $0.id == bookID }) else { return }
                        listening.finished(chapter: file, of: book)
                    }
                    // The window can close and reopen; one watch is enough.
                    if cloudWatch == nil {
                        cloudWatch = Self.cloud.watch { [listening] keys in
                            listening.cloudChanged(keys: keys)
                        }
                    }
                    model.start()
                }
                .onDisappear { model.shutDown() }
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) { }
            ListeningCommands(player: player)
        }
    }
}

/// Pause, continue, fifteen seconds back or on, previous, next and the speed,
/// on every screen. In a menu rather than on the buttons, so the shortcuts
/// exist exactly once and the menu shows the reader what they are.
private struct ListeningCommands: Commands {
    let player: AudiobookPlayer

    var body: some Commands {
        CommandMenu("Listening") {
            Button(player.isPlaying ? ChapterActions.pause : ChapterActions.resume) {
                player.isPlaying ? player.pause() : player.resume()
            }
            .keyboardShortcut(.space, modifiers: [])
            .disabled(!player.isActive)

            Button(ChapterActions.back15) { player.skip(by: -Skip.seconds) }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
                .disabled(!player.isActive)
            Button(ChapterActions.forward15) { player.skip(by: Skip.seconds) }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
                .disabled(!player.isActive)

            Button(ChapterActions.previous, action: player.previous)
                .keyboardShortcut(.leftArrow, modifiers: .command)
                .disabled(!player.isActive || player.queue.marks.count < 2)
            Button(ChapterActions.next, action: player.next)
                .keyboardShortcut(.rightArrow, modifiers: .command)
                .disabled(player.queue.next() == nil)

            Divider()

            Picker(ChapterActions.speed, selection: Binding(get: { player.rate }, set: player.setRate)) {
                ForEach(PlaybackRate.slowestFirst, id: \.self) { Text(PlaybackRate.label($0)).tag($0) }
            }
            .disabled(!player.isActive)
        }
    }
}
