// Neon Sunset: a warm evening over a calm sea with palm trees, drawn by code like all built-in wallpapers. Still as a wallpaper of its own (std-sunset),
// and moving (live-sunset): the light glitters on the water, clouds drift and the palms sway. Only those are drawn for each frame, the rest is kept.
import AppKit

/// a wallpaper that moves: draws the whole deck at one moment. One per thread, because it keeps what changes slowly
protocol Mover: AnyObject { func frame(_ b: Board, k: Double, at t: Double, _ s: LivingSky.State) -> CGImage }
extension LivingSky: Mover {}

final class NeonSunset: Mover {
    private struct Dash { let x, y, w, h, a, phase, speed: Double, warm: Double }
    private struct Palm { let foot, top: CGPoint, bend, thick, size, phase: Double, crown: CGImage }
    private struct Cloud { let image: CGImage, x, y, w, h, speed: Double }
    private var size = 0, base: CGImage?, land: CGImage?, palms: [Palm] = [], clouds: [Cloud] = [], dashes: [Dash] = [], stars: [Dash] = [], dim = 0.0
    private static let dark = "#150a2e", W = 1452.0

    func poster(_ b: Board) -> CGImage { let (w, h) = Walls.size(b); return draw(w, h, 0) }
    func frame(_ b: Board, k: Double, at t: Double, _ s: LivingSky.State) -> CGImage { let (w, h) = Walls.size(b); return draw(Int(Double(w) * k), Int(Double(h) * k), t) }

    private func draw(_ w: Int, _ h: Int, _ t: Double) -> CGImage {
        let f = Double(w) / Self.W, W = Self.W, H = Double(h) / f, all = CGRect(x: 0, y: 0, width: w, height: h)
        if size != w * 10000 + h { build(w, h, f, H); size = w * 10000 + h }
        let g = Glass.context(w, h); g.draw(base!, in: all)
        g.saveGState(); g.translateBy(x: 0, y: Double(h)); g.scaleBy(x: f, y: -f)
        for s in stars { g.setFillColor(CGColor(srgbRed: 1, green: 0.9, blue: 1, alpha: s.a * (0.6 + 0.4 * sin(t * s.speed + s.phase)))); g.fillEllipse(in: CGRect(x: s.x, y: s.y, width: s.w, height: s.w)) }
        for c in clouds {              // off one side, back in at the other
            let x = (c.x + t * c.speed + c.w).truncatingRemainder(dividingBy: W + c.w) - c.w; g.draw(c.image, in: CGRect(x: x, y: c.y, width: c.w, height: c.h))
        }
        for d in dashes {              // light on the water: every wave shines for a moment
            let a = d.a * (0.5 + 0.5 * sin(t * d.speed + d.phase)); if a < 0.02 { continue }
            g.setFillColor(CGColor(srgbRed: 1, green: 0.42 + 0.44 * d.warm, blue: 0.62 - 0.10 * d.warm, alpha: a))
            let w = d.w * (0.75 + 0.25 * sin(t * d.speed * 0.7 + d.phase * 2)); g.addPath(CGPath(roundedRect: CGRect(x: d.x - w / 2, y: d.y, width: w, height: d.h), cornerWidth: min(w, d.h) / 2, cornerHeight: d.h / 2, transform: nil)); g.fillPath()
        }
        for p in palms {
            let sway = (sin(t * 0.55 + p.phase) + 0.4 * sin(t * 1.27 + p.phase * 2)) * 0.012, top = CGPoint(x: p.top.x + sway * p.size * 1.6, y: p.top.y)
            trunk(g, p.foot, top, p.bend, p.thick)
            g.saveGState(); g.translateBy(x: top.x, y: top.y); g.rotate(by: sway * 2.2); g.draw(p.crown, in: CGRect(x: -p.size, y: -p.size, width: 2 * p.size, height: 2 * p.size)); g.restoreGState()
        }
        g.restoreGState()
        g.draw(land!, in: all)
        if dim > 0 { g.setFillColor(CGColor(gray: 0, alpha: dim)); g.fill(all) }
        return g.makeImage()!
    }

