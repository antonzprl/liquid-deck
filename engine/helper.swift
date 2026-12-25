// Helper of the engine: draws texts and symbols, watches microphone, camera, sound output and the app in front,
// and presses the keys for dictation. Reads commands from stdin, answers on stdout, quits when stdin closes.
import Foundation
import CoreAudio
import CoreGraphics
import AppKit
import SwiftUI
import ApplicationServices
import CoreImage
import CoreMediaIO

setvbuf(stdout, nil, _IOLBF, 0)

// ---------- generic key renderer (wallpaper slice + SF Symbols + SF Pro) ----------
var imgCache: [String: NSImage] = [:]
func cachedImage(_ path: String) -> NSImage? {
    if let i = imgCache[path] { return i }
    guard let i = NSImage(contentsOfFile: path) else { return nil }
    if imgCache.count > 90 { imgCache.removeAll() }
    imgCache[path] = i
    return i
}

var grayCache: [String: NSImage] = [:]
func grayImage(_ path: String) -> NSImage? {
    if let i = grayCache[path] { return i }
    guard let src = cachedImage(path), let tiff = src.tiffRepresentation, let ci = CIImage(data: tiff) else { return nil }
    let g = ci.applyingFilter("CIColorControls", parameters: ["inputSaturation": 0.0, "inputBrightness": -0.05])
    let out = NSImage(size: src.size); out.addRepresentation(NSCIImageRep(ciImage: g))
    if grayCache.count > 10 { grayCache.removeAll() }
    grayCache[path] = out
    return out
}
// Claude's own mark, taken from the installed app's resources (tray / menu bar template image)
var claudeMarkCache: NSImage?? = nil
func claudeMark() -> NSImage? {
    if let c = claudeMarkCache { return c }
    let dir = "/Applications/Claude.app/Contents/Resources"
    let files = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
    let pngs = files.filter { $0.lowercased().hasSuffix(".png") }
    func score(_ n: String) -> Int {
        let l = n.lowercased()
        var s = 0
        if l.contains("tray") { s += 10 }
        if l.contains("template") { s += 5 }
        if l.contains("menubar") || l.contains("menu-bar") { s += 8 }
        if l.contains("dark") { s -= 2 }
        if l.contains("@3x") { s += 3 } else if l.contains("@2x") { s += 2 }
        return s
    }
    let best = pngs.filter { score($0) >= 10 || $0.lowercased().contains("menubar") }.max { score($0) < score($1) }
    let img = best.flatMap { NSImage(contentsOfFile: dir + "/" + $0) }
    claudeMarkCache = .some(img)
    return img
}

// album colours: blurred copy for the ambient glow, and a lifted average colour for accents
var glowCache: [String: NSImage] = [:]
func glowImage(_ path: String) -> NSImage? {
    if let i = glowCache[path] { return i }
    guard let src = cachedImage(path), let tiff = src.tiffRepresentation, let ci = CIImage(data: tiff) else { return nil }
    let g = ci.clampedToExtent().applyingGaussianBlur(sigma: ci.extent.width * 0.09)
        .applyingFilter("CIColorControls", parameters: ["inputSaturation": 1.5, "inputBrightness": 0.05])
        .cropped(to: ci.extent)
    let out = NSImage(size: src.size); out.addRepresentation(NSCIImageRep(ciImage: g))
    if glowCache.count > 10 { glowCache.removeAll() }
    glowCache[path] = out
    return out
}
var accentCache: [String: NSColor] = [:]
func accentColor(_ path: String) -> NSColor {
    if let c = accentCache[path] { return c }
    var col = NSColor.white
    if let src = cachedImage(path), let tiff = src.tiffRepresentation, let ci = CIImage(data: tiff) {
        let avg = ci.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: ci.extent)])
        var px = [UInt8](repeating: 0, count: 4)
        CIContext().render(avg, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        let c = NSColor(srgbRed: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1)
        var h: CGFloat = 0, sat: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.usingColorSpace(.sRGB)?.getHue(&h, saturation: &sat, brightness: &b, alpha: &a)
        // lift it so it reads on the dark bar: vivid but not neon; greys stay soft white
        col = sat < 0.12 ? NSColor(white: 0.9, alpha: 1) : NSColor(hue: h, saturation: min(1, max(0.55, sat * 1.4)), brightness: max(0.85, b), alpha: 1)
    }
    accentCache[path] = col
    return col
}
var frostCache: [String: NSImage] = [:]
func cachedFrosted(_ path: String) -> NSImage? {
    if let i = frostCache[path] { return i }
    guard let src = cachedImage(path), let tiff = src.tiffRepresentation, let ci = CIImage(data: tiff) else { return nil }
    let blur = ci.clampedToExtent().applyingGaussianBlur(sigma: 5)
        .applyingFilter("CIColorControls", parameters: ["inputBrightness": 0.06, "inputSaturation": 1.25])
        .cropped(to: ci.extent)
    let rep = NSCIImageRep(ciImage: blur)
    let out = NSImage(size: src.size)
    out.addRepresentation(rep)
    frostCache[path] = out
    return out
}
func hexColor(_ any: Any?) -> NSColor {
    guard var h = any as? String else { return .white }
    if h.hasPrefix("#") { h.removeFirst() }
    if h.count == 6 { h += "ff" }
    let v = UInt64(h, radix: 16) ?? 0xffffffff
    return NSColor(srgbRed: CGFloat((v >> 24) & 255) / 255, green: CGFloat((v >> 16) & 255) / 255,
                   blue: CGFloat((v >> 8) & 255) / 255, alpha: CGFloat(v & 255) / 255)
}
func num(_ d: [String: Any], _ k: String, _ def: CGFloat = 0) -> CGFloat {
    if let n = d[k] as? NSNumber { return CGFloat(truncating: n) }
    return def
}
func weightOf(_ s: Any?) -> NSFont.Weight {
    switch s as? String ?? "" {
    case "bold": return .bold
    case "semibold": return .semibold
    case "medium": return .medium
    case "heavy": return .heavy
    case "light": return .light
    default: return .regular
    }
}
// Apple-style continuous ("squircle") corners; capsules (radius = half the height) stay circular like Apple's
func smoothRect(_ r: NSRect, _ radius: CGFloat) -> NSBezierPath {
    let rad = min(radius, min(r.width, r.height) / 2)
    if rad <= 0.5 || rad * 2 >= min(r.width, r.height) - 0.5 { return NSBezierPath(roundedRect: r, xRadius: rad, yRadius: rad) }
    let k = min(rad * 1.28, min(r.width, r.height) / 2)    // corner region a bit larger than the radius, as in iOS
    let n: CGFloat = 4.2                                   // superellipse exponent: smooth curvature into the straight edge
    let path = NSBezierPath()
    func corner(_ cx: CGFloat, _ cy: CGFloat, _ sx: CGFloat, _ sy: CGFloat, _ from: CGFloat, _ to: CGFloat) {
        let steps = 14
        for i in 0...steps {
            let t = from + (to - from) * CGFloat(i) / CGFloat(steps)
            let ct = cos(t), st = sin(t)
            let x = pow(abs(ct), 2 / n) * (ct < 0 ? -1 : 1), y = pow(abs(st), 2 / n) * (st < 0 ? -1 : 1)
            let p = NSPoint(x: cx + sx * x * k, y: cy + sy * y * k)
            if path.isEmpty { path.move(to: p) } else { path.line(to: p) }
        }
    }
    // corner centres sit k inside each corner; trace clockwise in drawing coordinates
    corner(r.maxX - k, r.minY + k, 1, -1, 0, .pi / 2)        // right edge -> minY edge
    corner(r.minX + k, r.minY + k, -1, -1, .pi / 2, 0)       // minY edge -> left edge
    corner(r.minX + k, r.maxY - k, -1, 1, 0, .pi / 2)        // left edge -> maxY edge
    corner(r.maxX - k, r.maxY - k, 1, 1, .pi / 2, 0)         // maxY edge -> right edge
    path.close()
    return path
}

