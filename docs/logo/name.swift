// Landscape logo: the icon and the name beside it, without a background.
// swift name.swift ICON.png WHITE|BLACK HEIGHT OUT.png    (ICON.png: from Apple's ictool)
import AppKit
let a = CommandLine.arguments, h = CGFloat(Int(a[3])!), k = h / 160
let icon = NSImage(contentsOfFile: a[1])!
let font = NSFont.systemFont(ofSize: 92 * k, weight: .semibold)
let name = NSAttributedString(string: "Liquid Deck", attributes: [.font: font, .kern: -1.6 * k, .foregroundColor: a[2] == "WHITE" ? NSColor.white : NSColor(srgbRed: 0.11, green: 0.11, blue: 0.12, alpha: 1)])
let side = 128 * k, gap = 30 * k, w = (side + gap + name.size().width).rounded(.up)
let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w), pixelsHigh: Int(h), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0)!.retagging(with: .sRGB)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r); NSGraphicsContext.current!.imageInterpolation = .high
icon.draw(in: NSRect(x: 0, y: (h - side) / 2, width: side, height: side))
name.draw(at: NSPoint(x: side + gap, y: h / 2 - font.capHeight / 2 + font.descender))          // the capitals sit in the middle of the icon
try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[4]))
print(font.fontName, Int(w), Int(h))
