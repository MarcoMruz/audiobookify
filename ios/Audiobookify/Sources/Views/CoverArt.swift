import AudiobookifyKit
import SwiftUI
import UIKit

/// Cover pictures, read once from disk and kept while the app runs.
@MainActor
enum CoverImages {
    private static let cache = NSCache<NSURL, UIImage>()

    static func image(for url: URL?) async -> UIImage? {
        guard let url else { return nil }
        if let kept = cache.object(forKey: url as NSURL) { return kept }
        guard let image = await Task.detached(operation: { UIImage(contentsOfFile: url.path) }).value else { return nil }
        cache.setObject(image, forKey: url as NSURL)
        return image
    }

    /// The colour a book's screens are tinted with: its cover's, or its placeholder's.
    static func tint(for book: LibraryBook, image: UIImage?) -> Color {
        if let cg = image?.cgImage, let average = CoverColor.average(of: cg) {
            return Color(red: average.red, green: average.green, blue: average.blue)
        }
        return Color(hue: CoverColor.placeholderHue(for: book.title), saturation: 0.45, brightness: 0.7)
    }
}

/// What a cover square shows while its picture comes from iCloud and off the disk.
enum CoverDisplay: Equatable {
    case picture, loading, titleTile

    static func show(hasFile: Bool, coming: Bool, imageLoaded: Bool, finishedReading: Bool) -> CoverDisplay {
        if imageLoaded { return .picture }
        if hasFile { return finishedReading ? .titleTile : .loading }
        return coming ? .loading : .titleTile
    }
}

/// A book's cover, or for a book without one, its title on a colour of its own.
struct CoverArt: View {
    let book: LibraryBook
    var size: CGFloat
    @State private var image: UIImage?
    /// The cover file last read, picture or not, so a file that cannot be read ends in the title.
    @State private var read: URL?

    var body: some View {
        let display = CoverDisplay.show(hasFile: book.cover != nil, coming: book.coverComing, imageLoaded: image != nil,
                                        finishedReading: book.cover != nil && read == book.cover)
        Group {
            switch display {
            case .picture:
                if let image { Image(uiImage: image).resizable().scaledToFill() }
            case .loading:
                Rectangle().fill(Color(.systemFill)).shimmer()
            case .titleTile:
                ZStack {
                    LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Text(book.title)
                        .font(.system(size: size * 0.1, weight: .bold, design: .serif))
                        .multilineTextAlignment(.center).foregroundStyle(.white)
                        .padding(size * 0.1).minimumScaleFactor(0.5)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.05, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: size * 0.06, y: size * 0.03)
        .accessibilityHidden(true)
        .task(id: book.cover) {
            image = await CoverImages.image(for: book.cover)
            read = book.cover
        }
    }

    private var tint: Color { CoverImages.tint(for: book, image: nil) }
}

/// The tint behind a book's screens, taken from its cover.
struct CoverBackdrop: View {
    let book: LibraryBook
    /// The full player is tinted all over; the book page fades into the page below the cover.
    var fillsScreen = false
    @State private var image: UIImage?

    var body: some View {
        let tint = CoverImages.tint(for: book, image: image)
        Group {
            if fillsScreen {
                ZStack {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
                            .blur(radius: 60).opacity(0.9)
                    } else {
                        tint
                    }
                    Color.black.opacity(0.35)
                }
            } else {
                LinearGradient(colors: [tint.opacity(0.85), Color(.systemBackground)], startPoint: .top, endPoint: .center)
            }
        }
        .ignoresSafeArea()
        .task(id: book.cover) { image = await CoverImages.image(for: book.cover) }
    }
}
