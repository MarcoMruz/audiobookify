import AppKit
// usage: sym <outdir> name[:weight] ...   weight: regular|medium|semibold|bold
let out = CommandLine.arguments[1]
let weights: [String: NSFont.Weight] = ["regular": .regular, "medium": .medium, "semibold": .semibold, "bold": .bold, "light": .light]
for arg in CommandLine.arguments.dropFirst(2) {
    let parts = arg.split(separator: ":").map(String.init)
    let name = parts[0], weight = weights[parts.count > 1 ? parts[1] : "regular"]!
    guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { print("missing \(name)"); continue }
    let config = NSImage.SymbolConfiguration(pointSize: 96, weight: weight)
    let image = base.withSymbolConfiguration(config)!
    let size = image.size
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(origin: .zero, size: size))
    NSGraphicsContext.restoreGraphicsState()
    let file = "\(out)/\(name)\(parts.count > 1 ? "-" + parts[1] : "").png"
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
    print(file.split(separator: "/").last!, Int(size.width), Int(size.height))
}
