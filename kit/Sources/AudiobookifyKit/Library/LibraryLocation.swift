import Foundation

/// Where the audiobooks are: iCloud Drive's Audiobookify folder, or this device.
public enum LibraryLocation: Equatable, Sendable {
    case cloud(URL), onDevice(URL)

    public static let containerID = "iCloud.com.marcomruz.audiobookify"

    public var folder: URL {
        switch self { case .cloud(let url), .onDevice(let url): return url }
    }

    public var isCloud: Bool { if case .cloud = self { return true }; return false }

    /// `container` is `FileManager.default.url(forUbiquityContainerIdentifier:)`, which
    /// may take a moment and must not run on the main thread in the apps.
    public static func resolve(onDevice: URL, container: () -> URL?) -> LibraryLocation {
        container().map { .cloud($0.appendingPathComponent("Documents")) } ?? .onDevice(onDevice)
    }
}
