// Draws the built-in wallpapers, so the project contains no pictures by others. Run by ./neo build: LiquidDeck --walls <folder>
// Models other than the Neo get theirs drawn on the first use (Walls.cut): raise `version` when the pictures change.
import AppKit

enum Scenery {
    static let version = 1
    struct Look { let sky: [String], hills: [(String, String)], sun: (x: Double, y: Double, r: Double, color: String)?, stars: Bool, seed: Double }
    static let looks: [String: Look] = [
        "std-violet": Look(sky: ["#1b0f3f", "#4a2390", "#8c3fc0"], hills: [("#b45ad6", "#5b2aa6"), ("#8a3fd0", "#3d1c86"), ("#5f35c9", "#271163"), ("#3a27a0", "#150a3d")], sun: nil, stars: false, seed: 1.3),
        "std-graphite": Look(sky: ["#16181d", "#2c3038", "#4a505c"], hills: [("#5e6675", "#2e333d"), ("#474e5b", "#22262e"), ("#343a45", "#171a20"), ("#252a33", "#0d0f13")], sun: nil, stars: false, seed: 4.1),
        "std-dawn": Look(sky: ["#2d3f78", "#a8688f", "#f2a07b"], hills: [("#c98a94", "#8a5f86"), ("#8f6a94", "#57477a"), ("#5d5588", "#34345f"), ("#3a4170", "#1c2244")], sun: (0.24, 0.5, 70, "#ffe0b5"), stars: false, seed: 2.2),
        "std-day": Look(sky: ["#1d5fae", "#4b94d4", "#9ccbe6"], hills: [("#6aa5bd", "#3f7f9c"), ("#3f8a8f", "#246270"), ("#2a7466", "#154a4b"), ("#1c5a4a", "#0c332f")], sun: (0.7, 0.2, 56, "#fff6d8"), stars: false, seed: 2.2),
        "std-dusk": Look(sky: ["#1f1d4f", "#7d3470", "#ee7349"], hills: [("#a94f6c", "#693563"), ("#743d6b", "#402655"), ("#472f60", "#241a42"), ("#2c2450", "#120f2b")], sun: (0.76, 0.52, 78, "#ffc27a"), stars: false, seed: 2.2),
        "std-night": Look(sky: ["#050a1f", "#0f1f4a", "#24407a"], hills: [("#2b4a80", "#172c58"), ("#1d3666", "#0f2046"), ("#132750", "#091635"), ("#0c1a3a", "#040a1c")], sun: (0.72, 0.2, 40, "#dfe9ff"), stars: true, seed: 2.2)]

    static func make(into dir: String) {
        for (n, l) in looks { guard Walls.make(draw(l, .neo), dir + "/" + n, .neo) else { print("could not draw \(n)"); exit(1) } }
        for n in ["std-sunset"] + moving { guard let p = picture(n, .neo), Walls.make(p, dir + "/" + n, .neo) else { print("could not draw \(n)"); exit(1) } }
    }
    static func picture(_ n: String, _ b: Board) -> CGImage? { n == "live-sky" ? LivingSky().poster(b) : n.hasSuffix("-sunset") ? NeonSunset().poster(b) : looks[n].map { draw($0, b) } }
    static func color(_ h: String, _ a: Double = 1) -> CGColor {
        let v = UInt32(h.dropFirst(), radix: 16)!
        return CGColor(srgbRed: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255, alpha: a)
    }
    static func gradient(_ c: [CGColor]) -> CGGradient { CGGradient(colorsSpace: Glass.srgb, colors: c as CFArray, locations: nil)! }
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
        hills(g, l.hills, seed: l.seed, W: W, H: H, f: f)
        return g.makeImage()!
    }
    /// four rows of hills with a lit rim, drawn in the Neo's wallpaper size (1452 wide) from the top left
    static func hills(_ g: CGContext, _ hills: [(String, String)], seed: Double, W: Double, H: Double, f: Double) {
        for (i, h) in hills.enumerated() {
            let base = H * (0.42 + 0.155 * Double(i)), amp = 78 - 9 * Double(i), p = CGMutablePath()
            func y(_ x: Double) -> Double { let t = x / W * 2 * .pi, k = seed + Double(i) * 1.9; return base + amp * (0.62 * sin(t * 0.9 + k) + 0.3 * sin(t * 1.9 + k * 2.3) + 0.1 * sin(t * 4.1 + k)) }
            p.move(to: CGPoint(x: -20, y: H + 20)); for x in stride(from: -20.0, through: W + 20, by: 4) { p.addLine(to: CGPoint(x: x, y: y(x))) }; p.addLine(to: CGPoint(x: W + 20, y: H + 20)); p.closeSubpath()
            g.saveGState(); g.setShadow(offset: CGSize(width: 0, height: 10 * f), blur: 46 * f, color: CGColor(gray: 0, alpha: 0.42)); g.addPath(p); g.setFillColor(color(h.1)); g.fillPath(); g.restoreGState()
            g.saveGState(); g.addPath(p); g.clip()
            g.drawLinearGradient(gradient([color(h.0), color(h.1)]), start: CGPoint(x: 0, y: base - amp), end: CGPoint(x: W * 0.1, y: base + H * 0.3), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            g.addPath(p); g.setStrokeColor(CGColor(gray: 1, alpha: 0.22)); g.setLineWidth(3); g.strokePath()       // a lit rim the glass can bend
            g.restoreGState()
        }
    }
}

