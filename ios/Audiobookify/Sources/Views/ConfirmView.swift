import AudiobookifyKit
import SwiftUI

struct ConfirmView: View {
    @Bindable var model: AppModel
    @Binding var draft: BookDraft
    let isFetchingVoice: (done: Int64, total: Int64?)?
    let onMake: () -> Void
    let onCancel: () -> Void

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(draft.book.title).font(.title2.weight(.semibold))
                    Text(draft.book.author).foregroundStyle(.secondary)
                }
            }
            Section {
                NavigationLink {
                    ChapterPickerView(chapters: draft.book.chapters, chosen: $draft.chosen)
                } label: {
                    LabeledContent(Wording.whatToRead, value: Wording.chaptersChosen(draft.chosen.count, of: draft.book.chapters.count))
                }
                Picker(Wording.bookIsIn, selection: $draft.language) {
                    Text(Wording.language(Language.slovak)).tag(Language.slovak)
                    Text(Wording.language(Language.english)).tag(Language.english)
                }
                if model.showsVoiceLine {
                    NavigationLink { VoiceSheet(model: model) } label: {
                        LabeledContent(Wording.voice, value: draft.voice.label)
                    }
                }
                Picker(Wording.readingSpeed, selection: $draft.speed) {
                    ForEach(SpeedPreset.allCases, id: \.self) { Text(Wording.speed($0)).tag($0) }
                }
                Picker(Wording.saveAs, selection: $draft.output) {
                    ForEach(OutputChoice.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            } footer: {
                Text(draft.output.explanation)
            }
            Section {
                if let download = isFetchingVoice {
                    VStack(alignment: .leading) {
                        Text(Wording.gettingVoice)
                        ProgressView(value: Double(download.done), total: Double(max(download.total ?? 1, 1)))
                        Text(Wording.downloadDetail(done: download.done, total: download.total)).foregroundStyle(.secondary)
                    }
                } else {
                    Button(action: onMake) {
                        Text(Wording.makeTheAudiobook).font(.headline).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(!draft.canMake)
                }
                Button(Wording.chooseDifferentBook, role: .cancel, action: onCancel).frame(maxWidth: .infinity)
            }
        }
        .onChange(of: draft.language) { model.languageChanged() }
    }
}
