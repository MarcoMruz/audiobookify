import AVFoundation
import AudiobookifyKit
import SwiftUI

/// One card per voice offered for this book: what it sounds like, how long this book takes, and a sample.
struct VoiceSheet: View {
    @Bindable var model: AppModel
    @State private var sample: AVAudioPlayer?

    var body: some View {
        let language = model.draft?.language ?? Language.slovak
        let characters = model.draft.map(Self.characters) ?? 0
        List {
            Section {
                ForEach(model.offeredVoices, id: \.self) { voice in
                    card(voice, language: language, characters: characters)
                }
            } footer: {
                if model.isMacThere { Text(Wording.madeOnMac) }
            }
        }
        .navigationTitle(Wording.chooseVoice)
        .onDisappear { sample?.stop() }
    }

    private func card(_ voice: ReadingVoice, language: String, characters: Int) -> some View {
        let lines = VoiceCards.lines(voice, characters: characters, macVoice: model.macVoices[MacVoices.key(voice, language)],
                                     now: Date(), calendar: .current)
        return HStack(alignment: .top, spacing: 12) {
            Button { model.chooseVoice(voice) } label: {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(voice.label).font(.headline)
                        ForEach(lines, id: \.self) { Text($0).font(.subheadline).foregroundStyle(.secondary) }
                    }
                    Spacer(minLength: 8)
                    if model.draft?.voice == voice {
                        Image(systemName: "checkmark").font(.headline).foregroundStyle(.tint)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(model.draft?.voice == voice ? .isSelected : [])
            Button(Wording.listen, systemImage: "play.circle") { play(voice, language: language) }
                .labelStyle(.iconOnly).font(.title2)
                .buttonStyle(.borderless)
                .accessibilityLabel("\(Wording.listen): \(voice.label)")
        }
        .padding(.vertical, 4)
    }

    private func play(_ voice: ReadingVoice, language: String) {
        guard let url = Bundle.main.url(forResource: "\(voice.rawValue)-\(language)", withExtension: "m4a",
                                        subdirectory: "Listen") else { return }
        // Her audiobook stops while she hears a sample, so the two never talk over each other.
        if model.player.isPlaying { model.player.pause() }
        sample?.stop()
        sample = try? AVAudioPlayer(contentsOf: url)
        sample?.play()
    }

    private static func characters(_ draft: BookDraft) -> Int {
        draft.chosen.sorted().filter { draft.book.chapters.indices.contains($0) }
            .reduce(0) { $0 + draft.book.chapters[$1].text.count }
    }
}
