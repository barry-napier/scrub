// Renders the app icon SVG to every size with see-through corners.
// usage: swift scripts/render_icon.swift assets/icon.svg Scrub/Assets.xcassets/AppIcon.appiconset
// (qlmanage paints the corners white, so do not use it for icons.)
import AppKit
let args = CommandLine.arguments
guard let image = NSImage(contentsOf: URL(fileURLWithPath: args[1])) else { fatalError("cannot read svg") }
let sizes = [16, 32, 128, 256, 512]
for s in sizes { for k in [1, 2] {
    let px = s * k
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.clear.set(); NSRect(x: 0, y: 0, width: px, height: px).fill()
    image.draw(in: NSRect(x: 0, y: 0, width: px, height: px), from: .zero, operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    let name = "icon_\(s)x\(s)\(k == 2 ? "@2x" : "").png"
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]).appending(path: name))
}}
print("ok")
