import AppKit
// 画 app 图标：swift icon.swift 输出.iconset
let out = CommandLine.arguments[1]
for (n, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    let k = CGFloat(px) / 1024
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ rad: CGFloat, _ c: NSColor) { c.setFill(); NSBezierPath(roundedRect: NSRect(x: x * k, y: y * k, width: w * k, height: h * k), xRadius: rad * k, yRadius: rad * k).fill() }
    box(100, 100, 824, 824, 185, NSColor(red: 0.10, green: 0.17, blue: 0.24, alpha: 1))
    box(230, 660, 564, 90, 40, .white)
    box(230, 500, 380, 90, 40, NSColor(red: 0.35, green: 0.65, blue: 1, alpha: 1))
    box(330, 380, 464, 90, 40, NSColor(red: 1, green: 0.68, blue: 0.3, alpha: 1))
    box(230, 260, 300, 90, 40, NSColor(red: 0.45, green: 0.82, blue: 0.55, alpha: 1))
    try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/icon_\(n).png"))
}