/// the glass of a key has the outline of Apple's app icons: continuous corners of 0.26 of its side, like GlassLook.round in the app
func appleRect(_ r: NSRect, _ radius: CGFloat? = nil) -> NSBezierPath { NSBezierPath(cgPath: Path(roundedRect: r, cornerRadius: max(0, radius ?? min(r.width, r.height) * 0.26), style: .continuous).cgPath) }

// layers use top-left coordinates
// Liquid Deck asks for keys in the Neo's own 96 pixels: shapes drawn at that size are sharper than a shrunk 144 px picture
let KEY_PX = Int(ProcessInfo.processInfo.environment["NEO_PX"] ?? "") ?? 144
func renderSpec(_ json: String, _ W: Int, _ H: Int, px: Int? = nil, clear: Bool = false) -> Data? {
    let PX = px ?? (W == 144 && H == 144 ? KEY_PX : W), k = CGFloat(PX) / CGFloat(W), PH = PX == W ? H : Int((CGFloat(H) * k).rounded())
    guard let data = json.data(using: .utf8),
          let layers = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: PX, pixelsHigh: PH, bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let base = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    rep.size = NSSize(width: PX, height: PH)
    let cg = base.cgContext
    cg.translateBy(x: 0, y: CGFloat(PH)); cg.scaleBy(x: k, y: -k)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
    if k != 1 { NSGraphicsContext.current?.imageInterpolation = .high }
    if !clear { NSColor.black.setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill() }
    for L in layers {
        let t = L["t"] as? String ?? ""
        let c = hexColor(L["c"])
        // faint icon shadow (like the iOS home screen): keeps white icons crisp on bright parts of the wallpaper
        let shadowed = L["sd"] as? Bool == true
        if shadowed {
            NSGraphicsContext.saveGraphicsState()
            let sh = NSShadow()
            sh.shadowColor = NSColor(white: 0, alpha: 0.45)
            sh.shadowBlurRadius = 5 * k                       // shadows ignore the drawing scale
            sh.shadowOffset = NSSize(width: 0, height: -2 * k)
            sh.set()
        }
        defer { if shadowed { NSGraphicsContext.restoreGraphicsState() } }
        switch t {
        case "px":        // a picture of n x n big square pixels, cut to the shape of the glass if it says where that is (cx, cy, cw, ch, cr)
            guard let s = L["d"] as? String, let d = Data(base64Encoded: s), let n = L["n"] as? Int, d.count == n * n * 4, let p = CGDataProvider(data: d as CFData),
                  let im = CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: p, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { continue }
            NSGraphicsContext.saveGraphicsState()
            if num(L, "cw") > 0 { smoothRect(NSRect(x: num(L, "cx"), y: num(L, "cy"), width: num(L, "cw"), height: num(L, "ch")), num(L, "cr")).addClip() }
            NSGraphicsContext.current?.imageInterpolation = .none
            NSImage(cgImage: im, size: NSSize(width: n, height: n)).draw(in: NSRect(x: num(L, "x"), y: num(L, "y"), width: num(L, "w"), height: num(L, "h")), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.none.rawValue])
            NSGraphicsContext.restoreGraphicsState()
        case "bg", "img":
            guard let p = L["p"] as? String, let im = cachedImage(p) else { continue }
            let r = t == "bg" ? NSRect(x: 0, y: 0, width: W, height: H)
                              : NSRect(x: num(L, "x"), y: num(L, "y"), width: num(L, "w"), height: num(L, "h"))
            let rad = num(L, "r")
            if L["sh"] as? Bool == true {
                NSGraphicsContext.saveGraphicsState()
                let sh = NSShadow(); sh.shadowColor = NSColor(white: 0, alpha: 0.6)
                sh.shadowBlurRadius = 10 * k; sh.shadowOffset = NSSize(width: 0, height: -4 * k)   // downward in flipped space
                sh.set()
                NSColor.black.setFill()
                smoothRect(r, rad).fill()
                NSGraphicsContext.restoreGraphicsState()
            }
            NSGraphicsContext.saveGraphicsState()
            if rad > 0 { smoothRect(r, rad).addClip() }
            let src = (L["gray"] as? Bool == true) ? (grayImage(p) ?? im) : im
            src.draw(in: r, from: .zero, operation: .sourceOver, fraction: L["op"] != nil ? num(L, "op") : 1, respectFlipped: true, hints: nil)
            let dim = num(L, "dim")
            if dim > 0 { NSColor(white: 0, alpha: dim).setFill(); r.fill(using: .sourceOver) }
            NSGraphicsContext.restoreGraphicsState()
            if L["hl"] as? Bool == true {      // faint hairline around artwork, like Apple Music
                let hp = smoothRect(r.insetBy(dx: 0.5, dy: 0.5), max(0, rad - 0.5))
                hp.lineWidth = 1; NSColor(white: 1, alpha: 0.14).setStroke(); hp.stroke()
            }
        case "sweep":
            // diagonal light sweep across the whole deck; (ox, oy, sc) map this image into deck coordinates
            let ox = num(L, "ox"), oy = num(L, "oy"), sc = num(L, "sc", 1), bw = num(L, "bw", 90), pos = num(L, "p")
            let c0 = ox + 0.5 * oy - pos
            let t0 = (-bw - c0) / (1.25 * sc), t1 = (bw - c0) / (1.25 * sc)
            let al = num(L, "a", 0.16)
            let cols = [NSColor(white: 1, alpha: 0).cgColor, NSColor(white: 1, alpha: al).cgColor, NSColor(white: 1, alpha: 0).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: cols, locations: [0, 0.5, 1]) {
                cg.saveGState(); cg.setBlendMode(.screen)
                cg.drawLinearGradient(g, start: CGPoint(x: t0, y: t0 * 0.5), end: CGPoint(x: t1, y: t1 * 0.5), options: [])
                cg.restoreGState()
            }
        case "amb":
            // ambient light over the whole deck: coloured glow (music / dictation) or a dim veil (focus)
            let ox = num(L, "ox"), oy = num(L, "oy"), sc = num(L, "sc", 1)
            let dim = num(L, "dim")
            if dim > 0 { NSColor(white: 0, alpha: dim).setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill(using: .sourceOver); continue }
            let col = (L["ac"] as? String).map { accentColor($0) } ?? c
            let al = num(L, "a", 0.12)
            let center = CGPoint(x: (num(L, "cx", 363) - ox) / sc, y: (num(L, "cy", 239) - oy) / sc)
            let R = num(L, "R", 560) / sc
            let cols = [col.withAlphaComponent(al).cgColor, col.withAlphaComponent(al * 0.45).cgColor, col.withAlphaComponent(0).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: cols, locations: [0, 0.5, 1]) {
                cg.saveGState(); cg.setBlendMode(.screen)
                cg.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: R, options: [.drawsAfterEndLocation])
                cg.restoreGState()
            }
        case "push":
            // group: scale around (cx, cy), shift by dx, fade with alpha (one transparency layer, so overlaps stay clean)
            NSGraphicsContext.saveGraphicsState()
            let cx = num(L, "cx"), cy = num(L, "cy")
            cg.translateBy(x: cx + num(L, "dx"), y: cy + num(L, "dy"))
            cg.scaleBy(x: num(L, "sx", 1), y: num(L, "sy", 1))
            cg.translateBy(x: -cx, y: -cy)
            cg.setAlpha(max(0, min(1, num(L, "a", 1))))
            cg.beginTransparencyLayer(auxiliaryInfo: nil)
        case "pop":
            cg.endTransparencyLayer()
            NSGraphicsContext.restoreGraphicsState()
        case "tile":
            // Liquid Glass key that can swell: the calculated glass (256 of 288 px) floats at any size over the plain wallpaper.
            // bg wallpaper, p glass, l glass lit, s size, lit 0...1, glow 0...1 (light from the middle), q 0...1 (how far it is lifted), op
            guard let p = L["p"] as? String, let im = cachedImage(p) else { continue }
            let op = L["op"] != nil ? num(L, "op") : 1
            if op < 1 { NSGraphicsContext.saveGraphicsState(); cg.setAlpha(op); cg.beginTransparencyLayer(auxiliaryInfo: nil) }
            let whole = NSRect(x: 0, y: 0, width: W, height: H)
            if let b = L["bg"] as? String, let w = cachedImage(b) { w.draw(in: whole, from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil) }
            let s = num(L, "s", 128), r = NSRect(x: (CGFloat(W) - s) / 2, y: (CGFloat(H) - s) / 2, width: s, height: s)
            let shape = appleRect(r), q = max(0, min(1, num(L, "q")))
            if q > 0.02 {
                NSGraphicsContext.saveGraphicsState()
                let sh = NSShadow(); sh.shadowColor = NSColor(white: 0, alpha: 0.45 * q)
                sh.shadowBlurRadius = 9 * q * k; sh.shadowOffset = NSSize(width: 0, height: -2.5 * q * k)
                sh.set(); NSColor.black.setFill(); appleRect(r.insetBy(dx: 1, dy: 1)).fill()
                NSGraphicsContext.restoreGraphicsState()
            }
            NSGraphicsContext.saveGraphicsState()
            shape.addClip()
            func glass(_ i: NSImage, _ a: CGFloat) {
                let e = i.size.width * 16 / 288
                i.draw(in: r, from: NSRect(x: e, y: e, width: i.size.width - 2 * e, height: i.size.height - 2 * e), operation: .sourceOver, fraction: a,
                       respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
            }
            glass(im, 1)
            let lit = max(0, min(1, num(L, "lit")))
            if lit > 0, let lp = L["l"] as? String, let li = cachedImage(lp) { glass(li, lit) }
            if L["tn"] != nil {
                // coloured glass: the tint lies inside it, light comes from above, the bright rim stays on top
                let tn = hexColor(L["tn"])
                tn.withAlphaComponent(0.84).setFill(); r.fill(using: .sourceOver)
                NSGradient(colors: [NSColor(white: 1, alpha: 0.16), NSColor(white: 1, alpha: 0)])?.draw(in: r, angle: 90)
                let hw = s * 2 / 256, ring = appleRect(r)
                ring.append(appleRect(r.insetBy(dx: hw, dy: hw), s * 0.26 - hw)); ring.windingRule = .evenOdd
                NSGradient(colorsAndLocations: (NSColor(white: 1, alpha: 0.62), 0), (NSColor(white: 1, alpha: 0.22), 0.5), (NSColor(white: 1, alpha: 0.5), 1))?.draw(in: ring, angle: 45)
            }
            let gl = max(0, min(1, num(L, "glow")))
            if gl > 0, let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [CGColor(gray: 1, alpha: 0.20 * gl), CGColor(gray: 1, alpha: 0.04 * gl)] as CFArray, locations: [0, 1]) {
                cg.setBlendMode(.screen)
                let c = CGPoint(x: CGFloat(W) / 2, y: CGFloat(H) / 2)
                cg.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: s * 0.62, options: .drawsAfterEndLocation)
            }
            NSGraphicsContext.restoreGraphicsState()
            if op < 1 { cg.endTransparencyLayer(); NSGraphicsContext.restoreGraphicsState() }
        case "pill":
            // volume pill that can swell and stretch freely: the calculated full-size glass (176 x 580 in a 288 x 676 canvas over both keys
            // and the gap) is drawn at any size over the plain wallpaper. w, h, cy in canvas points, glow and q as for "tile"
            guard let p = L["p"] as? String, let fr = cachedImage(p)?.representations.first else { continue }
            if let b = L["bg"] as? String, let w = cachedImage(b) { w.draw(in: NSRect(x: 0, y: 0, width: W, height: H), from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil) }
            let u = CGFloat(W) / 288, w = num(L, "w", 176) * u, h = num(L, "h", 580) * u
            let r = NSRect(x: (CGFloat(W) - w) / 2, y: (num(L, "cy", 338) - (L["top"] as? Bool == true ? 0 : 388)) * u - h / 2, width: w, height: h)
            let cap = NSBezierPath(roundedRect: r, xRadius: w / 2, yRadius: w / 2), q = max(0, min(1, num(L, "q")))
            if q > 0.02 {
                NSGraphicsContext.saveGraphicsState()
                let sh = NSShadow(); sh.shadowColor = NSColor(white: 0, alpha: 0.45 * q)
                sh.shadowBlurRadius = 9 * q * k; sh.shadowOffset = NSSize(width: 0, height: -2.5 * q * k)
                sh.set(); NSColor.black.setFill(); NSBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), xRadius: w / 2 - 1, yRadius: w / 2 - 1).fill()
                NSGraphicsContext.restoreGraphicsState()
            }
            NSGraphicsContext.saveGraphicsState()
            cap.addClip()
            let im = NSImage(size: NSSize(width: 288, height: 676)); im.addRepresentation(fr); fr.size = im.size
            im.draw(in: r, from: NSRect(x: 56, y: 48, width: 176, height: 580), operation: .sourceOver, fraction: 1, respectFlipped: true,
                    hints: [.interpolation: NSImageInterpolation.high.rawValue])
            if L["lv"] != nil {        // calculated glass comes empty: fill it up to the level
                let lh = h * max(0, min(1, num(L, "lv")))
                (L["fc"] != nil ? hexColor(L["fc"]) : NSColor(white: 0.973, alpha: 1)).setFill()
                NSRect(x: r.minX, y: r.maxY - lh, width: w, height: lh).fill()
            }
            let gl = max(0, min(1, num(L, "glow")))
            if gl > 0 { cg.setBlendMode(.screen); NSColor(white: 1, alpha: 0.14 * gl).setFill(); r.fill(using: .screen) }
            NSGraphicsContext.restoreGraphicsState()
        case "artglow":
            // soft glow in the album's colours, clipped to the glass tile
            guard let p = L["p"] as? String, let g = glowImage(p) else { continue }
            NSGraphicsContext.saveGraphicsState()
            let clip = NSRect(x: num(L, "cx", 8), y: num(L, "cy", 8), width: num(L, "cw", 128), height: num(L, "ch", 128))
            appleRect(clip, num(L, "cr", 33)).addClip()
            let r = NSRect(x: num(L, "x"), y: num(L, "y"), width: num(L, "w"), height: num(L, "h"))
            g.draw(in: r, from: .zero, operation: .screen, fraction: num(L, "a", 0.45), respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
        case "rr":
            let r = NSRect(x: num(L, "x"), y: num(L, "y"), width: num(L, "w"), height: num(L, "h"))
            let path = smoothRect(r, num(L, "r"))
            if let ap = L["ac"] as? String { accentColor(ap).setFill(); path.fill() }
            else if L["c"] != nil { c.setFill(); path.fill() }
            if L["sc"] != nil { hexColor(L["sc"]).setStroke(); path.lineWidth = num(L, "sw", 1); path.stroke() }
        case "circ":
            let r = num(L, "r")
            let path = NSBezierPath(ovalIn: NSRect(x: num(L, "x") - r, y: num(L, "y") - r, width: 2 * r, height: 2 * r))
            if L["c"] != nil { c.setFill(); path.fill() }
            if L["sc"] != nil { hexColor(L["sc"]).setStroke(); path.lineWidth = num(L, "sw", 1); path.stroke() }
        case "glow":
            let r = num(L, "r"), cx = num(L, "x"), cy = num(L, "y")
            let a0 = c.alphaComponent
            let stops: [CGFloat] = [0, 0.2, 0.4, 0.6, 0.8, 1]
            let cols = stops.map { t -> NSColor in
                let f = pow(1 - t, 2.2)                     // eased falloff, no visible edge
                return c.withAlphaComponent(a0 * f)
            }
            if let g = NSGradient(colors: cols, atLocations: stops, colorSpace: .sRGB) {
                let box = NSRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r)
                NSGraphicsContext.saveGraphicsState(); cut(L, box)
                g.draw(in: NSBezierPath(ovalIn: box), relativeCenterPosition: .zero)
                NSGraphicsContext.restoreGraphicsState()
            }
        case "ring":
            let cx = num(L, "x"), cy = num(L, "y"), r = num(L, "r"), lw = num(L, "lw", 8), f = num(L, "f")
            if L["tc"] != nil {
                let tr = NSBezierPath(ovalIn: NSRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r))
                tr.lineWidth = lw; hexColor(L["tc"]).setStroke(); tr.stroke()
            }
            if f > 0.001 {
                let arc = NSBezierPath()
                // flipped space: angles run clockwise, start at 12 o'clock
                arc.appendArc(withCenter: NSPoint(x: cx, y: cy), radius: r, startAngle: -90, endAngle: -90 + 360 * min(1, f), clockwise: false)
                arc.lineWidth = lw; arc.lineCapStyle = .round; c.setStroke(); arc.stroke()
            }
        case "sym":
            guard let name = L["n"] as? String else { continue }
            let pt = num(L, "s", 40)
            var cfg = NSImage.SymbolConfiguration(pointSize: pt, weight: weightOf(L["w"]))
            switch L["m"] as? String ?? "" {
            case "multi": cfg = cfg.applying(NSImage.SymbolConfiguration.preferringMulticolor())
            case "pal":
                let cols = ((L["pal"] as? [Any]) ?? []).map { hexColor($0) }
                cfg = cfg.applying(NSImage.SymbolConfiguration(paletteColors: cols.isEmpty ? [c] : cols))
            case "hier": cfg = cfg.applying(NSImage.SymbolConfiguration(hierarchicalColor: c))
            default: cfg = cfg.applying(NSImage.SymbolConfiguration(paletteColors: [c]))
            }
            guard let base0 = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { continue }
            let im: NSImage?
            if let v = L["v"] as? NSNumber, #available(macOS 13.0, *) { im = NSImage(systemSymbolName: name, variableValue: v.doubleValue, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) }
            else { im = base0.withSymbolConfiguration(cfg) }
            guard let img = im else { continue }
            let sz = img.size, box = NSRect(x: num(L, "x") - sz.width / 2, y: num(L, "y") - sz.height / 2, width: sz.width, height: sz.height)
            NSGraphicsContext.saveGraphicsState(); cut(L, box)
            img.draw(in: box, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
        case "text":
            let str = L["s"] as? String ?? ""
            let size = num(L, "z", 16)
            var font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weightOf(L["w"]))
            if L["rd"] as? Bool == true, let d = font.fontDescriptor.withDesign(.rounded), let f2 = NSFont(descriptor: d, size: size) { font = f2 }
            var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: c]
            if let k = L["k"] as? NSNumber { attrs[.kern] = CGFloat(truncating: k) }
            var a = NSAttributedString(string: str, attributes: attrs)
            let mw = num(L, "mw")
            if let mq = L["mq"] as? NSNumber, mw > 0, a.size().width > mw {
                // marquee (Apple Music style): pause, scroll to the end, loop with a gap; soft faded edges
                let tw = a.size().width, gap: CGFloat = 28, speed: CGFloat = 26, pause: CGFloat = 1.6
                let cycle = pause + (tw + gap) / speed
                let tc = CGFloat(truncating: mq).truncatingRemainder(dividingBy: cycle)
                let off = tc < pause ? 0 : (tc - pause) * speed
                let x0 = num(L, "x"), cy = num(L, "y")
                let capMid = font.ascender - font.capHeight / 2
                let box = NSRect(x: x0, y: cy - size, width: mw, height: size * 2)
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(rect: box).addClip()
                cg.beginTransparencyLayer(auxiliaryInfo: nil)
                a.draw(at: NSPoint(x: x0 - off, y: cy - capMid))
                a.draw(at: NSPoint(x: x0 - off + tw + gap, y: cy - capMid))
                // fade the edges out
                NSGraphicsContext.current?.compositingOperation = .destinationOut
                let fade: CGFloat = 10
                if off > 0, let g = NSGradient(colors: [NSColor.black, NSColor.black.withAlphaComponent(0)]) {
                    g.draw(in: NSRect(x: x0, y: box.minY, width: fade, height: box.height), angle: 0)
                }
                if let g = NSGradient(colors: [NSColor.black.withAlphaComponent(0), NSColor.black]) {
                    g.draw(in: NSRect(x: x0 + mw - fade, y: box.minY, width: fade, height: box.height), angle: 0)
                }
                cg.endTransparencyLayer()
                NSGraphicsContext.restoreGraphicsState()
                continue
            }
            if mw > 0 && a.size().width > mw {
                var t = str
                while !t.isEmpty && NSAttributedString(string: t + "…", attributes: attrs).size().width > mw { t.removeLast() }
                a = NSAttributedString(string: t.trimmingCharacters(in: .whitespaces) + "…", attributes: attrs)
            }
            let sz = a.size()
            let al = L["a"] as? String ?? "c"
            let x = num(L, "x"), cy = num(L, "y")
            let ox = al == "l" ? x : al == "r" ? x - sz.width : x - sz.width / 2
            // y = visual centre of cap height
            let capMid = font.ascender - font.capHeight / 2
            a.draw(at: NSPoint(x: ox, y: cy - capMid))
        case "claude":
            // the real Claude mark from the installed app (menu bar template icon), tinted;
            // falls back to the app icon itself
            let sz = num(L, "s", 64), cx = num(L, "x"), cy = num(L, "y")
            if let mark = claudeMark() {
                let tinted = NSImage(size: NSSize(width: sz, height: sz), flipped: false) { rect in
                    mark.draw(in: rect)
                    c.set()
                    rect.fill(using: .sourceAtop)
                    return true
                }
                var out: NSImage = tinted
                let bold = num(L, "bold")
                if bold > 0, let td = tinted.tiffRepresentation, let ci = CIImage(data: td) {
                    // thicken the strokes to the weight of the semibold SF Symbols (grow the shape by `bold` px)
                    let k = ci.extent.width / sz
                    let grown = ci.clampedToExtent().applyingFilter("CIMorphologyMaximum", parameters: [kCIInputRadiusKey: bold * k])
                        .cropped(to: ci.extent)
                    let rep = NSCIImageRep(ciImage: grown)
                    let im = NSImage(size: NSSize(width: sz, height: sz)); im.addRepresentation(rep)
                    out = im
                }
                out.draw(in: NSRect(x: cx - sz / 2, y: cy - sz / 2, width: sz, height: sz), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            } else {
                let icon = NSWorkspace.shared.icon(forFile: "/Applications/Claude.app")
                let isz = sz * 1.25
                icon.draw(in: NSRect(x: cx - isz / 2, y: cy - isz / 2, width: isz, height: isz), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
        case "path":
            // simple Claude spark: n rays from centre
            let cx = num(L, "x"), cy = num(L, "y"), r0 = num(L, "r0", 8), lw = num(L, "lw", 9)
            let rays = (L["rays"] as? [NSNumber])?.map { CGFloat(truncating: $0) } ?? []
            let n = max(1, rays.count)
            c.setStroke()
            for (i, len) in rays.enumerated() {
                let ang = CGFloat(i) / CGFloat(n) * 2 * .pi + num(L, "rot")
                let p = NSBezierPath()
                p.move(to: NSPoint(x: cx + r0 * cos(ang), y: cy + r0 * sin(ang)))
                p.line(to: NSPoint(x: cx + len * cos(ang), y: cy + len * sin(ang)))
                p.lineWidth = lw; p.lineCapStyle = .round; p.stroke()
            }
        default: break
        }
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}



/// only a part of a layer is drawn: the corners x, y from 0 to 1, from its top left
func cut(_ L: [String: Any], _ box: NSRect) {
    guard let q = (L["cut"] as? [NSNumber])?.map({ CGFloat(truncating: $0) }), q.count >= 6 else { return }
    let p = NSBezierPath()
    for i in stride(from: 0, to: q.count - 1, by: 2) { let c = NSPoint(x: box.minX + q[i] * box.width, y: box.minY + q[i + 1] * box.height); if i == 0 { p.move(to: c) } else { p.line(to: c) } }
    p.close(); p.addClip()
}

func defaultInputDevice() -> AudioObjectID {
    var id = AudioObjectID(0)
    var size = UInt32(MemoryLayout<AudioObjectID>.size)
    var addr = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultInputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)
    AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id)
    return id
}