    /// everything that stays: sky, sun and sea behind, the beach in front, and the pictures of clouds and palms
    private func build(_ w: Int, _ h: Int, _ f: Double, _ H: Double) {
        let W = Self.W; var n: UInt64 = 23
        func next() -> Double { n = n &* 6364136223846793005 &+ 1442695040888963407; return Double(n >> 40) / Double(1 << 24) }
        func fade(_ c: String, _ a: [Double]) -> CGGradient { Scenery.gradient(a.map { Scenery.color(c, $0) }) }
        func spread(_ c: [(String, Double)]) -> CGGradient { CGGradient(colorsSpace: Glass.srgb, colors: c.map { Scenery.color($0.0) } as CFArray, locations: c.map { CGFloat($0.1) })! }
        let sea = H * 0.60, sun = CGPoint(x: W * 0.635, y: sea - H * 0.045), r = min(H * 0.15, 150)
        let g = Glass.context(w, h); g.translateBy(x: 0, y: Double(h)); g.scaleBy(x: f, y: -f)
        g.drawLinearGradient(spread([("#1d1150", 0), ("#4b1f86", 0.26), ("#9a2c93", 0.50), ("#e2487f", 0.72), ("#fb7257", 0.89), ("#ff9f5c", 1)]), start: .zero, end: CGPoint(x: 0, y: sea), options: [.drawsAfterEndLocation])
        g.drawRadialGradient(fade("#ff9a5c", [0.70, 0.28, 0.08, 0]), startCenter: sun, startRadius: r * 0.6, endCenter: sun, endRadius: r * 4.6, options: [])
        // the sun, half in the water: light above, pink below, and never so light that a white icon gets lost on it
        g.saveGState(); g.clip(to: CGRect(x: 0, y: 0, width: W, height: sea)); g.addEllipse(in: CGRect(x: sun.x - r, y: sun.y - r, width: 2 * r, height: 2 * r)); g.clip()
        g.drawLinearGradient(spread([("#ffdc88", 0), ("#ffab5e", 0.5), ("#ff6b68", 1)]), start: CGPoint(x: 0, y: sun.y - r), end: CGPoint(x: 0, y: sea), options: [.drawsAfterEndLocation]); g.restoreGState()
        // hills far away on both sides
        for (a, b, tall, c) in [(-0.05, 0.40, 0.055, "#7c2a83"), (0.78, 1.10, 0.075, "#8a2f7f"), (-0.05, 0.22, 0.085, "#57206f"), (0.90, 1.12, 0.10, "#5b226f")] {
            let p = CGMutablePath(); p.move(to: CGPoint(x: a * W, y: sea + 1)); let s = next() * 6
            for i in 0...60 { let u = Double(i) / 60; p.addLine(to: CGPoint(x: (a + (b - a) * u) * W, y: sea - H * tall * pow(sin(u * .pi), 0.8) * (0.80 + 0.14 * sin(u * 9 + s) + 0.06 * sin(u * 23 + s)))) }
            p.addLine(to: CGPoint(x: b * W, y: sea + 1)); p.closeSubpath(); g.addPath(p); g.setFillColor(Scenery.color(c)); g.fillPath()
        }
        // the sea, and the light of the sun lying on it
        g.saveGState(); g.clip(to: CGRect(x: 0, y: sea, width: W, height: H - sea))
        g.drawLinearGradient(spread([("#e4627e", 0), ("#a83588", 0.16), ("#5a237e", 0.46), ("#25135a", 0.80), ("#160c3c", 1)]), start: CGPoint(x: 0, y: sea), end: CGPoint(x: 0, y: H), options: [])
        g.translateBy(x: sun.x, y: sea); g.scaleBy(x: 0.46, y: 1); g.drawRadialGradient(fade("#ffa662", [0.70, 0.26, 0]), startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: (H - sea) * 1.05, options: []); g.restoreGState()
        g.setFillColor(Scenery.color("#ffd9a0", 0.45)); g.fill(CGRect(x: 0, y: sea - 1, width: W, height: 2))
        for _ in 0..<90 {              // calm waves, darker and lighter
            let u = pow(next(), 1.4), y = sea + 5 + u * (H - sea), len = 60 + 300 * u * next(), x = next() * W; g.setFillColor(next() > 0.5 ? Scenery.color("#ff7fae", 0.05 + 0.07 * next()) : Scenery.color("#1b0d48", 0.10 + 0.14 * next())); g.fillEllipse(in: CGRect(x: x - len / 2, y: y, width: len, height: 1.5 + 4 * u))
        }
        base = g.makeImage()

        stars = (0..<46).map { _ in Dash(x: next() * W, y: pow(next(), 1.6) * H * 0.30, w: 1.4 + next() * 2.2, h: 0, a: 0.25 + 0.55 * next(), phase: next() * 6.3, speed: 0.5 + next() * 1.4, warm: 0) }
        dashes = (0..<280).map { i in
            let u = pow(next(), 1.25), y = sea + 5 + u * (H - sea) * 0.94, side = (next() + next() + next() - 1.5) / 1.5, wide = 34 + 250 * u, warm = max(0, 1 - abs(side) * 1.1)
            return i < 220 ? Dash(x: sun.x + side * wide, y: y, w: 14 + 62 * u * (0.5 + next()), h: 1.6 + 2.6 * u, a: (0.30 + 0.62 * warm) * (1 - 0.50 * u), phase: next() * 6.3, speed: 0.7 + next() * 1.5, warm: warm)
                : Dash(x: next() * W, y: y, w: 20 + 90 * u, h: 1.4 + 2.6 * u, a: 0.20, phase: next() * 6.3, speed: 0.5 + next(), warm: 0.1)
        }
        // clouds: long and thin, lit from below by the sun
        clouds = (0..<8).map { i in
            let u = Double(i) / 7, cw = 340 + 420 * next(), ch = 26 + 34 * (1 - u) + 14 * next(), c = Glass.context(Int(cw * f) + 1, Int(ch * f) + 1); c.scaleBy(x: f, y: f)
            for (up, col, a) in [(0.10, ["#ff7a68", "#ff8f62"][i % 2], 0.95), (0.0, u > 0.55 ? "#c43d86" : "#6d2a8c", 1.0)] {        // the glowing edge, then the body, a little higher. Each is one shape, or the ovals show where they overlap
                c.saveGState(); c.setAlpha(a * 0.8); c.beginTransparencyLayer(auxiliaryInfo: nil); c.setFillColor(Scenery.color(col))
                for j in 0..<16 { let x = (0.08 + 0.84 * (Double(j) + next()) / 16) * cw, big = sin((x / cw) * .pi), ww = cw * (0.10 + 0.12 * next()), hh = ch * (0.18 + 0.44 * big) * (0.7 + 0.5 * next())
                    c.fillEllipse(in: CGRect(x: x - ww / 2, y: ch * (0.44 - up) - hh / 2 + ch * 0.10, width: ww, height: hh)) }
                c.endTransparencyLayer(); c.restoreGState()
            }
            c.setBlendMode(.destinationIn)          // thinner towards both ends
            c.drawLinearGradient(CGGradient(colorsSpace: c.colorSpace, colors: [0.0, 0.85, 1, 0.85, 0].map { CGColor(srgbRed: 0, green: 0, blue: 0, alpha: $0) } as CFArray, locations: [0.02, 0.3, 0.5, 0.7, 0.98])!, start: .zero, end: CGPoint(x: cw, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            let soft = Glass.context(c.width, c.height); soft.interpolationQuality = .high
            let low = Glass.context(max(2, c.width / 5), max(2, c.height / 5)); low.draw(c.makeImage()!, in: CGRect(x: 0, y: 0, width: low.width, height: low.height)); soft.draw(low.makeImage()!, in: CGRect(x: 0, y: 0, width: c.width, height: c.height))
            return Cloud(image: Self.upright(soft.makeImage()!), x: next() * W, y: H * (0.10 + 0.40 * u) - ch / 2, w: cw, h: ch, speed: 2.2 + 2.6 * (1 - u) * (0.6 + next()))
        }
        func palm(_ x: Double, _ y: Double, _ tx: Double, _ ty: Double, _ bend: Double, _ size: Double, _ seed: UInt64) -> Palm {
            Palm(foot: CGPoint(x: x * W, y: y * H), top: CGPoint(x: tx * W, y: ty * H), bend: bend, thick: size * 0.062, size: size, phase: Double(seed), crown: crown(size, f, seed))
        }
        palms = [palm(0.235, 1.02, 0.300, 0.43, 34, 150, 5), palm(0.055, 1.04, 0.118, 0.225, 60, 215, 3), palm(0.985, 1.03, 0.905, 0.36, -46, 175, 9)]
        // the beach in front, dark
        let l = Glass.context(w, h); l.translateBy(x: 0, y: Double(h)); l.scaleBy(x: f, y: -f)
        let p = CGMutablePath(); p.move(to: CGPoint(x: -10, y: H + 10)); for i in 0...80 { let u = Double(i) / 80; p.addLine(to: CGPoint(x: u * W, y: H * (0.985 - 0.085 * pow(abs(u - 0.56) / 0.56, 2.2)) - 3 * sin(u * 31) - 2 * sin(u * 67))) }; p.addLine(to: CGPoint(x: W + 10, y: H + 10)); p.closeSubpath()
        l.addPath(p); l.setFillColor(Scenery.color(Self.dark)); l.fillPath()
        for _ in 0..<150 {             // grass
            let u = next(), side = u < 0.5 ? u * 0.62 : 1 - (1 - u) * 0.44, y = H * (0.99 - 0.085 * pow(abs(side - 0.56) / 0.56, 2.2)), tall = (14 + 34 * next()) * (0.4 + abs(side - 0.56)), lean = (next() - 0.5) * 26
            let b = CGMutablePath(); b.move(to: CGPoint(x: side * W - 2.2, y: y + 6)); b.addQuadCurve(to: CGPoint(x: side * W + lean, y: y - tall), control: CGPoint(x: side * W, y: y - tall * 0.6)); b.addQuadCurve(to: CGPoint(x: side * W + 2.2, y: y + 6), control: CGPoint(x: side * W + 2, y: y - tall * 0.5)); l.addPath(b)
        }
        l.fillPath(); land = l.makeImage()
        dim = 0; dim = Walls.dim(draw0(w, h))
    }
    /// how bright all of it is, before it is made calm enough for white icons
    private func draw0(_ w: Int, _ h: Int) -> CGImage { let g = Glass.context(w / 4, h / 4), all = CGRect(x: 0, y: 0, width: w / 4, height: h / 4); g.draw(base!, in: all); g.draw(land!, in: all); return g.makeImage()! }
    /// contexts here count from the top, pictures from the bottom
    private static func upright(_ im: CGImage) -> CGImage { let g = Glass.context(im.width, im.height); g.translateBy(x: 0, y: CGFloat(im.height)); g.scaleBy(x: 1, y: -1); g.draw(im, in: CGRect(x: 0, y: 0, width: im.width, height: im.height)); return g.makeImage()! }

    private func trunk(_ g: CGContext, _ a: CGPoint, _ b: CGPoint, _ bend: Double, _ thick: Double) {
        let c = CGPoint(x: (a.x + b.x) / 2 - bend, y: (a.y + b.y) / 2), n = 26; var left: [CGPoint] = [], right: [CGPoint] = []
        for i in 0...n {
            let u = Double(i) / Double(n), v = 1 - u, p = CGPoint(x: v * v * a.x + 2 * v * u * c.x + u * u * b.x, y: v * v * a.y + 2 * v * u * c.y + u * u * b.y)
            let w = thick * (1 - 0.52 * u) * (1 + 0.10 * (i % 2 == 0 ? 1 : 0)) + (u < 0.12 ? thick * (0.12 - u) * 5 : 0)               // rings on the bark, and a foot
            left.append(CGPoint(x: p.x - w, y: p.y)); right.append(CGPoint(x: p.x + w, y: p.y))
        }
        g.setFillColor(Scenery.color(Self.dark)); g.addLines(between: left + right.reversed()); g.closePath(); g.fillPath()
        g.setStrokeColor(Scenery.color("#ff6f8e", 0.34)); g.setLineWidth(thick * 0.16); let lit = c.x < W2 ? right : left; g.addLines(between: lit.map { CGPoint(x: $0.x + (c.x < W2 ? -1 : 1) * thick * 0.1, y: $0.y) }); g.strokePath()        // the sun on its edge
    }
    private let W2 = 1452 * 0.635
    /// the leaves of a palm around the middle, `size` long: bent ribs, each with narrow leaflets hanging from it
    private func crown(_ size: Double, _ f: Double, _ seed: UInt64) -> CGImage {
        var n = seed &* 97; func next() -> Double { n = n &* 6364136223846793005 &+ 1442695040888963407; return Double(n >> 40) / Double(1 << 24) }
        let px = Int(size * 2 * f) + 2, g = Glass.context(px, px); g.scaleBy(x: Double(px) / (2 * size), y: Double(px) / (2 * size)); g.translateBy(x: size, y: size)
        // y goes down once it is drawn: the frame's context is turned over
        for i in 0..<13 {
            let u = (Double(i) + 0.5) / 13, a = -.pi * (1.16 - 1.32 * u) + (next() - 0.5) * 0.16, long = size * (0.74 + 0.20 * next()), fall = long * (0.42 + 0.30 * abs(cos(a)) + 0.10 * next())
            let end = CGPoint(x: cos(a) * long * 0.92, y: sin(a) * long * 0.62 + fall * 0.72), mid = CGPoint(x: cos(a) * long * 0.52, y: sin(a) * long * 0.74 - long * 0.07)
            func at(_ t: Double) -> CGPoint { let v = 1 - t; return CGPoint(x: 2 * v * t * mid.x + t * t * end.x, y: 2 * v * t * mid.y + t * t * end.y) }
            let rib = CGMutablePath(); rib.move(to: .zero); rib.addQuadCurve(to: end, control: mid)
            g.setStrokeColor(Scenery.color(Self.dark)); g.setLineWidth(size * 0.018); g.setLineCap(.round); g.addPath(rib); g.strokePath()
            let leaves = CGMutablePath(); let many = 30
            for j in 2..<many {
                let t = Double(j) / Double(many), p = at(t), q = at(min(1, t + 0.03)), dir = atan2(q.y - p.y, q.x - p.x), len = size * (0.26 * pow(sin(.pi * (0.10 + 0.86 * t)), 0.7)) * (0.85 + 0.3 * next())
                for side in [-1.0, 1.0] {
                    let b = dir + side * (0.62 + 0.25 * next()), tip = CGPoint(x: p.x + cos(b) * len, y: p.y + sin(b) * len * 0.82 + len * 0.36), wide = size * 0.011        // gravity pulls every leaflet down
                    leaves.move(to: CGPoint(x: p.x - sin(dir) * 0, y: p.y)); leaves.addQuadCurve(to: tip, control: CGPoint(x: p.x + cos(b) * len * 0.55 - sin(b) * wide * 2, y: p.y + sin(b) * len * 0.55 + cos(b) * wide * 2)); leaves.addQuadCurve(to: CGPoint(x: p.x + cos(dir) * wide * 2.2, y: p.y + sin(dir) * wide * 2.2), control: CGPoint(x: p.x + cos(b) * len * 0.55 + sin(b) * wide * 2, y: p.y + sin(b) * len * 0.55 - cos(b) * wide * 2)); leaves.closeSubpath()
                }
            }
            g.addPath(leaves); g.setFillColor(Scenery.color(Self.dark)); g.fillPath()
            g.setStrokeColor(Scenery.color("#ff6f8e", 0.26)); g.setLineWidth(size * 0.006); g.addPath(rib); g.strokePath()
        }
        g.setFillColor(Scenery.color(Self.dark)); for _ in 0..<5 { let x = (next() - 0.5) * size * 0.13, y = next() * size * 0.09; g.fillEllipse(in: CGRect(x: x - size * 0.035, y: y - size * 0.02, width: size * 0.07, height: size * 0.075)) }       // coconuts
        return g.makeImage()!
    }
}
