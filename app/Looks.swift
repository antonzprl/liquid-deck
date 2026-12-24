// The looks of an app's icon, as on the home screen: Dark, Clear and Tinted. macOS draws them itself, from the app's own layers or, for older
// icons, from the finished picture. It has no public way to ask for them, so everything is checked first: without it there is only the usual icon.
import AppKit

/// what a button that opens an app makes of its icon
struct AppLook: Codable, Equatable, Hashable {
    var style = "normal"                                      // Icon.Style
    var tint: String?                                         // for Tinted, nil = blue
    var bright: Bool?                                         // Tinted: true = the background has the color, not the icon on it
    static let blue = "#0a84ff"
    var worn: Icon.Style { Icon.Style(rawValue: style) ?? .normal }
    var color: String { tint ?? AppLook.blue }
}

enum Looks {
    static let work: Bool = {
        guard dlopen("/System/Library/PrivateFrameworks/IconServices.framework/IconServices", RTLD_NOW) != nil else { return false }
        func can(_ n: String, _ l: [String]) -> Bool { NSClassFromString(n).map { c in l.allSatisfy { c.instancesRespond(to: NSSelectorFromString($0)) } } ?? false }
        let ok = can("ISImageDescriptor", ["initWithSize:scale:", "setAppearance:", "setAppearanceVariant:", "setTintColor:"]) && can("IFColor", ["initWithCGColor:"])
            && can("ISBundleIcon", ["initWithBundleURL:", "prepareImageForDescriptor:"])
        if !ok { log("icons: this macOS draws no other looks") }
        return ok
    }()
    private static func new(_ n: String) -> NSObject { (NSClassFromString(n) as! NSObject.Type).perform(NSSelectorFromString("alloc"))!.takeUnretainedValue() as! NSObject }
    /// n: side in pixels, the icon itself is 824 of 1024 of it, as everywhere. nil = macOS can't
    static func draw(_ app: String, _ l: AppLook, _ n: Int) -> CGImage? {
        guard work, l.worn != .normal else { return nil }
        let size = NSSelectorFromString("initWithSize:scale:"), raw = new("ISImageDescriptor")
        typealias Size = @convention(c) (AnyObject, Selector, CGSize, Double) -> Unmanaged<NSObject>
        let d = unsafeBitCast(raw.method(for: size), to: Size.self)(raw, size, CGSize(width: n, height: n), 1).takeRetainedValue()
        d.setValue(l.worn == .clear || l.worn == .tinted && l.bright == true ? 0 : 1, forKey: "appearance")
        d.setValue(l.worn == .clear ? 3 : l.worn == .tinted ? 2 : 1, forKey: "appearanceVariant")
        if l.worn == .tinted {
            let c = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1), own = IconRender.rgb(l.color)
            let t = CGColor(colorSpace: c.colorSpace!, components: own.map { CGFloat($0) } + [1]) ?? c
            d.setValue(new("IFColor").perform(NSSelectorFromString("initWithCGColor:"), with: t)?.takeRetainedValue(), forKey: "tintColor")
        }
        guard let icon = new("ISBundleIcon").perform(NSSelectorFromString("initWithBundleURL:"), with: URL(fileURLWithPath: app) as NSURL)?.takeRetainedValue(),
              let im = icon.perform(NSSelectorFromString("prepareImageForDescriptor:"), with: d)?.takeUnretainedValue() as? NSObject else { return nil }
        let get = NSSelectorFromString("CGImage"), wait = NSSelectorFromString("placeholder")          // a placeholder: the real one isn't ready
        guard im.responds(to: get), !im.responds(to: wait) || im.value(forKey: "placeholder") as? Bool != true, let cg = unsafeBitCast(im.method(for: get), to: (@convention(c) (AnyObject, Selector) -> Unmanaged<CGImage>?).self)(im, get)?.takeUnretainedValue() else { return nil }
        return l.worn == .clear ? glass(cg, n) : flat(cg, n)?.makeImage()
    }
    private static func flat(_ im: CGImage, _ n: Int) -> CGContext? {
        guard let g = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        g.interpolationQuality = .high; g.draw(im, in: CGRect(x: 0, y: 0, width: n, height: n)); return g
    }
    /// Clear is meant to lie on glass, but macOS hands it over on flat grey (measured: 125 of 255 in every app). What is lighter becomes white
    /// you can see through, what is darker black. The outermost 6 of 512 pixels are a light edge: our glass has its own. Below the edge at the top
    /// and above the one at the bottom macOS adds more light, which fades out within 18 pixels: per column how much a pixel, and where it ends
    private static let light: [(x: Double, step: Double, end: Double)] = [(80, 0, 88), (90, 0.25, 88), (100, 0.38, 88), (120, 0.67, 77), (140, 1.08, 70), (160, 1.42, 68), (200, 1.72, 67.3), (256, 2, 67.5)]
    private static func light(_ x: Double) -> (step: Double, end: Double) {
        guard x > light[0].x, let i = light.firstIndex(where: { $0.x >= x }) else { return (x >= 256 ? 2 : 0, 67.5) }
        let a = light[i - 1], b = light[i], t = (x - a.x) / (b.x - a.x)
        return (a.step + (b.step - a.step) * t, a.end + (b.end - a.end) * t)
    }
    private static func glass(_ im: CGImage, _ n: Int) -> CGImage? {
        guard let g = flat(im, n), let p = g.data?.bindMemory(to: UInt8.self, capacity: n * n * 4) else { return nil }
        let grey = 125.0, u = 512 / Double(n), more = (0..<n).map { light(min(Double($0), Double(n - 1 - $0)) * u) }
        for i in 0..<n * n {
            let m = more[i % n], y = Double(min(i / n, n - 1 - i / n)) * u, l = max(0, m.end - y) * m.step
            let v = (Double(p[i * 4]) + Double(p[i * 4 + 1]) + Double(p[i * 4 + 2])) / 3, d = v - grey - l
            let a = p[i * 4 + 3] < 255 || abs(d) < 2.5 ? 0 : d > 0 ? min(1, d / (255 - grey - 0.37 * l)) : l > 0 ? 0 : -d / grey, w = UInt8((a * 255).rounded())          // what is light already gets less of it
            for c in 0..<3 { p[i * 4 + c] = d > 0 ? w : 0 }
            p[i * 4 + 3] = w
        }
        guard let all = g.makeImage(), let o = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: g.colorSpace!, bitmapInfo: g.bitmapInfo.rawValue) else { return nil }
        let s = CGFloat(n) * Apps.body, m = CGFloat(n) * 6 / 512, r = CGRect(x: (CGFloat(n) - s) / 2, y: (CGFloat(n) - s) / 2, width: s, height: s).insetBy(dx: m, dy: m)
        o.addPath(outline(r, s * 0.26 - m)); o.clip(); o.draw(all, in: CGRect(x: 0, y: 0, width: n, height: n))
        return o.makeImage()
    }
}