func micInUse() -> Bool {
    let dev = defaultInputDevice()
    if dev == 0 { return false }
    var running = UInt32(0)
    var size = UInt32(MemoryLayout<UInt32>.size)
    var addr = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)
    let err = AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &running)
    return err == noErr && running != 0
}

// the hotkey of Claude's voice input, recorded in Liquid Deck: key code and NSEvent modifier flags
func pressShortcut(_ key: CGKeyCode, _ mods: UInt) {
    let src = CGEventSource(stateID: .hidSystemState)
    let m = NSEvent.ModifierFlags(rawValue: mods)
    var flags: CGEventFlags = []
    if m.contains(.command) { flags.insert(.maskCommand) }
    if m.contains(.option) { flags.insert(.maskAlternate) }
    if m.contains(.control) { flags.insert(.maskControl) }
    if m.contains(.shift) { flags.insert(.maskShift) }
    if m.contains(.function) { flags.insert(.maskSecondaryFn) }
    if let down = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: true),
       let up = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: false) {
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
}

// Claude's Quick Write listens as long as a key is held, by default the one on the right marked with command. Only modifier keys: they type nothing.
// The lower bits tell left from right, as a real keyboard does
let holdable: [CGKeyCode: UInt64] = [54: CGEventFlags.maskCommand.rawValue | 0x10, 61: CGEventFlags.maskAlternate.rawValue | 0x40, 62: CGEventFlags.maskControl.rawValue | 0x2000,
                                     60: CGEventFlags.maskShift.rawValue | 0x04, 63: CGEventFlags.maskSecondaryFn.rawValue]
