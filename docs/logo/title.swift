// Writes the name on the banner.  swift title.swift BANNER.png OUT.png|OUT.jpg [LINE BELOW]
import AppKit
let a = CommandLine.arguments, back = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: a[1])))!
let w = CGFloat(back.pixelsWide), h = CGFloat(back.pixelsHigh), k = w / 1280
let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w), pixelsHigh: Int(h), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0)!.retagging(with: .sRGB)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r); back.draw(in: NSRect(x: 0, y: 0, width: w, height: h))
func write(_ t: String, _ size: CGFloat, _ weight: NSFont.Weight, _ kern: CGFloat, _ alpha: CGFloat, _ x: CGFloat, _ y: CGFloat) {
    let f = NSFont.systemFont(ofSize: size * k, weight: weight)
    NSAttributedString(string: t, attributes: [.font: f, .kern: kern * k, .foregroundColor: NSColor(white: 1, alpha: alpha)]).draw(at: NSPoint(x: x * k, y: h - y * k + f.descender))          // y: the baseline, from the top
}
write("Liquid Deck", 88, .semibold, -2, 1, 80, 324)
if a.count > 3 { write(a[3], 28, .medium, -0.2, 0.8, 84, 378) }
let jpg = a[2].hasSuffix("jpg")
try! r.representation(using: jpg ? .jpeg : .png, properties: jpg ? [.compressionFactor: 0.92] : [:])!.write(to: URL(fileURLWithPath: a[2]))
