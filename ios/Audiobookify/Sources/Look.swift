import CoreGraphics
import Foundation

/// The colours a book's screens take from its cover.
enum CoverColor {
    struct RGB: Equatable { let red, green, blue: Double }

    /// A book without a cover gets a colour of its own, the same every time for its title.
    static func placeholderHue(for title: String) -> Double {
        // FNV-1a over the title's scalars: Swift's own hash changes on every launch.
        let hash = title.unicodeScalars.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1.value)) &* 1_099_511_628_211 }
        return Double(hash % 360) / 360
    }

    /// The cover's average colour, by drawing it into a single pixel.
    static func average(of image: CGImage) -> RGB? {
        var pixel = [UInt8](repeating: 0, count: 4)
        let drawn = pixel.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard drawn else { return nil }
        return RGB(red: Double(pixel[0]) / 255, green: Double(pixel[1]) / 255, blue: Double(pixel[2]) / 255)
    }
}