var heldKeys: [CGKeyCode] = [], heldSince = 0
func holdKeys(_ keys: [CGKeyCode]) {
    letGoKeys(); heldSince += 1; let n = heldSince
    for k in keys where holdable[k] != nil { heldKeys.append(k); postHeld(k, true) }
    // Claude stops by itself after two minutes. A key must never stay down because something went wrong
    DispatchQueue.main.asyncAfter(deadline: .now() + 125) { if heldSince == n { letGoKeys() } }
}
func letGoKeys() { while let k = heldKeys.popLast() { postHeld(k, false) } }
private func postHeld(_ k: CGKeyCode, _ down: Bool) {
    guard let e = CGEvent(keyboardEventSource: CGEventSource(stateID: .hidSystemState), virtualKey: k, keyDown: down) else { return }
    e.flags = CGEventFlags(rawValue: heldKeys.reduce(0x100) { $0 | holdable[$1]! }); e.post(tap: .cghidEventTap)
}

// Return key (virtual key 36), no modifiers
func pressReturn() {
    let src = CGEventSource(stateID: .hidSystemState)
    if let down = CGEvent(keyboardEventSource: src, virtualKey: 36, keyDown: true),
       let up = CGEvent(keyboardEventSource: src, virtualKey: 36, keyDown: false) {
        down.flags = []
        up.flags = []
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
}

// Bring Claude to the front if it is running (does not launch it).
func focusClaude() -> Bool {
    guard let app = NSRunningApplication.runningApplications(
        withBundleIdentifier: "com.anthropic.claudefordesktop").first,
          let url = app.bundleURL else { return false }
    if app.isActive { return false }
    let cfg = NSWorkspace.OpenConfiguration()
    cfg.activates = true
    NSWorkspace.shared.openApplication(at: url, configuration: cfg, completionHandler: nil)
    return true
}

// ---------- make sure Claude's message box is selected (never moves the mouse) ----------
func claudePid() -> pid_t? {
    NSRunningApplication.runningApplications(withBundleIdentifier: "com.anthropic.claudefordesktop").first?.processIdentifier
}

func axChildren(_ e: AXUIElement) -> [AXUIElement] {
    var v: CFTypeRef?
    guard AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &v) == .success,
          let arr = v as? [AXUIElement] else { return [] }
    return arr
}

