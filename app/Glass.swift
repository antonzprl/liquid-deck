// Calculates the Liquid Glass pictures for a wallpaper: refraction like Apple's clear
// glass plus a fine hairline. The spare wheel: GlassRoom shows the live glass whenever macOS allows it.
import AppKit
import CoreImage

enum Glass {
    /// deck wallpaper in the engine's units: keys 144 px, gaps 50 px (35 % of a key), Infobar 232 x 50 drawn at twice the key scale
    static let key = 144, gap = 50
    static let ci = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
    static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

    struct Shape { var cx, cy, hw, hh, r: Double
        @inline(__always) func dist(_ x: Double, _ y: Double) -> Double {
            let qx = abs(x - cx) - (hw - r), qy = abs(y - cy) - (hh - r)
            return hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - r
        }
    }
    static func context(_ w: Int, _ h: Int) -> CGContext {
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.interpolationQuality = .high
        return c
    }
    static func scaled(_ im: CGImage, _ w: Int, _ h: Int) -> CGImage {
        let c = context(w, h); c.draw(im, in: CGRect(x: 0, y: 0, width: w, height: h)); return c.makeImage()!
    }
    static func refract(_ im: CGImage, _ sh: Shape, edge: Double, mag: Double, disp: Double = 0.12) -> CGImage {
        let W = im.width, H = im.height
        let inC = context(W, H); inC.draw(im, in: CGRect(x: 0, y: 0, width: W, height: H))
        let outC = context(W, H)
        let src = inC.data!.bindMemory(to: UInt8.self, capacity: W * H * 4), out = outC.data!.bindMemory(to: UInt8.self, capacity: W * H * 4)
        let bevel = edge * 1.7
        @inline(__always) func mirror(_ v: Double, _ n: Int) -> Double { let m = Double(n - 1); var v = abs(v); if v > m { v = 2 * m - v }; return min(max(v, 0), m) }
        @inline(__always) func sample(_ x: Double, _ y: Double, _ ch: Int) -> Double {
            let fx = mirror(x, W), fy = mirror(y, H), x0 = Int(fx), y0 = Int(fy), x1 = min(x0 + 1, W - 1), y1 = min(y0 + 1, H - 1)
            let ax = fx - Double(x0), ay = fy - Double(y0)
            let a = Double(src[(y0 * W + x0) * 4 + ch]), b = Double(src[(y0 * W + x1) * 4 + ch]), c = Double(src[(y1 * W + x0) * 4 + ch]), d = Double(src[(y1 * W + x1) * 4 + ch])
            return (a * (1 - ax) + b * ax) * (1 - ay) + (c * (1 - ax) + d * ax) * ay
        }
        DispatchQueue.concurrentPerform(iterations: H) { y in
            for x in 0..<W {
                let i = (y * W + x) * 4, px = Double(x) + 0.5, py = Double(y) + 0.5, dIn = -sh.dist(px, py)
                out[i + 3] = 255
                if dIn < -2 { for c in 0..<3 { out[i + c] = src[i + c] }; continue }
                let gx = sh.dist(px + 0.5, py) - sh.dist(px - 0.5, py), gy = sh.dist(px, py + 0.5) - sh.dist(px, py - 0.5), n = max(hypot(gx, gy), 0.0001)
                let k = pow(min(max(1 - dIn / bevel, 0), 1), 2.2) * edge
                let mx = sh.cx + (px - sh.cx) / (1 + mag), my = sh.cy + (py - sh.cy) / (1 + mag)
                for c in 0..<3 {
                    let f = c == 0 ? 1 + disp : c == 1 ? 1 : 1 - disp
                    out[i + c] = UInt8(max(0, min(255, sample(mx + gx / n * k * f - 0.5, my + gy / n * k * f - 0.5, c))).rounded())
                }
            }
        }
        return outC.makeImage()!
    }
    /// what lies under the glass, seen through it: refraction, a trace of softness, a little more colour, a breath of white, hairline on the rim
    /// im: wallpaper part, s: pixels per point, frame/radius in points (top-left origin)
    static func pane(_ im: CGImage, s: Double, frame f: CGRect, radius: Double, capsule: Bool, edge: Double, mag: Double, blur: Double, white: Double, light: [[Double]], hair: Double, hairW: Double = 2) -> CGImage {
        let W = im.width, H = im.height, full = CGRect(x: 0, y: 0, width: W, height: H)
        let sh = Shape(cx: f.midX * s, cy: f.midY * s, hw: f.width * s / 2, hh: f.height * s / 2, r: radius * s)
        var c = CIImage(cgImage: refract(im, sh, edge: edge * s, mag: mag))
        if blur > 0 { c = c.clampedToExtent().applyingGaussianBlur(sigma: blur * s).cropped(to: full) }
        c = c.applyingFilter("CIColorControls", parameters: ["inputSaturation": 1.12])
        // the breath of white, then what Apple's clear glass adds on top (measured from the recorded tiles, off by less than 1 of 255)
        let v = (0..<3).map { r in CIVector(x: light[r][0] * (1 - white), y: light[r][1] * (1 - white), z: light[r][2] * (1 - white), w: 0) }
        let b = (0..<3).map { r in light[r][3] / 255 + white * (light[r][0] + light[r][1] + light[r][2]) }
        c = c.applyingFilter("CIColorMatrix", parameters: ["inputRVector": v[0], "inputGVector": v[1], "inputBVector": v[2], "inputBiasVector": CIVector(x: b[0], y: b[1], z: b[2], w: 0)])
            .applyingFilter("CIColorClamp")
        let inner = ci.createCGImage(c, from: full, format: .RGBA8, colorSpace: srgb) ?? im
        let g = context(W, H)
        g.draw(im, in: full)
        g.translateBy(x: 0, y: Double(H)); g.scaleBy(x: s, y: -s)          // points, top-left origin
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: true)
        func path(_ r: CGRect, _ rad: Double) -> NSBezierPath { capsule ? NSBezierPath(roundedRect: r, xRadius: rad, yRadius: rad) : smoothRect(r, rad) }
        g.saveGState()
        path(f, radius).addClip()
        g.saveGState(); g.translateBy(x: 0, y: Double(H) / s); g.scaleBy(x: 1, y: -1)
        g.draw(inner, in: CGRect(x: 0, y: 0, width: Double(W) / s, height: Double(H) / s)); g.restoreGState()
        g.restoreGState()
        if hair > 0 {
            g.saveGState()
            let ring = path(f, radius); ring.append(path(f.insetBy(dx: hairW, dy: hairW), radius - hairW)); ring.windingRule = .evenOdd; ring.addClip()
            let grad = CGGradient(colorsSpace: srgb, colors: [hair, hair * 0.35, hair * 0.85].map { CGColor(srgbRed: 1, green: 1, blue: 1, alpha: $0) } as CFArray, locations: [0, 0.5, 1])!
            g.drawLinearGradient(grad, start: f.origin, end: CGPoint(x: f.maxX, y: f.maxY), options: [])
            g.restoreGState()
        }
        NSGraphicsContext.restoreGraphicsState()
        return g.makeImage()!
    }
    /// continuous corners, the same curve the renderer uses to cut the tile out
    static func smoothRect(_ r: CGRect, _ radius: Double) -> NSBezierPath {
        let k = min(radius * 1.28, min(r.width, r.height) / 2), n = 4.2, p = NSBezierPath()
        func corner(_ cx: Double, _ cy: Double, _ sx: Double, _ sy: Double, _ from: Double, _ to: Double) {
            for i in 0...14 {
                let t = from + (to - from) * Double(i) / 14, x = pow(abs(cos(t)), 2 / n), y = pow(abs(sin(t)), 2 / n), q = NSPoint(x: cx + sx * x * k, y: cy + sy * y * k)
                if p.isEmpty { p.move(to: q) } else { p.line(to: q) }
            }
        }
        corner(r.maxX - k, r.minY + k, 1, -1, 0, .pi / 2); corner(r.minX + k, r.minY + k, -1, -1, .pi / 2, 0)
        corner(r.minX + k, r.maxY - k, -1, 1, 0, .pi / 2); corner(r.maxX - k, r.maxY - k, 1, 1, .pi / 2, 0)
        p.close()
        return p
    }
    static func load(_ p: String) -> CGImage? {
        guard let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: p) as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(s, 0, nil)
    }
    static func save(_ im: CGImage, _ p: String) {
        try? FileManager.default.createDirectory(atPath: (p as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        if let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: p) as CFURL, "public.png" as CFString, 1, nil) { CGImageDestinationAddImage(d, im, nil); CGImageDestinationFinalize(d) }
    }
    static let tileLight = [[0.992, -0.075, 0.001, 37.5], [-0.017, 0.940, -0.010, 37.4], [-0.020, -0.093, 1.026, 37.3]]
    static let barLight = [[0.934, -0.048, 0.012, 37.8], [0.014, 0.884, 0.009, 37.9], [-0.014, -0.116, 1.031, 38.2]]
    static let pillLight = [[0.779, 0.088, 0.021, 41.6], [0.018, 0.936, -0.086, 41.1], [-0.009, -0.072, 0.957, 40.0]]
    // ---------- the three kinds of glass on the deck ----------
    static func tile(_ slice: CGImage, white: Double = 0.04, hair: Double = 0.62, grow: Double = 1) -> CGImage {
        let w = 256 * grow
        return scaled(pane(scaled(slice, 576, 576), s: 2, frame: CGRect(x: 144 - w / 2, y: 144 - w / 2, width: w, height: w), radius: 60 * grow, capsule: false, edge: 36, mag: 0.06, blur: 1.0, white: white, light: tileLight, hair: hair), 288, 288)
    }
    /// empty volume pill over a whole column (288 x 676: key, gap, key)
    static func pill(_ column: CGImage, hair: Double = 0.62) -> CGImage {
        scaled(pane(scaled(column, 576, 1352), s: 2, frame: CGRect(x: 56, y: 48, width: 176, height: 580), radius: 88, capsule: true, edge: 24, mag: 0.05, blur: 0, white: 0.04, light: pillLight, hair: hair), 288, 676)
    }
    static func bar(_ slice: CGImage, hair: Double = 0.62) -> CGImage {
        scaled(pane(scaled(slice, 928, 200), s: 2, frame: CGRect(x: 8, y: 8, width: 448, height: 84), radius: 36, capsule: false, edge: 24, mag: 0.06, blur: 0.6, white: 0.04, light: barLight, hair: hair, hairW: 1.33), 464, 100)
    }
}
