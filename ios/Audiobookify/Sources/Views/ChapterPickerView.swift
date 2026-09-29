import AudiobookifyKit
import SwiftUI

struct ChapterPickerView: View {
    let chapters: [Chapter]
    @Binding var chosen: Set<Int>

    var body: some View {
        List {
            Section {
                ForEach(chapters.indices, id: \.self) { index in
                    Button {
                        chosen = chosen.contains(index) ? chosen.subtracting([index]) : chosen.union([index])
                    } label: {
                        HStack {
                            Text(chapters[index].title).foregroundStyle(.primary)
                            Spacer()
                            if chosen.contains(index) { Image(systemName: "checkmark").foregroundStyle(.tint) }
                        }
                    }
                }
            }
        }
        .navigationTitle(Wording.whatToRead)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button(Wording.allChapters) { chosen = Set(chapters.indices) }
                Button(Wording.none) { chosen = [] }
            }
        }
    }
}
