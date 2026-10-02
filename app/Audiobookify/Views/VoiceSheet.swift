import SwiftUI
import AVFoundation
import AudiobookifyKit

/// Plays a short sample of a voice, if the app has one.
@MainActor
@Observable
final class VoiceSample {
    private var player: AVAudioPlayer?

    static func url(_ choice: VoiceChoice, _ language: BookLanguage) -> URL? {
        Bundle.main.url(forResource: VoiceText.listenFile(choice, language),
                        withExtension: "m4a", subdirectory: "Listen")
    }

    func play(_ choice: VoiceChoice, _ language: BookLanguage) {
        player?.stop()
        guard let url = Self.url(choice, language) else { return }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }

    func stop() { player?.stop() }
}

/// The voices on offer for the book's language, each with what it costs in time.
struct VoiceSheet: View {
    @Bindable var model: ConversionModel
    @Environment(\.dismiss) private var dismiss
    @State private var sample = VoiceSample()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(VoiceText.title).font(.title2.weight(.semibold))

            ForEach(model.offeredVoices, id: \.choice) { offer in
                card(offer)
            }

            HStack {
                Spacer()
                Button(VoiceText.done) { dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 440)
        .onDisappear { sample.stop() }
    }

    private func card(_ offer: VoiceOffer) -> some View {
        let isChosen = model.voice == offer.choice
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: isChosen ? "largecircle.fill.circle" : "circle")
                .foregroundStyle(isChosen ? Color.accentColor : .secondary)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(offer.choice.label).font(.headline)
                Text(offer.choice.blurb)
                Text(costLine(offer.choice))
                    .foregroundStyle(.secondary)
                if let estimate = model.estimates[offer.choice], VoiceText.needsPower(workSeconds: estimate.seconds) {
                    Text(VoiceText.keepPowered).foregroundStyle(.secondary)
                }
                if !offer.installed {
                    Text(VoiceText.firstTime(megabytes: offer.downloadMB)).foregroundStyle(.secondary)
                }
            }
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(VoiceText.listen) { sample.play(offer.choice, model.spokenLanguage) }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(VoiceSample.url(offer.choice, model.spokenLanguage) == nil)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10)
            .strokeBorder(isChosen ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: isChosen ? 2 : 1))
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .onTapGesture { model.choose(offer.choice) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
    }

    private func costLine(_ choice: VoiceChoice) -> String {
        guard let estimate = model.estimates[choice] else {
            return model.estimateFailed ? VoiceText.noEstimate : VoiceText.working
        }
        return choice.costLine(workSeconds: estimate.seconds, measured: estimate.measured,
                               reason: estimate.reason, now: .now, calendar: .current)
    }
}