extension Scenery {
    /// built-in wallpapers that move, and what draws them; their folder holds a still picture of them for previews and the calculated glass
    static let moving = ["live-sky", "live-sunset"]
    static func mover(_ n: String) -> Mover { if Walls.clip(n) != nil { return ClipMover(n) }; return n == "live-sunset" ? NeonSunset() : LivingSky() }
    static func moves(_ n: String) -> Bool { moving.contains(n) }
    static func followsSun(_ n: String) -> Bool { n == "live-sky" }          // its still picture is another one every minute
    /// pictures a second it wants: slow things need few
    static func fps(_ n: String) -> Double {
        guard let c = Walls.clip(n) else { return 12 }
        let most = Board.now.keys > 15 ? 15.0 : 30          // 32 keys at 30 pictures a second would take more than a whole core
        return c.fps / (c.fps / most).rounded(.up)
    }
}

/// Living Sky: the sky follows the real sun. Night, dawn or dusk and day blend by how high it stands, the sun moves
/// from left to right through the day and sets behind the hills; clouds drift slowly and stars twinkle. One per thread.
final class LivingSky {
    struct State: Equatable { var height = 4.0, morning = false, across = 0.93
        /// steps too small to see, about one a minute
        var rounded: State { State(height: (height * 5).rounded() / 5, morning: morning, across: (across * 500).rounded() / 500) }
    }
    private struct Star { let x, y, r, a, phase, speed: Double }
    private var key: (State, Int)?, base: CGImage?, front: CGImage?, dim = 0.0, night = 0.0, day = 0.0
    private let stars: [Star], clouds: [(CGImage, Double, Double, Double)]        // picture, height, speed in px a second, start
    init() {
        var n: UInt64 = 11
        func next() -> Double { n = n &* 6364136223846793005 &+ 1442695040888963407; return Double(n >> 40) / Double(1 << 24) }
        stars = (0..<130).map { _ in Star(x: next(), y: next() * 0.55, r: 0.8 + next() * 1.6, a: 0.3 + next() * 0.6, phase: next() * 6.3, speed: 0.6 + next() * 1.8) }
        clouds = (0..<5).map { i in
            let w = 420 + next() * 260, h = w * 0.5, g = Glass.context(Int(w), Int(h))
            for p in 0..<12 {        // a cloud: soft round puffs that overlap, higher in the middle
                let x = 0.2 + 0.6 * (Double(p) + next()) / 12, r = h * (0.18 + 0.15 * sin(x * .pi) + next() * 0.07), c = CGPoint(x: x * w, y: h * 0.5 + (next() - 0.5) * h * 0.07)
                g.drawRadialGradient(Scenery.gradient([CGColor(gray: 1, alpha: 0.32), CGColor(gray: 1, alpha: 0.1), CGColor(gray: 1, alpha: 0)]), startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [])
            }
            return (g.makeImage()!, 0.06 + 0.07 * Double(i) + next() * 0.04, 5 + next() * 7, next() * 1452)
        }
    }
    static func now(_ d: Date = Date()) -> State { let s = Walls.sunNow(d); return State(height: s.height, morning: s.morning, across: s.across) }
    /// for previews and Macs without live glass: the evening, just before the sun sets
    func poster(_ b: Board) -> CGImage { let (w, h) = Walls.size(b); return draw(w, h, State(), t: 0) }
    func frame(_ b: Board, k: Double, at t: Double, _ s: State) -> CGImage { let (w, h) = Walls.size(b); return draw(Int(Double(w) * k), Int(Double(h) * k), s, t: t) }