func axRole(_ e: AXUIElement) -> String? {
    var v: CFTypeRef?
    guard AXUIElementCopyAttributeValue(e, kAXRoleAttribute as CFString, &v) == .success else { return nil }
    return v as? String
}

// ---------- Ask Anywhere: confirms the card in which Claude shows its text ----------
// Short new text Claude types itself. Otherwise a card appears, and its main button is Insert (or Copy where nothing can be typed). Only that button is
// pressed, by its name. Never Return: without the card it would send a message. In another language than English the card simply stays open
let cards = DispatchQueue(label: "cards")
var cardRun = 0          // only used on the queue above
/// the names of the buttons in Claude's card, nil without one
func card(_ pid: pid_t) -> [String: AXUIElement]? {
    let app = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(app, 1)
    func text(_ e: AXUIElement, _ k: String) -> String? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v as? String : nil }
    var v: CFTypeRef?
    guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &v) == .success, let all = v as? [AXUIElement] else { return nil }
    let w = all.filter { text($0, kAXSubroleAttribute) == kAXSystemDialogSubrole }
    if w.isEmpty { return nil }
    var found: [String: AXUIElement] = [:], left = 300
    func walk(_ e: AXUIElement, _ deep: Int) {
        left -= 1; if left < 0 || deep > 20 { return }
        if axRole(e) == kAXButtonRole { for k in [kAXDescriptionAttribute, kAXTitleAttribute] { if let n = text(e, k), !n.isEmpty { found[n] = e } } }
        axChildren(e).forEach { walk($0, deep + 1) }
    }
    w.forEach { walk($0, 0) }
    return found
}
func insertWhenReady(_ pid: pid_t) { cards.async { cardRun += 1; look(pid, cardRun, Date(), Date(), 0) } }
/// began: when the button was let go. seen: when a card was there last. ready: how often Insert was there in a row
private func look(_ pid: pid_t, _ run: Int, _ began: Date, _ seen: Date, _ ready: Int) {
    cards.asyncAfter(deadline: .now() + 0.15) {
        guard run == cardRun, -began.timeIntervalSinceNow < 60 else { return }
        let c = card(pid)
        if c == nil, -seen.timeIntervalSinceNow > 4 { return }          // typed by Claude itself, or closed by hand: a later card is not ours
        if let c {
            if c["Copy"] != nil { return }
            if let b = c["Insert"] ?? c["Replace"], c["Stop"] == nil {
                if ready > 0 { AXUIElementPerformAction(b, kAXPressAction as CFString); return }
                return look(pid, run, began, Date(), 1)
            }
        }
        look(pid, run, began, c == nil ? seen : Date(), 0)
    }
}

