// Landscape logo: the icon and the name beside it, without a background.
// swift name.swift FONTS ICON.png WHITE|BLACK HEIGHT OUT.png    (ICON.png: from Apple's ictool)
import AppKit
let a = CommandLine.arguments, h = CGFloat(Int(a[4])!), k = h / 160
/// Inter, without installing it: FONTS is a folder with InterDisplay-SemiBold.otf and Inter-Medium.otf from github.com/rsms/inter (4.1, free also for logos, unlike SF Pro)
func inter(_ file: String, _ size: CGFloat) -> NSFont {
    let d = CTFontManagerCreateFontDescriptorsFromURL(URL(fileURLWithPath: a[1] + "/" + file + ".otf") as CFURL) as! [CTFontDescriptor]
    return CTFontCreateWithFontDescriptor(d[0], size, nil) as NSFont
}
let icon = NSImage(contentsOfFile: a[2])!
let font = inter("InterDisplay-SemiBold", 90 * k)
let name = NSAttributedString(string: "Liquid Deck", attributes: [.font: font, .kern: -2.2 * k, .foregroundColor: a[3] == "WHITE" ? NSColor.white : NSColor(srgbRed: 0.11, green: 0.11, blue: 0.12, alpha: 1)])
let side = 128 * k, gap = 30 * k, w = (side + gap + name.size().width + 6 * k).rounded(.up)          // 6: the last letter reaches further than its tight spacing says
let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w), pixelsHigh: Int(h), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0)!.retagging(with: .sRGB)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r); NSGraphicsContext.current!.imageInterpolation = .high
icon.draw(in: NSRect(x: 0, y: (h - side) / 2, width: side, height: side))
name.draw(at: NSPoint(x: side + gap, y: h / 2 - font.capHeight / 2 + font.descender))          // the capitals sit in the middle of the icon
try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[5]))
print(font.fontName, Int(w), Int(h))
