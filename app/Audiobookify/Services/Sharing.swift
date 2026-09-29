import AppKit
import SwiftUI
import AudiobookifyKit

/// Getting the finished audiobook onto a phone.
///
/// What was actually verified about LocalSend, rather than assumed:
///
///   * It ships a real macOS share extension. Its `Info.plist` declares
///     `NSExtensionPointIdentifier = com.apple.share-services`, which is the
///     system share sheet, so it appears in `NSSharingServicePicker` like any
///     other share destination.
///   * There is a known regression (localsend/localsend#1765) where the
///     extension needs LocalSend to already be running. That is their bug, not
///     something this app can fix — but it is a good reason never to make the
///     share sheet the *only* way out.
///   * It was not installed on the development machine, so its entry could not
///     be observed first-hand. The share sheet is populated by the system, so
///     nothing here depends on LocalSend specifically.
///
/// Hence: offer the system share sheet, and always offer Finder as well.
enum Sharing {
    /// Verified from LocalSend's own `AppInfo.xcconfig`.
    static let localSendBundleIdentifier = "org.localsend.localsendApp"

    static var isLocalSendInstalled: Bool {
        NSWorkspace.shared.urlForApplication(
            withBundleIdentifier: localSendBundleIdentifier) != nil
    }

    /// The one file worth handing to another app.
    ///
    /// A conversion can produce a folder of chapters *and* a zip of the same
    /// chapters. Sending a folder over the share sheet is unreliable and
    /// unhelpful; the zip is one file and arrives intact.
    static func shareableItem(from outputs: [String]) -> URL? {
        let urls = outputs.map { URL(fileURLWithPath: $0) }
        return urls.first { $0.pathExtension.lowercased() == "m4b" }
            ?? urls.first { $0.pathExtension.lowercased() == "zip" }
            ?? urls.first { !isDirectory($0) }
            ?? urls.first
    }

    static func revealInFinder(_ outputs: [String]) {
        let urls = outputs.map { URL(fileURLWithPath: $0) }
        guard let target = shareableItem(from: outputs) ?? urls.first else { return }
        NSWorkspace.shared.activateFileViewerSelecting([target])
    }

    private static func isDirectory(_ url: URL) -> Bool {
        var directory: ObjCBool = false
        FileManager.default.fileExists(atPath: url.path, isDirectory: &directory)
        return directory.boolValue
    }
}

/// An invisible view that exists only to give the share sheet something to
/// point at. `NSSharingServicePicker` must be anchored to a real `NSView`.
struct ShareAnchor: NSViewRepresentable {
    @Binding var isPresented: Bool
    let items: [URL]

    func makeNSView(context: Context) -> NSView {
        NSView(frame: .zero)
    }

    func updateNSView(_ view: NSView, context: Context) {
        guard isPresented, !items.isEmpty else { return }

        // Presenting during the view update itself upsets AppKit; hand it back
        // to the run loop first.
        DispatchQueue.main.async {
            isPresented = false
            let picker = NSSharingServicePicker(items: items)
            picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
        }
    }
}
