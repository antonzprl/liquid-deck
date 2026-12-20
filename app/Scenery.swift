// Draws the built-in wallpapers, so the project contains no pictures by others. Run by ./neo build: LiquidDeck --walls <folder>
// Models other than the Neo get theirs drawn on the first use (Walls.cut): raise `version` when the pictures change.
import AppKit

enum Scenery {
    static let version = 1
    private struct Look { let sky: [String], hills: [(String, String)], sun: (x: Double, y: Double, r: Double, color: String)?, stars: Bool, seed: Double }
    private static let looks: [String: Look] = [
        "std-violet": Look(sky: ["#1b0f3f", "#4a2390", "#8c3fc0"], hills: [("#b45ad6", "#5b2aa6"), ("#8a3fd0", "#3d1c86"), ("#5f35c9", "#271163"), ("#3a27a0", "#150a3d")], sun: nil, stars: false, seed: 1.3),
        "std-graphite": Look(sky: ["#16181d", "#2c3038", "#4a505c"], hills: [("#5e6675", "#2e333d"), ("#474e5b", "#22262e"), ("#343a45", "#171a20"), ("#252a33", "#0d0f13")], sun: nil, stars: false, seed: 4.1),
        "std-dawn": Look(sky: ["#2d3f78", "#a8688f", "#f2a07b"], hills: [("#c98a94", "#8a5f86"), ("#8f6a94", "#57477a"), ("#5d5588", "#34345f"), ("#3a4170", "#1c2244")], sun: (0.24, 0.5, 70, "#ffe0b5"), stars: false, seed: 2.2),
        "std-day": Look(sky: ["#1d5fae", "#4b94d4", "#9ccbe6"], hills: [("#6aa5bd", "#3f7f9c"), ("#3f8a8f", "#246270"), ("#2a7466", "#154a4b"), ("#1c5a4a", "#0c332f")], sun: (0.7, 0.2, 56, "#fff6d8"), stars: false, seed: 2.2),
        "std-dusk": Look(sky: ["#1f1d4f", "#7d3470", "#ee7349"], hills: [("#a94f6c", "#693563"), ("#743d6b", "#402655"), ("#472f60", "#241a42"), ("#2c2450", "#120f2b")], sun: (0.76, 0.52, 78, "#ffc27a"), stars: false, seed: 2.2),
        "std-night": Look(sky: ["#050a1f", "#0f1f4a", "#24407a"], hills: [("#2b4a80", "#172c58"), ("#1d3666", "#0f2046"), ("#132750", "#091635"), ("#0c1a3a", "#040a1c")], sun: (0.72, 0.2, 40, "#dfe9ff"), stars: true, seed: 2.2)]

    static func make(into dir: String) {
        for (n, l) in looks { guard Walls.make(draw(l, .neo), dir + "/" + n, .neo) else { print("could not draw \(n)"); exit(1) } }
    }
    static func picture(_ n: String, _ b: Board) -> CGImage? { looks[n].map { draw($0, b) } }
    private static func color(_ h: String, _ a: Double = 1) -> CGColor {
        let v = UInt32(h.dropFirst(), radix: 16)!
        return CGColor(srgbRed: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255, alpha: a)
    }
    private static func gradient(_ c: [CGColor]) -> CGGradient { CGGradient(colorsSpace: Glass.srgb, colors: c as CFArray, locations: nil)! }
    private static func draw(_ l: Look, _ b: Board) -> CGImage {
        // drawn as wide as for the Neo and enlarged, so hills and stars keep their proportions
        let (w, h) = Walls.size(b), f = Double(w) / 1452, W = 1452.0, H = Double(h) / f, g = Glass.context(w, h)
        g.translateBy(x: 0, y: Double(h)); g.scaleBy(x: f, y: -f)
        g.drawLinearGradient(gradient(l.sky.map { color($0) }), start: .zero, end: CGPoint(x: W * 0.08, y: H * 0.72), options: [.drawsAfterEndLocation])
        if l.stars {
            var n: UInt64 = 7
            func next() -> Double { n = n &* 6364136223846793005 &+ 1442695040888963407; return Double(n >> 40) / Double(1 << 24) }
            for _ in 0..<110 { let r = 0.8 + next() * 1.6; g.setFillColor(color("#ffffff", 0.25 + next() * 0.65)); g.fillEllipse(in: CGRect(x: next() * W, y: next() * H * 0.55, width: 2 * r, height: 2 * r)) }
        }
        if let s = l.sun {
            let c = CGPoint(x: s.x * W, y: s.y * H)
            g.drawRadialGradient(gradient([color(s.color, 0.55), color(s.color, 0.16), color(s.color, 0)]), startCenter: c, startRadius: s.r * 0.8, endCenter: c, endRadius: s.r * 5, options: [])
            g.setFillColor(color(s.color)); g.fillEllipse(in: CGRect(x: c.x - s.r, y: c.y - s.r, width: 2 * s.r, height: 2 * s.r))
        }
        for (i, h) in l.hills.enumerated() {
            let base = H * (0.42 + 0.155 * Double(i)), amp = 78 - 9 * Double(i), p = CGMutablePath()
            func y(_ x: Double) -> Double { let t = x / W * 2 * .pi, k = l.seed + Double(i) * 1.9; return base + amp * (0.62 * sin(t * 0.9 + k) + 0.3 * sin(t * 1.9 + k * 2.3) + 0.1 * sin(t * 4.1 + k)) }
            p.move(to: CGPoint(x: -20, y: H + 20)); for x in stride(from: -20.0, through: W + 20, by: 4) { p.addLine(to: CGPoint(x: x, y: y(x))) }; p.addLine(to: CGPoint(x: W + 20, y: H + 20)); p.closeSubpath()
            g.saveGState(); g.setShadow(offset: CGSize(width: 0, height: 10 * f), blur: 46 * f, color: CGColor(gray: 0, alpha: 0.42)); g.addPath(p); g.setFillColor(color(h.1)); g.fillPath(); g.restoreGState()
            g.saveGState(); g.addPath(p); g.clip()
            g.drawLinearGradient(gradient([color(h.0), color(h.1)]), start: CGPoint(x: 0, y: base - amp), end: CGPoint(x: W * 0.1, y: base + H * 0.3), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            g.addPath(p); g.setStrokeColor(CGColor(gray: 1, alpha: 0.22)); g.setLineWidth(3); g.strokePath()       // a lit rim the glass can bend
            g.restoreGState()
        }
        return g.makeImage()!
    }
}