func axFrame(_ e: AXUIElement) -> CGRect? {
    var p: CFTypeRef?
    var s: CFTypeRef?
    guard AXUIElementCopyAttributeValue(e, kAXPositionAttribute as CFString, &p) == .success,
          AXUIElementCopyAttributeValue(e, kAXSizeAttribute as CFString, &s) == .success,
          let pv = p, let sv = s else { return nil }
    var pt = CGPoint.zero
    var sz = CGSize.zero
    AXValueGetValue(pv as! AXValue, .cgPoint, &pt)
    AXValueGetValue(sv as! AXValue, .cgSize, &sz)
    return CGRect(origin: pt, size: sz)
}

// the element that currently has keyboard focus in Claude
func focusedElement(_ app: AXUIElement) -> AXUIElement? {
    var f: CFTypeRef?
    guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &f) == .success,
          let fv = f else { return nil }
    return (fv as! AXUIElement)
}

// The message box is the lowest small text area in Claude's front window
// (a document editor is a much taller text area and is skipped).
func findComposer(_ app: AXUIElement) -> AXUIElement? {
    var w: CFTypeRef?
    guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &w) == .success,
          let wv = w else { return nil }
    var queue: [AXUIElement] = [wv as! AXUIElement]
    var i = 0
    var best: AXUIElement? = nil
    var bestY: CGFloat = -1
    while i < queue.count && i < 8000 {
        let e = queue[i]
        i += 1
        if axRole(e) == "AXTextArea", let fr = axFrame(e), fr.width > 100, fr.height > 10, fr.height < 320, fr.origin.y > bestY {
            bestY = fr.origin.y
            best = e
        }
        queue.append(contentsOf: axChildren(e))
    }
    return best
}

