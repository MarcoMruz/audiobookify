import SwiftUI
import UniformTypeIdentifiers
import AudiobookifyKit

/// The first thing the reader sees: somewhere to put a book.
struct DropZoneView: View {
    let onPick: (URL) -> Void

    @State private var isTargeted = false
    @State private var isChoosing = false

    var body: some View {
        VStack(spacing: 22) {
            Image(systemName: "book.closed")
                .font(.system(size: 52, weight: .light))
                .foregroundStyle(.secondary)

            VStack(spacing: 8) {
                Text("Drop a book here")
                    .font(.title2.weight(.medium))
                Text("An ebook, a PDF, or a text file. It will be read aloud "
                     + "and saved so you can listen to it.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Button("Choose a book…") { isChoosing = true }
                .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [9, 7]))
                .foregroundStyle(isTargeted ? Color.accentColor : Color.secondary.opacity(0.35))
                .background(
                    RoundedRectangle(cornerRadius: 18)
                        .fill(isTargeted ? Color.accentColor.opacity(0.08) : Color.clear)
                )
        )
        .animation(.easeOut(duration: 0.15), value: isTargeted)
        .onDrop(of: [.fileURL], isTargeted: $isTargeted, perform: handleDrop)
        .fileImporter(isPresented: $isChoosing,
                      allowedContentTypes: Self.acceptedTypes,
                      allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first { onPick(url) }
        }
    }

    /// `.epub` has no system-declared type on every macOS version, and
    /// Markdown resolves to different identifiers depending on what else is
    /// installed, so both are looked up by extension with a sensible fallback.
    private static var acceptedTypes: [UTType] {
        var types: [UTType] = [.pdf, .plainText]
        for suffix in ConversionModel.acceptedExtensions {
            if let type = UTType(filenameExtension: suffix) {
                types.append(type)
            }
        }
        return types
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
            guard let url else { return }
            Task { @MainActor in onPick(url) }
        }
        return true
    }
}
