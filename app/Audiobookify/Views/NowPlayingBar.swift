import AppKit
import SwiftUI
import AudiobookifyKit

/// What is playing, floating at the foot of the window wherever the reader is:
/// back 15, pause, on 15 · the book, its chapter and where she is · chapters and volume.
/// With nothing playing it stays, quiet, so the window does not jump.
struct NowPlayingBar: View {
    let model: ConversionModel
    let player: AudiobookPlayer
    let listening: ListeningStore

    @State private var showsChapters = false
    @State private var showsVolume = false

    var body: some View {
        HStack(spacing: 14) {
            transport
            NowPlayingDisplay(model: model, player: player, listening: listening)
            trailing
        }
        .padding(.leading, 18)
        .padding(.trailing, 14)
        .padding(.vertical, 4)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.separator.opacity(0.6), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        .frame(maxWidth: 620)
        .buttonStyle(.plain)
    }

    private var transport: some View {
        HStack(spacing: 14) {
            Button { player.skip(by: -Skip.seconds) } label: {
                Label(ChapterActions.back15, systemImage: "gobackward.15")
            }
            .help(ChapterActions.back15)

            Button {
                player.isPlaying ? player.pause() : player.resume()
            } label: {
                Label(player.isPlaying ? ChapterActions.pause : ChapterActions.resume,
                      systemImage: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title2)
                    .frame(width: 24)
            }
            .help(player.isPlaying ? ChapterActions.pause : ChapterActions.resume)

            Button { player.skip(by: Skip.seconds) } label: {
                Label(ChapterActions.forward15, systemImage: "goforward.15")
            }
            .help(ChapterActions.forward15)
        }
        .labelStyle(.iconOnly)
        .font(.title3)
        .foregroundStyle(.secondary)
        .disabled(!player.isActive)
    }

    private var trailing: some View {
        HStack(spacing: 12) {
            if Playbar.showsChapters(player.queue) {
                Button { showsChapters.toggle() } label: {
                    Label(ChapterActions.chapters, systemImage: "list.bullet")
                }
                .help(ChapterActions.chapters)
                .popover(isPresented: $showsChapters, arrowEdge: .top) {
                    NowPlayingChapters(player: player) { showsChapters = false }
                }
            }

            Button { showsVolume.toggle() } label: {
                Label(ChapterActions.volume, systemImage: Playbar.volumeSymbol(player.volume))
                    .frame(width: 20)
            }
            .help(ChapterActions.volume)
            .popover(isPresented: $showsVolume, arrowEdge: .top) {
                Slider(value: Binding(get: { Double(player.volume) },
                                      set: { player.volume = Float($0) }), in: 0...1)
                    .accessibilityLabel(ChapterActions.volume)
                    .frame(width: 160)
                    .padding(12)
            }
        }
        .labelStyle(.iconOnly)
        .font(.body)
        .foregroundStyle(.secondary)
    }
}

/// The middle of the bar: the book, who wrote it and the chapter, a menu, and underneath a
/// line to click or drag. Clicking the titles goes back to the page of what is
/// playing. With nothing playing, only the app's icon.
private struct NowPlayingDisplay: View {
    let model: ConversionModel
    let player: AudiobookPlayer
    let listening: ListeningStore

    var body: some View {
        Group {
            if let book = player.book {
                playing(book)
            } else {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 28, height: 28)
                    .accessibilityLabel(ChapterActions.nothingPlaying)
            }
        }
        .frame(minHeight: 44)
        .frame(maxWidth: .infinity)
    }

    private func playing(_ book: SidecarEvent.Library.Book) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 8) {
                Button(action: open) {
                    VStack(spacing: 0) {
                        Text(book.title)
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                        if let subtitle = Playbar.subtitle(author: book.author,
                                                           chapter: player.queue.currentMark?.title,
                                                           book: book.title) {
                            Text(subtitle)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .help(book.title)

                NowPlayingMenu(model: model, player: player, listening: listening, book: book)
            }
            NowPlayingLine(player: player)
        }
    }

    /// Back to the page of what is playing: its chapter, or the whole audiobook.
    private func open() {
        guard let book = player.book else { return }
        model.selection = book.hasChaptersToShow
            ? .chapter(book: book, index: player.queue.current)
            : .book(book)
    }
}

