// Apple's Liquid Glass, put together from the same parts macOS uses (backdrop, glassBackground filter, distance field, rim light),
// with every value open. The Neo (GlassRoom) and the window (LiquidView) both use this one layer, so they always match.
// These parts are not documented by Apple: if a future macOS lacks one, GlassLayer.works is false and the old pictures are used.
import AppKit
import QuartzCore

struct GlassLook: Codable, Equatable {
    var type = "clear"                                  // clear, regular, bright, dark
    var bend = 1.0, edge = 1.0                          // strength and width of the bending, 1 = Apple's
    var frost = 0.0, sharp = 0.5                        // milkiness 0...1; how finely the picture behind is seen 0.25...1
    var light = 1.0, lightWidth = 1.0, lightAngle = 0.0 // rim light: strength, thickness, direction in degrees (0 = from above)
    var prism = 0.0                                     // rainbow edge 0...1
    var color = 1.0, bright = 0.0                       // colour richness, brightness -1...1
    var tint: String?, tintAmount = 0.6
    var shadow = 0.3, glow = 0.0
    var round = 0.52, size = 1.0                        // 0 square ... 1 circle, 0.52 = the outline of Apple's app icons (measured); 1 = as before
    var grow = 1.0, bounce = 0.5, ripple = 0.5          // how it reacts to a press
    var sun = false, album = false, voice = false, merge = false

    init() {}
    /// settings added later get their standard value instead of making the file unreadable
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func n(_ k: CodingKeys, _ v: Double) -> Double { (try? c.decodeIfPresent(Double.self, forKey: k)).flatMap { $0 }.map { $0.isFinite ? $0 : v } ?? v }
        func b(_ k: CodingKeys) -> Bool { (try? c.decodeIfPresent(Bool.self, forKey: k)).flatMap { $0 } ?? false }
        type = (try? c.decodeIfPresent(String.self, forKey: .type)).flatMap { $0 } ?? type
        tint = (try? c.decodeIfPresent(String.self, forKey: .tint)).flatMap { $0 }
        bend = n(.bend, bend); edge = n(.edge, edge); frost = n(.frost, frost); sharp = n(.sharp, sharp)
        light = n(.light, light); lightWidth = n(.lightWidth, lightWidth); lightAngle = n(.lightAngle, lightAngle); prism = n(.prism, prism)
        color = n(.color, color); bright = n(.bright, bright); tintAmount = n(.tintAmount, tintAmount); shadow = n(.shadow, shadow); glow = n(.glow, glow)
        round = n(.round, round); if abs(round - 0.54) < 1e-6 { round = 0.52 }        // the standard before 2.17, a hair rounder than an app icon
        size = n(.size, size); grow = n(.grow, grow); bounce = n(.bounce, bounce); ripple = n(.ripple, ripple)
        sun = b(.sun); album = b(.album); voice = b(.voice); merge = b(.merge)
    }
    /// corner radius for a side length
    func radius(_ s: CGFloat) -> CGFloat { s / 2 * max(0.02, min(1, round)) }
}
struct GlassShape: Equatable { var rect: CGRect, radius: CGFloat }

final class GlassLayer: CALayer {
    private static func make(_ n: String) -> CALayer? { (NSClassFromString(n) as? CALayer.Type)?.init() }
    private static func filter(_ n: String) -> NSObject? {
        guard let c = NSClassFromString("CAFilter") as? NSObject.Type, c.responds(to: NSSelectorFromString("filterWithType:")) else { return nil }
        return c.perform(NSSelectorFromString("filterWithType:"), with: n)?.takeUnretainedValue() as? NSObject
    }
    private static func effect(_ n: String) -> NSObject? { (NSClassFromString(n) as? NSObject.Type)?.init() }
    static let works: Bool = filter("glassBackground") != nil && make("CABackdropLayer") != nil && make("CASDFLayer") != nil && make("CASDFElementLayer") != nil
        && effect("CASDFOutputEffect") != nil && effect("CASDFKeyFillHighlightEffect") != nil

    private let back = GlassLayer.make("CABackdropLayer")!, field = GlassLayer.make("CASDFLayer")!, rim = GlassLayer.make("CASDFLayer")!
    private var a: [CALayer] = [], b: [CALayer] = []
    private var last: (GlassLook, CGFloat, [GlassShape], CGFloat, Double)?