func ensureComposer(attempt: Int, then: @escaping () -> Void) {
    guard let pid = claudePid() else { then(); return }
    let app = AXUIElementCreateApplication(pid)
    // Electron apps only build their accessibility tree when asked
    AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    if let c = findComposer(app) {
        if let cur = focusedElement(app), CFEqual(cur, c) { then(); return } // already typing there: leave the text cursor alone
        AXUIElementSetAttributeValue(c, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { then() }
    } else if attempt < 2 {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { ensureComposer(attempt: attempt + 1, then: then) }
    } else {
        then()
    }
}

func axValue(_ e: AXUIElement) -> String {
    var v: CFTypeRef?
    guard AXUIElementCopyAttributeValue(e, kAXValueAttribute as CFString, &v) == .success else { return "" }
    return (v as? String) ?? ""
}

// Press Return as soon as the dictated text has landed in the message box and stopped changing.
// Reads only; never changes the selection or moves the mouse.
func sendWhenReady() {
    guard let pid = claudePid() else { pressReturn(); return }
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    guard let box = findComposer(app) else {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { pressReturn() }
        return
    }
    // state lives in a class so the timer closure can update it safely
    final class Watch { var lastVal = ""; var lastChange = Date(); var changed = false; let start = Date() }
    let w = Watch()
    w.lastVal = axValue(box)
    let t = Timer(timeInterval: 0.04, repeats: true) { timer in
        let v = axValue(box)
        let now = Date()
        if v != w.lastVal { w.lastVal = v; w.lastChange = now; w.changed = true }
        let stable = now.timeIntervalSince(w.lastChange) >= 0.15
        let elapsed = now.timeIntervalSince(w.start)
        let hasText = !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hasText && stable && (w.changed || elapsed >= 0.35) {
            timer.invalidate()
            pressReturn()
        } else if !w.changed && !hasText && elapsed >= 1.2 {
            // box can't be read (or stays empty): fall back to the old fixed wait
            timer.invalidate()
            pressReturn()
        } else if elapsed >= 3.0 {
            timer.invalidate()
            pressReturn()
        }
    }
    RunLoop.main.add(t, forMode: .default)
}

func inputPIDs() -> [pid_t]? {
    var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                          mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else { return nil }
    var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return nil }
    var out: [pid_t] = []
    for id in ids {
        var running: UInt32 = 0
        var s = UInt32(MemoryLayout<UInt32>.size)
        var a = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyIsRunningInput,
                                           mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &s, &running) == noErr, running != 0 else { continue }
        // only count processes recording from the default microphone (not virtual or other input devices)
        let dev = defaultInputDevice()
        var da = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyDevices,
                                            mScope: kAudioObjectPropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
        var dsize: UInt32 = 0
        if dev != 0, AudioObjectGetPropertyDataSize(id, &da, 0, nil, &dsize) == noErr, dsize > 0 {
            var devs = [AudioObjectID](repeating: 0, count: Int(dsize) / MemoryLayout<AudioObjectID>.size)
            if AudioObjectGetPropertyData(id, &da, 0, nil, &dsize, &devs) == noErr, !devs.contains(dev) { continue }
        }
        var pid: pid_t = 0
        s = UInt32(MemoryLayout<pid_t>.size)
        a.mSelector = kAudioProcessPropertyPID
        if AudioObjectGetPropertyData(id, &a, 0, nil, &s, &pid) == noErr { out.append(pid) }
    }
    return out
}
var excludePID: pid_t = 0
var lastPidSig = "-"     // the level meter's own process: never counts as "someone is dictating"

// report the frontmost app, so the Infobar can show Claude's limits while Claude is in front
func reportFront(_ app: NSRunningApplication?) {
    print("FRONT \(app?.bundleIdentifier ?? "")\t\(app?.localizedName ?? "")")
}
reportFront(NSWorkspace.shared.frontmostApplication)
NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { n in
    reportFront(n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
}

// privacy indicator: is any camera running, and which app (other than Claude dictation / mirrors) records the mic
func cameraInUse() -> Bool {
    var addr = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
                                         mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                         mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    var size: UInt32 = 0
    guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &addr, 0, nil, &size) == noErr, size > 0 else { return false }
    var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
    var used: UInt32 = 0
    guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &addr, 0, nil, size, &used, &ids) == noErr else { return false }
    for id in ids {
        var a = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                                          mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeWildcard),
                                          mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementWildcard))
        var running: UInt32 = 0
        var u: UInt32 = 0
        if CMIOObjectGetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &u, &running) == noErr, running != 0 { return true }
    }
    return false
}
let mirrorApps = ["Claude", "Droppy", "MediaRemoteUIService", "coreaudiod", "Stream Deck", "Liquid Deck", "miclevel", "Siri", "corespeechd", "Control Center", "ControlCenter"]
func micApp() -> String {
    guard let pids = inputPIDs() else { return "" }
    for pid in pids where pid != excludePID {
        var buf = [CChar](repeating: 0, count: 256)
        guard proc_name(pid, &buf, 256) > 0 else { continue }
        let n = String(cString: buf)
        if mirrorApps.contains(where: { n.hasPrefix($0) }) { continue }
        // prefer the app's display name
        if let app = NSRunningApplication(processIdentifier: pid), let ln = app.localizedName { return ln }
        if let app = NSWorkspace.shared.runningApplications.first(where: { $0.processIdentifier == pid }), let ln = app.localizedName { return ln }
        return n.replacingOccurrences(of: " Helper", with: "")
    }
    return ""
}
var lastPriv = ""
var privTick = 0

