import SwiftUI
import AudiobookifyKit

/// What was found in the book, which parts of it to read, and how to save it.
struct BookReadyView: View {
    let book: SidecarEvent.BookSummary
    @Bindable var model: ConversionModel

    /// The measured height of the rows, so the list can be exactly as tall as
    /// it needs to be and scroll only once it would crowd out the controls.
    @State private var contentHeight: CGFloat = 0
    /// How much room the whole pane has, so the cap adapts to the window.
    @State private var paneHeight: CGFloat = 0
    @State private var showsVoices = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header

            if book.scanned {
                Label("This book is made of scanned pages, so the words will be read from the pictures first.",
                      systemImage: "text.viewfinder")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !model.allChapters.isEmpty {
                Divider()
                chapterChooser
            }

            Divider()
            options

            Spacer(minLength: 0)
            actions
        }
        .padding(4)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(book.title)
                .font(.title2.weight(.semibold))
                .lineLimit(2)
            Text(book.author)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Chapters

    private var chapterChooser: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("What to read")
                    .font(.headline)
                Spacer()
                Button("All") { model.chooseAllChapters() }
                    .disabled(model.chosenChapters.count == model.allChapters.count)
                Button("None") { model.chooseNoChapters() }
                    .disabled(model.chosenChapters.isEmpty)
            }
            .buttonStyle(.link)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(model.allChapters) { chapter in
                        ChapterRow(chapter: chapter,
                                   isOn: model.isChosen(chapter)) {
                            model.toggle(chapter)
                        }
                        if chapter.id != model.allChapters.last?.id {
                            Divider()
                        }
                    }
                }
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(key: ChapterListHeight.self,
                                               value: proxy.size.height)
                    })
            }
            .frame(height: ChapterListLayout.height(forContent: contentHeight,
                                                    availableHeight: paneHeight))
            // Without this a list that already fits still rubber-bands, which
            // suggests there is more to see when there is not.
            .scrollBounceBehavior(.basedOnSize)
            .onPreferenceChange(ChapterListHeight.self) { contentHeight = $0 }
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))

            Text(chosenSummary)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var chosenSummary: String {
        let count = model.chosenChapters.count
        guard count > 0 else { return "Nothing chosen yet." }
        let chapters = count == 1 ? "1 chapter" : "\(count) chapters"
        return "\(chapters) chosen · roughly \(Phrasing.duration(model.chosenSeconds)) of listening"
    }

    // MARK: - Options

    private var options: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Picker("This book is in", selection: $model.spokenLanguage) {
                    ForEach(BookLanguage.allCases) { language in
                        Text(language.label).tag(language)
                    }
                }
                Text("Change this if it doesn't sound right.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Picker("Reading speed", selection: $model.speed) {
                ForEach(ReadingSpeed.allCases) { speed in
                    Text(speed.label).tag(speed)
                }
            }
            .pickerStyle(.segmented)

            LabeledContent("Voice") {
                Button("\(model.voice.label) ›") {
                    model.openVoiceSheet()
                    showsVoices = true
                }
                .buttonStyle(.link)
            }
            .sheet(isPresented: $showsVoices, onDismiss: model.closeVoiceSheet) { VoiceSheet(model: model) }

            VStack(alignment: .leading, spacing: 6) {
                Picker("Save as", selection: $model.outputStyle) {
                    ForEach(OutputStyle.allCases) { style in
                        Text(style.label).tag(style)
                    }
                }
                Text(model.outputStyle.explanation)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var actions: some View {
        HStack {
            Button("Choose a different book") { model.startOver() }
            Spacer()
            Button("Make the audiobook") { model.convert() }
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .disabled(!model.canConvert)
        }
    }
}

/// Carries the height of the whole pane, so the list's cap can adapt to it.
private struct PaneHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}


/// Carries the measured height of the rows up to the view that sizes the list.
private struct ChapterListHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}


private struct ChapterRow: View {
    let chapter: SidecarEvent.ChapterSummary
    let isOn: Bool
    let toggle: () -> Void

    var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: { _ in toggle() })) {
            HStack {
                Text(chapter.title)
                    .lineLimit(1)
                Spacer()
                Text(Phrasing.duration(chapter.estimatedSeconds))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .toggleStyle(.checkbox)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}