/// How far through the chapter, with the time played and the time left either
/// side: a line to click or drag to. It thickens under the pointer.
private struct NowPlayingLine: View {
    let player: AudiobookPlayer

    /// Where the reader is dragging to. While set, the line follows her hand
    /// rather than the clock, and the jump happens when she lets go.
    @State private var dragged: Double?
    @State private var isHovering = false

    private var shown: Double { dragged ?? player.elapsed }

    var body: some View {
        HStack(spacing: 6) {
            Text(Phrasing.clock(shown))
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(Color.accentColor)
                        .frame(width: geometry.size.width
                               * Playbar.fraction(elapsed: shown, length: player.chapterLength))
                }
                .frame(height: isHovering || dragged != nil ? 6 : 4)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { dragged = seconds(at: $0.location.x, in: geometry.size.width) }
                    .onEnded {
                        player.seek(toElapsed: seconds(at: $0.location.x, in: geometry.size.width))
                        dragged = nil
                    })
                .onHover { isHovering = $0 }
            }
            .frame(height: 10)
            Text(Phrasing.remaining(elapsed: shown, length: player.chapterLength))
        }
        .font(.system(size: 9).monospacedDigit())
        .foregroundStyle(.secondary)
        .disabled(player.chapterLength <= 0)
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .accessibilityElement()
        .accessibilityLabel(ChapterActions.whereYouAre)
        .accessibilityValue(Phrasing.position(elapsed: shown, length: player.chapterLength))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: player.skip(by: Skip.seconds)
            case .decrement: player.skip(by: -Skip.seconds)
            @unknown default: break
            }
        }
    }

    private func seconds(at x: CGFloat, in width: CGFloat) -> Double {
        Playbar.seconds(atX: Double(x), width: Double(width), length: player.chapterLength)
    }
}

/// The `⋯` at the display's right: moving between chapters, the speed, and
/// what can be done with the audiobook playing.
private struct NowPlayingMenu: View {
    let model: ConversionModel
    let player: AudiobookPlayer
    let listening: ListeningStore
    let book: SidecarEvent.Library.Book

    var body: some View {
        Menu {
            Button(ChapterActions.previous, action: player.previous)
            Button(ChapterActions.next, action: player.next)
                .disabled(!Playbar.canGoNext(player.queue))

            Picker(ChapterActions.speed, selection: Binding(get: { player.rate }, set: player.setRate)) {
                ForEach(PlaybackRate.slowestFirst, id: \.self) { Text(PlaybackRate.label($0)).tag($0) }
            }

            Divider()

            Button(Playbar.favouriteAction(isFavourite: listening.isFavourite(book))) {
                listening.setFavourite(!listening.isFavourite(book), for: book)
            }
            Button(ChapterActions.sendToPhone) { model.prepareForSharing(book) }
                .disabled(model.state(of: book) != .here)
            Button(ChapterActions.goToAudiobook) { model.selection = .book(book) }
        } label: {
            Label(ChapterActions.more, systemImage: "ellipsis")
                .labelStyle(.iconOnly)
                .foregroundStyle(.secondary)
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(ChapterActions.more)
    }
}

/// The chapters of the book playing, the current one ticked; picking one goes there.
private struct NowPlayingChapters: View {
    let player: AudiobookPlayer
    let dismiss: () -> Void

    var body: some View {
        ScrollViewReader { proxy in
            List(Array(player.queue.marks.enumerated()), id: \.offset) { index, mark in
                Button {
                    player.goToChapter(index)
                    dismiss()
                } label: {
                    HStack {
                        Text(mark.title).lineLimit(1)
                        Spacer()
                        if index == player.queue.current {
                            Image(systemName: "speaker.wave.2.fill")
                                .foregroundStyle(.tint)
                                .accessibilityLabel(ChapterActions.nowPlaying)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .id(index)
            }
            .frame(width: 280, height: 320)
            .onAppear { proxy.scrollTo(player.queue.current, anchor: .center) }
        }
    }
}
