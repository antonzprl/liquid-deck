// Writes the name on the banner.  swift title.swift FONTS BANNER.png OUT.png|OUT.jpg [LINE BELOW]
import AppKit
let a = CommandLine.arguments, back = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: a[2])))!
/// Inter, without installing it: FONTS is a folder with InterDisplay-SemiBold.otf and Inter-Medium.otf from github.com/rsms/inter (4.1, free also for logos, unlike SF Pro)
func inter(_ file: String, _ size: CGFloat) -> NSFont {
    let d = CTFontManagerCreateFontDescriptorsFromURL(URL(fileURLWithPath: a[1] + "/" + file + ".otf") as CFURL) as! [CTFontDescriptor]
    return CTFontCreateWithFontDescriptor(d[0], size, nil) as NSFont
}
let w = CGFloat(back.pixelsWide), h = CGFloat(back.pixelsHigh), k = w / 1280
let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w), pixelsHigh: Int(h), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0)!.retagging(with: .sRGB)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r); back.draw(in: NSRect(x: 0, y: 0, width: w, height: h))
func write(_ t: String, _ size: CGFloat, _ font: String, _ kern: CGFloat, _ alpha: CGFloat, _ x: CGFloat, _ y: CGFloat) {
    let f = inter(font, size * k)
    NSAttributedString(string: t, attributes: [.font: f, .kern: kern * k, .foregroundColor: NSColor(white: 1, alpha: alpha)]).draw(at: NSPoint(x: x * k, y: h - y * k + f.descender))          // y: the baseline, from the top
}
write("Liquid Deck", 86, "InterDisplay-SemiBold", -2.1, 1, 80, 324)
if a.count > 4 { write(a[4], 26, "Inter-Medium", -0.2, 0.8, 84, 378) }
let jpg = a[3].hasSuffix("jpg")
try! r.representation(using: jpg ? .jpeg : .png, properties: jpg ? [.compressionFactor: 0.92] : [:])!.write(to: URL(fileURLWithPath: a[3]))
