// Turns a logo tile (Support/Icon/logo-*.png) into a macOS app icon: the tile on a transparent
// canvas with Apple's standard margin (824 of 1024 px) and a soft shadow.
// Usage: swift make_icon.swift <logo.png> <out.iconset>   → every size of an .iconset
//        swift make_icon.swift <logo.png> <out.png>       → a single 1024 px PNG
import AppKit

let logo = NSImage(contentsOfFile: CommandLine.arguments[1])!
let out = URL(fileURLWithPath: CommandLine.arguments[2])

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current!.imageInterpolation = .high
    let s = CGFloat(px)
    let tile = s * 824 / 1024
    let rect = NSRect(x: (s - tile) / 2, y: (s - tile) / 2 + s * 0.01, width: tile, height: tile)
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.01)
    shadow.shadowBlurRadius = s * 0.025
    shadow.set()
    logo.draw(in: rect)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

if out.pathExtension == "png" {
    try render(1024).write(to: out)
} else {
    try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    for base in [16, 32, 128, 256, 512] {
        try render(base).write(to: out.appendingPathComponent("icon_\(base)x\(base).png"))
        try render(base * 2).write(to: out.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
    }
}