var last: Bool? = nil
// default output device: "name<TAB>transport" (transport: bt, builtin, usb, airplay, other)
var lastOut = ""
func outputDevice() -> String {
    var dev = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
    var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &dev) == noErr, dev != 0 else { return "" }
    var cf: Unmanaged<CFString>? = nil; size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    a.mSelector = kAudioObjectPropertyName
    var nm = ""
    if AudioObjectGetPropertyData(dev, &a, 0, nil, &size, &cf) == noErr, let c = cf?.takeRetainedValue() { nm = c as String }
    var tr = UInt32(0); size = UInt32(MemoryLayout<UInt32>.size)
    a.mSelector = kAudioDevicePropertyTransportType
    _ = AudioObjectGetPropertyData(dev, &a, 0, nil, &size, &tr)
    let t: String
    switch tr {
    case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: t = "bt"
    case kAudioDeviceTransportTypeBuiltIn: t = "builtin"
    case kAudioDeviceTransportTypeUSB: t = "usb"
    case kAudioDeviceTransportTypeAirPlay: t = "airplay"
    default: t = "other"
    }
    return nm.replacingOccurrences(of: "\t", with: " ") + "\t" + t
}
let timer = Timer(timeInterval: 0.1, repeats: true) { _ in
    var now = micInUse()
    if excludePID != 0, let pids = inputPIDs() {
        // while the meter runs, other apps (notch apps, system services) mirror the live mic and stay on it;
        // dictation is always Claude's, so only Claude's own processes count
        func name(_ pid: pid_t) -> String {
            var buf = [CChar](repeating: 0, count: 256)
            return proc_name(pid, &buf, 256) > 0 ? String(cString: buf) : ""
        }
        let others = pids.filter { $0 != excludePID }
        let claude = others.filter { name($0).hasPrefix("Claude") }
        now = !claude.isEmpty
        let sig = others.map(String.init).joined(separator: ",")
        if sig != lastPidSig {
            lastPidSig = sig
            // no names: which apps someone uses is nobody's business, also not in a log
            FileHandle.standardError.write("mic users besides the meter: \(others.count), Claude's: \(claude.count) -> listening: \(now)\n".data(using: .utf8)!)
        }
    }
    if now != last {
        last = now
        print(now ? "1" : "0")
    }
    privTick += 1
    if privTick % 10 == 0 {                 // once a second
        // somebody is using the Claude app (only when the last key or click was, never which one): its usage may have changed
        let idle = min(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown), CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown))
        if idle < 1.2, NSWorkspace.shared.frontmostApplication?.bundleIdentifier?.lowercased().contains("claude") == true { print("USED") }
        let p = "\(cameraInUse() ? 1 : 0)\t\(micApp())"
        if p != lastPriv { lastPriv = p; print("PRIV \(p)") }
        let o = outputDevice()
        if o != lastOut { lastOut = o; print("OUT \(o)") }
    }
}
RunLoop.main.add(timer, forMode: .default)

DispatchQueue.global().async {
    while let line = readLine() {
        if line.hasPrefix("exclude ") {
            // exclude <pid>: ignore this process when deciding whether the mic is in use (0 = none)
            let pid = pid_t(line.split(separator: " ").last.flatMap { Int32($0) } ?? 0)
            DispatchQueue.main.async {
                if pid != 0 && inputPIDs() == nil { print("EXCL no") }   // can't tell processes apart: don't run the meter
                else { excludePID = pid; print("EXCL ok") }
            }
        } else if line.hasPrefix("press ") {
            // press <key code> <modifiers>
            let p = line.split(separator: " ")
            guard p.count == 3, let key = CGKeyCode(p[1]), let mods = UInt(p[2]) else { continue }
            DispatchQueue.main.async {
                let switched = focusClaude()
                // let Claude come forward (it restores its own selection), then only
                // select the message box if nothing to type into is selected
                DispatchQueue.main.asyncAfter(deadline: .now() + (switched ? 0.2 : 0)) {
                    ensureComposer(attempt: 0) { pressShortcut(key, mods) }
                }
            }
        } else if line.hasPrefix("hold ") {
            // hold <key codes>: down until "letgo"
            let keys = line.dropFirst(5).split(separator: ",").compactMap { CGKeyCode($0) }
            cards.async { cardRun += 1 }          // a new request: the card of the last one is left alone
            DispatchQueue.main.async { holdKeys(keys) }
        } else if line == "insert" {
            if let pid = claudePid() { insertWhenReady(pid) }
        } else if line == "letgo" {
            DispatchQueue.main.async { letGoKeys() }
        } else if line.hasPrefix("mirror ") || line.hasPrefix("mirrorclear ") {
            // mirror <seq> <w> <h> <json>: the same picture at twice the size, for Liquid Deck's window
            let parts = line.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: false).map(String.init)
            if parts.count == 5 {
                let w = Int(parts[2]) ?? 144, h = Int(parts[3]) ?? 144
                DispatchQueue.main.async { if let png = renderSpec(parts[4], w, h, px: w * 2, clear: parts[0] == "mirrorclear") { print("IMG \(parts[1]) \(png.base64EncodedString())") } }
            }
        } else if line.hasPrefix("spec ") {
            // spec <seq> <w> <h> <json>
            let parts = line.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: false).map(String.init)
            if parts.count == 5 {
                let id = parts[1], w = Int(parts[2]) ?? 144, h = Int(parts[3]) ?? 144, js = parts[4]
                DispatchQueue.main.async { if let png = renderSpec(js, w, h) { print("IMG \(id) \(png.base64EncodedString())") } }
            }
        } else if line == "sendready" {
            DispatchQueue.main.async { sendWhenReady() }
        }
    }
    DispatchQueue.main.async { letGoKeys(); exit(0) } // parent closed stdin
}

// stopped by the engine: nothing stays down
signal(SIGTERM, SIG_IGN)
let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
term.setEventHandler { letGoKeys(); exit(0) }
term.resume()

RunLoop.main.run()