    override init() {
        super.init()
        field.name = "@0"
        let o = GlassLayer.effect("CASDFOutputEffect")!
        o.setValue(-10000, forKey: "minimum"); o.setValue(2, forKey: "maximum")
        field.setValue(o, forKey: "effect")
        back.addSublayer(field); addSublayer(back); addSublayer(rim)
        for l in [back, field, rim] { l.delegate = Still.shared }
    }
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }

    /// u: size of a key / 96. melt: how far neighbouring shapes flow into each other. turn: extra direction of the light in degrees
    func show(_ g: GlassLook, unit u: CGFloat, _ shapes: [GlassShape], melt: CGFloat = 0, turn: Double = 0) {
        if let l = last, l.0 == g, l.1 == u, l.2 == shapes, l.3 == melt, l.4 == turn { return }
        last = (g, u, shapes, melt, turn)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for l in [back, field, rim] { l.frame = bounds }
        for (host, list) in [(field, \GlassLayer.a), (rim, \GlassLayer.b)] {
            while self[keyPath: list].count < shapes.count { let e = GlassLayer.make("CASDFElementLayer")!; e.delegate = Still.shared; e.cornerCurve = .continuous; host.addSublayer(e); self[keyPath: list].append(e) }
            while self[keyPath: list].count > shapes.count { self[keyPath: list].removeLast().removeFromSuperlayer() }
            for (e, s) in zip(self[keyPath: list], shapes) { e.frame = s.rect; e.cornerRadius = min(s.radius, min(s.rect.width, s.rect.height) / 2) }
            host.setValue(max(melt, 0.01), forKey: "smoothness")
        }
        let reg = g.type == "regular", dark = g.type == "dark", half = min(shapes.first?.rect.width ?? 96, shapes.first?.rect.height ?? 96) / 2
        let f = GlassLayer.filter("glassBackground")!
        func set(_ k: String, _ v: Any) { f.setValue(v, forKey: "input" + k) }
        set("SourceSublayerName", "@0")
        // bending
        set("InnerRefractionAmount", -(reg ? 40 : 52) * g.bend * u); set("InnerRefractionHeight", min(20 * g.edge * u, half))
        set("OuterRefractionAmount", (reg ? 20 : 16) * g.bend * u); set("OuterRefractionHeight", (reg ? 16 : 10) * g.edge * u)
        set("RefractionDistance0", -1); set("RefractionDistance1", 0); set("RefractionOpacity", reg ? 0.6 : 0)
        // frost
        let fr = max(g.frost, reg ? 0.2 : 0), bo = min(1, fr * 5)
        set("BlurRadius", 20 * fr * u)
        for i in 0..<4 { set("BlurOpacity\(i)", bo) }
        set("BlurDistance0", -half); set("BlurDistance1", -1); set("BlurDistance2", 0); set("BlurDistance3", 0)
        // colour of the body
        set("FaceOpacity", 1)
        set("FaceColorMatrixWhite", (dark ? 0.62 : g.type == "bright" ? 1.2 : 1.08) + g.bright * 0.25)
        set("FaceColorMatrixBlack", (dark ? 0.0 : g.type == "bright" ? 0.3 : 0.125) + g.bright * 0.3)
        set("FaceColorMatrixSaturation", (reg ? 1.3 : 1.06) * g.color)
        set("FaceColorMatrixMaxLuma", reg ? 0.62 : 1); set("FaceColorMatrixMaxLumaSDR", reg ? 0.62 : 1)
        set("FaceColorMatrixFillColor", g.tint.map { hexColor($0, g.tintAmount) } ?? CGColor(srgbRed: 0.125, green: 0.125, blue: 0.125, alpha: 0))
        // inner glow
        set("BleedAmount", 28 * u); set("BleedHeight", 28 * u); set("BleedBlurRadius", 20 * u); set("BleedDistance0", 1); set("BleedDistance1", 0)
        set("BleedOpacity", g.glow); set("BleedDarkenBlend", 0); set("BleedColorMatrixWhite", 1.5); set("BleedColorMatrixBlack", 0.2); set("BleedColorMatrixSaturation", 1.3)
        set("ShadowOpacity", 0); set("RingShadowOpacity", 0); set("BlurFillDarkenOpacity", 0); set("MaxHeadroom", 1)
        set("KeyFillHighlightAmount", 0)
        // rainbow
        if g.prism > 0 { set("AberrationAmount", 26 * g.prism * u); set("AberrationHeight", min(22 * g.edge * u, half)); set("AberrationOffset", 0); set("AberrationAngle", 0) }
        back.setValue(max(0.25, min(1, g.sharp)), forKey: "scale"); back.setValue(30 * u, forKey: "marginWidth")
        back.filters = [f]
        // rim light: key from one side, a softer one from the opposite
        let h = GlassLayer.effect("CASDFKeyFillHighlightEffect")!, ang = (g.lightAngle + turn) * .pi / 180
        for (k, v) in ["keyHeight": g.lightWidth * u, "fillHeight": g.lightWidth * u, "keyAngle": ang, "fillAngle": ang + .pi, "keySpread": 1.45, "fillSpread": 1.45,
                       "keyAmount": min(1, 0.5 * g.light), "fillAmount": min(1, 0.4 * g.light), "curvature": 0.75, "diffuseHeightScale": 8, "diffuseAmountScale": 0.15 * max(1, g.light), "diffuseSpreadScale": 0.65] as [String: Double] { h.setValue(v, forKey: k) }
        for k in ["keyColor", "fillColor"] { h.setValue(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1), forKey: k) }
        rim.setValue(h, forKey: "effect")
        CATransaction.commit()
    }
    func hexColor(_ s: String, _ a: Double) -> CGColor {
        let v = UInt64(s.dropFirst(), radix: 16) ?? 0xffffff
        return CGColor(srgbRed: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255, alpha: a)
    }
}
/// no implicit animations
final class Still: NSObject, CALayerDelegate { static let shared = Still(); func action(for layer: CALayer, forKey event: String) -> CAAction? { NSNull() } }

/// takes a picture of one of our own windows, even far outside the screen. Needs no permission
enum Shot {
    private typealias F = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    private static let f: F? = dlsym(dlopen(nil, RTLD_NOW), "CGWindowListCreateImage").map { unsafeBitCast($0, to: F.self) }
    static func of(_ w: NSWindow) -> CGImage? { f?(.null, 8, UInt32(w.windowNumber), 1 | 8)?.takeRetainedValue() }
}