    private func draw(_ w: Int, _ h: Int, _ s: State, t: Double) -> CGImage {
        let f = Double(w) / 1452, W = 1452.0, H = Double(h) / f, all = CGRect(x: 0, y: 0, width: w, height: h)
        let q = s.rounded
        if key == nil || key!.0 != q || key!.1 != w { build(q, w, h); key = (q, w) }
        let g = Glass.context(w, h)
        g.draw(base!, in: all)
        g.saveGState(); g.translateBy(x: 0, y: Double(h)); g.scaleBy(x: f, y: -f)
        if night > 0.01 { for st in stars {
            let a = st.a * night * (0.55 + 0.45 * sin(t * st.speed + st.phase))
            g.setFillColor(CGColor(gray: 1, alpha: a)); g.fillEllipse(in: CGRect(x: st.x * W - st.r, y: st.y * H - st.r, width: 2 * st.r, height: 2 * st.r))
        } }
        g.setAlpha(0.18 + 0.3 * day - 0.12 * night)
        for (im, y, v, x0) in clouds {
            let cw = Double(im.width), x = (x0 + t * v).truncatingRemainder(dividingBy: W + cw) - cw
            g.draw(im, in: CGRect(x: x, y: y * H, width: cw, height: Double(im.height)))
        }
        g.restoreGState()
        g.draw(front!, in: all)
        if dim > 0 { g.setFillColor(CGColor(gray: 0, alpha: dim)); g.fill(all) }
        return g.makeImage()!
    }
    /// the parts that change only with the sun: the sky with sun and moon behind, the hills in front
    private func build(_ s: State, _ w: Int, _ h: Int) {
        func rgb(_ x: String) -> [Double] { let v = UInt32(x.dropFirst(), radix: 16)!; return [Double(v >> 16 & 255), Double(v >> 8 & 255), Double(v & 255)].map { $0 / 255 } }
        func hex(_ c: [Double]) -> String { "#" + c.map { String(format: "%02x", Int(max(0, min(1, $0)) * 255)) }.joined() }
        func mix(_ a: String, _ b: String, _ x: Double) -> String { let p = rgb(a), q = rgb(b); return hex((0..<3).map { p[$0] + (q[$0] - p[$0]) * x }) }
        let L = Scenery.looks, n = L["std-night"]!, gold = L[s.morning ? "std-dawn" : "std-dusk"]!, d = L["std-day"]!
        let toGold = max(0, min(1, (s.height + 12) / 10)), toDay = max(0, min(1, (s.height - 6) / 20))
        func at(_ a: String, _ b: String, _ c: String) -> String { mix(mix(a, b, toGold), c, toDay) }
        night = 1 - toGold; day = toDay
        let sky = (0..<3).map { at(n.sky[$0], gold.sky[$0], d.sky[$0]) }
        let hills = (0..<4).map { (at(n.hills[$0].0, gold.hills[$0].0, d.hills[$0].0), at(n.hills[$0].1, gold.hills[$0].1, d.hills[$0].1)) }
        let f = Double(w) / 1452, W = 1452.0, H = Double(h) / f
        let g = Glass.context(w, h); g.translateBy(x: 0, y: Double(h)); g.scaleBy(x: f, y: -f)
        g.drawLinearGradient(Scenery.gradient(sky.map { Scenery.color($0) }), start: .zero, end: CGPoint(x: W * 0.08, y: H * 0.72), options: [.drawsAfterEndLocation])
        if night > 0.3 {           // the moon, gone before dawn
            let c = CGPoint(x: 0.72 * W, y: 0.2 * H), m = n.sun!
            g.setAlpha((night - 0.3) / 0.7); g.drawRadialGradient(Scenery.gradient([Scenery.color(m.color, 0.5), Scenery.color(m.color, 0.12), Scenery.color(m.color, 0)]), startCenter: c, startRadius: m.r * 0.8, endCenter: c, endRadius: m.r * 5, options: [])
            g.setFillColor(Scenery.color(m.color)); g.fillEllipse(in: CGRect(x: c.x - m.r, y: c.y - m.r, width: 2 * m.r, height: 2 * m.r)); g.setAlpha(1)
        }
        if s.height > -6 {         // the sun: low and large in the morning and evening, small and high at noon; it sets behind the hills
            let col = mix(gold.sun!.color, d.sun!.color, toDay), r = 78 - 22 * toDay
            let c = CGPoint(x: (0.06 + 0.88 * s.across) * W, y: H * (0.5 - 0.36 * max(0, min(1, s.height / 45))) + max(0, -s.height) * 12)
            g.drawRadialGradient(Scenery.gradient([Scenery.color(col, 0.55), Scenery.color(col, 0.16), Scenery.color(col, 0)]), startCenter: c, startRadius: r * 0.8, endCenter: c, endRadius: r * 5, options: [])
            g.setFillColor(Scenery.color(col)); g.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        }
        base = g.makeImage()
        let fr = Glass.context(w, h); fr.translateBy(x: 0, y: Double(h)); fr.scaleBy(x: f, y: -f)
        Scenery.hills(fr, hills, seed: 2.2, W: W, H: H, f: f)
        front = fr.makeImage()
        // as Walls.make does: white icons need a calm, rather dark picture
        let small = Glass.context(16, 16); small.draw(base!, in: CGRect(x: 0, y: 0, width: 16, height: 16)); small.draw(front!, in: CGRect(x: 0, y: 0, width: 16, height: 16))
        let px = small.data!.bindMemory(to: UInt8.self, capacity: 1024)
        let light = (0..<256).reduce(0.0) { $0 + 0.2126 * Double(px[$1 * 4]) + 0.7152 * Double(px[$1 * 4 + 1]) + 0.0722 * Double(px[$1 * 4 + 2]) } / 256
        dim = light > 92 ? min(0.6, 1 - 92 / light) : 0
    }
}
