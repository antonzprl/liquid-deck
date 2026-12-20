// Try: the Neo tips back in 3D and its keys go down. The case is a rendered picture (docs/render), and on the displays lie the
// pictures GlassRoom takes for the real Neo, so both show exactly the same glass. Everything is a flat picture in space:
// one 3x3 matrix per layer takes its plane to the screen.
import SwiftUI
import simd

/// newest picture of every display of the deck, also of the empty keys
final class Photos { var now: [Int: CGImage] = [:] { didSet { onChange?() } }; var onChange: (() -> Void)? }
/// what is pressed right now, with the mouse or on the Neo itself
final class Pressed: ObservableObject { @Published var now: Set<Int> = [] }

enum Tilt {
    // the same numbers as POSE, FAR and WIDE in docs/render/neo.py
    static let pose = SIMD3(24.0, 15.0, -11.0) * .pi / 180, far = 420.0, wide = 120.0, tall = 96.0
    static let mm = 126.0 / 20                              // key units per millimetre
    static let fit = 0.95, up = 3.0                         // tipped back it is a little smaller and higher, to stay in its place
    static let glass = -3.3, bar = -3.15, lamp = -2.5, travel = 1.1       // how deep the displays seem to lie behind the acrylic; way of a key
    static let pictures: (up: CGImage, down: CGImage)? = {
        func load(_ n: String) -> CGImage? { Glass.load((Bundle.main.resourcePath ?? "") + "/neo-\(n).heic").flatMap { draw($0) } }
        guard let a = load("up"), let b = load("down"), a.width == b.width, a.height == b.height else { return nil }
        return (a, b)
    }()
    static var seen = -1.0                                  // tests: how far it is tipped back on the screen right now
    /// this model can be shown tilted
    static var works: Bool { Board.now === Board.neo && Board.now.art != nil && GlassLayer.works && !Walls.calculated && pictures != nil }

    /// plane of the case at height z -> screen, both in mm from the middle, y up. t: 0 from the front, 1 tipped back
    static func plane(_ z: Double, _ t: Double) -> simd_double3x3 {
        let p = pose * t, cx = cos(p.x), sx = sin(p.x), cy = cos(p.y), sy = sin(p.y), cz = cos(p.z), sz = sin(p.z)
        let X = simd_double3x3(rows: [SIMD3(1, 0, 0), SIMD3(0, cx, sx), SIMD3(0, -sx, cx)]), Y = simd_double3x3(rows: [SIMD3(cy, 0, -sy), SIMD3(0, 1, 0), SIMD3(sy, 0, cy)])
        let Z = simd_double3x3(rows: [SIMD3(cz, -sz, 0), SIMD3(sz, cz, 0), SIMD3(0, 0, 1)]), R = Z * X * Y, h = z * t
        func r(_ i: Int, _ j: Int) -> Double { R[j][i] }
        return simd_double3x3(rows: [SIMD3(r(0, 0), r(0, 1), r(0, 2) * h), SIMD3(r(1, 0), r(1, 1), r(1, 2) * h), SIMD3(-r(2, 0) / far, -r(2, 1) / far, 1 - r(2, 2) * h / far)])
    }
    /// the same with the size and place it gets in the window
    static func shown(_ z: Double, _ t: Double) -> simd_double3x3 {
        let s = 1 + (fit - 1) * t; return simd_double3x3(rows: [SIMD3(s, 0, 0), SIMD3(0, s, up * t), SIMD3(0, 0, 1)]) * plane(z, t)
    }
    static func apply(_ m: simd_double3x3, _ x: Double, _ y: Double) -> CGPoint { let v = m * SIMD3(x, y, 1); return CGPoint(x: v.x / v.z, y: v.y / v.z) }
    /// point of the tilted deck -> the same point on the flat one, in key units from the top left corner
    static func flat(_ p: CGPoint, _ face: CGSize) -> CGPoint {
        let q = apply(shown(glass, 1).inverse, (p.x - face.width / 2) / mm, (face.height / 2 - p.y) / mm)
        return CGPoint(x: q.x * mm + face.width / 2, y: face.height / 2 - q.y * mm)
    }

    // ---------- the case with some keys down ----------
    private static func context(_ w: Int, _ h: Int) -> CGContext? {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    }
    private static func draw(_ im: CGImage) -> CGImage? { let g = context(im.width, im.height); g?.draw(im, in: CGRect(x: 0, y: 0, width: im.width, height: im.height)); return g?.makeImage() }
    private static var made: [Set<Int>: CGImage] = [:]
    static func picture(_ keys: Set<Int>) -> CGImage? {
        guard let p = pictures, !keys.isEmpty else { return pictures?.up }
        if let m = made[keys] { return m }
        guard let g = context(p.up.width, p.up.height) else { return p.up }
        let all = CGRect(x: 0, y: 0, width: g.width, height: g.height), z = Double(g.width) / wide, H = plane(0, 1), b = Board.now
        g.setBlendMode(.copy); g.draw(p.up, in: all)
        for i in keys {                     // the square around each key, exactly up to its neighbours
            let r = Studio.rect(i), x = (r.midX - b.face.width / 2) / mm, y = (b.face.height / 2 - r.midY) / mm, e = 9.9
            g.saveGState(); g.beginPath()
            g.addLines(between: [(-e, -e), (e, -e), (e, e), (-e, e)].map { let q = apply(H, x + $0.0, y + $0.1); return CGPoint(x: q.x * z + all.midX, y: q.y * z + all.midY) })
            g.clip(); g.draw(p.down, in: all); g.restoreGState()
        }
        if made.count > 5 { made = [:] }
        let m = g.makeImage(); made[keys] = m; return m
    }
}

/// draws the deck between straight and tipped back
struct TiltView: NSViewRepresentable {
    let on: Bool, k: CGFloat, wall: String, keys: Set<Int>, lamps: [NSColor], power: Double, photos: Photos
    let done: () -> Void                    // it is straight again
    func makeNSView(context: Context) -> V { V() }
    func updateNSView(_ v: V, context: Context) { v.done = done; v.show(self) }
    static func dismantleNSView(_ v: V, coordinator: ()) { v.stop() }

    final class V: FromTop {
        private struct Part { let layer: CALayer, size: CGSize, at: CGPoint, slot: Int, deep: Double }       // key units
        private let ground = CALayer(), front = CALayer(), back = CALayer(), all = CALayer()
        private var walls: [Part] = [], displays: [Part] = [], lights: [Part] = []
        private var k: CGFloat = 1, t = 0.0, speed = 0.0, goal = 0.0, last = 0.0, link: CADisplayLink?, now: TiltView?, deep: [Int: Double] = [:]
        var done: () -> Void = {}

        init() {
            super.init(frame: .zero); layer = all; wantsLayer = true; setAccessibilityElement(false)
            let b = Board.now, mid = CGPoint(x: b.face.width / 2, y: b.face.height / 2)
            for i in b.slots {
                let p = b.place(i).offsetBy(dx: b.pad.x, dy: b.pad.y), at = CGPoint(x: p.midX - mid.x, y: p.midY - mid.y), z = i == b.bar ? Tilt.bar : Tilt.glass
                // the clear edges of a key show a little more than its display
                if i != b.bar { let w = CALayer(); w.contentsRect = CGRect(x: 9 / 126, y: 9 / 126, width: 108 / 126, height: 108 / 126); walls.append(Part(layer: w, size: CGSize(width: 108, height: 108), at: at, slot: i, deep: z)) }
                displays.append(Part(layer: CALayer(), size: p.size, at: at, slot: i, deep: z))
            }
            for i in 0..<2 { lights.append(Part(layer: CALayer(), size: CGSize(width: 66, height: 8), at: CGPoint(x: b.pad.x + (i == 0 ? 51 : 429) - mid.x, y: b.pad.y + 291 - mid.y), slot: -1, deep: Tilt.lamp)) }
            front.contents = b.art
            ground.backgroundColor = NSColor(srgbRed: 0.02, green: 0.02, blue: 0.027, alpha: 1).cgColor; ground.cornerCurve = .continuous; ground.shadowColor = .black; ground.shadowOpacity = 0.55
            for l in [ground] + walls.map(\.layer) + displays.map(\.layer) + [front, back] + lights.map(\.layer) {
                l.delegate = Still.shared; l.allowsEdgeAntialiasing = true; l.minificationFilter = .trilinear; all.addSublayer(l)
            }
        }
        required init?(coder: NSCoder) { fatalError() }
        override func hitTest(_ p: NSPoint) -> NSView? { nil }

        func show(_ n: TiltView) {
            let old = now; now = n; k = n.k
            CATransaction.begin(); CATransaction.setDisableActions(true)
            if old?.wall != n.wall { for w in walls { w.layer.contents = GlassRoom.backdrop(n.wall, w.slot) } }
            if old?.keys != n.keys || old == nil {
                let im = Tilt.picture(n.keys)
                if old != nil, let was = back.contents { let a = CABasicAnimation(keyPath: "contents"); a.fromValue = was; a.toValue = im; a.duration = 0.07; back.add(a, forKey: "keys") }
                back.contents = im
            }
            for (i, l) in lights.enumerated() {
                let c = n.lamps[i]; l.layer.backgroundColor = c.cgColor; l.layer.cornerRadius = 4 * k
                l.layer.shadowColor = c.withAlphaComponent(1).cgColor; l.layer.shadowOpacity = Float(n.power); l.layer.shadowRadius = (3 + 8 * n.power) * k; l.layer.shadowOffset = .zero
            }
            if old == nil { pictures(); listen() }
            CATransaction.commit()
            goal = n.on ? 1 : 0
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { t = goal; speed = 0 }
            place(); start()
        }
        private func pictures() {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            for d in displays { d.layer.contents = now?.photos.now[d.slot] }
            CATransaction.commit()
        }
        /// only the one on the screen: SwiftUI makes a second one for VoiceOver
        private func listen() { if window != nil, let n = now { n.photos.onChange = { [weak self] in self?.pictures() } } }
        func stop() { if window != nil { Tilt.seen = -1 }; link?.invalidate(); link = nil; if window != nil { now?.photos.onChange = nil } }
        private var settled: Bool { abs(goal - t) < 0.0005 && abs(speed) < 0.005 && deep.allSatisfy { $0.value == (now?.keys.contains($0.key) == true ? 1 : 0) } }
        private func start() {
            guard window != nil else { return }              // the one for VoiceOver is always straight and must not say it is done
            if settled { t = goal; speed = 0; place(); if goal == 0 { DispatchQueue.main.async { [done] in done() } }; return }
            guard link == nil else { return }
            last = CACurrentMediaTime(); link = displayLink(target: self, selector: #selector(step)); link?.add(to: .main, forMode: .common)
        }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); if window != nil, now != nil { listen(); pictures(); start() } else { link?.invalidate(); link = nil } }
        @objc private func step() {
            let n = CACurrentMediaTime(); var d = min(0.05, n - last); last = n
            while d > 0 { let h = min(d, 0.004); speed += (130 * (goal - t) - 19 * speed) * h; t += speed * h; d -= h }        // a spring that just about overshoots
            for i in Board.now.slots { let to = now?.keys.contains(i) == true ? 1.0 : 0, v = deep[i] ?? 0; deep[i] = abs(to - v) < 0.05 ? to : v + (to - v) * 0.35 }
            place()
            if settled { link?.invalidate(); link = nil; start() }
        }
        private func place() {
            guard bounds.width > 0 else { return }
            CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
            if window != nil { Tilt.seen = t }
            let m = Tilt.mm * k, mid = CGPoint(x: bounds.midX, y: bounds.midY), v = max(0, min(1, t)), o = min(1, v / 0.55)
            func put(_ l: CALayer, _ w: CGFloat, _ h: CGFloat, _ H: simd_double3x3, _ at: CGPoint = .zero) {
                // the layer's points (y down, from its middle) -> mm on the plane -> screen -> points again
                let a = simd_double3x3(rows: [SIMD3(1 / m, 0, at.x * k / m), SIMD3(0, -1 / m, -at.y * k / m), SIMD3(0, 0, 1)]), b = simd_double3x3(rows: [SIMD3(m, 0, 0), SIMD3(0, -m, 0), SIMD3(0, 0, 1)])
                var q = b * H * a; q = q * (1 / q[2][2])
                var c = CATransform3DIdentity
                c.m11 = q[0][0]; c.m12 = q[0][1]; c.m14 = q[0][2]; c.m21 = q[1][0]; c.m22 = q[1][1]; c.m24 = q[1][2]; c.m41 = q[2][0]; c.m42 = q[2][1]
                l.bounds = CGRect(x: 0, y: 0, width: w * k, height: h * k); l.position = mid; l.transform = c
            }
            let f = Board.now.face, flat = Tilt.shown(0, t)
            put(ground, f.width - 8, f.height - 8, Tilt.shown(-10, t))
            ground.cornerRadius = (Board.now.corner - 4) * k; ground.shadowRadius = 26 * k; ground.shadowOffset = CGSize(width: 0, height: 20 * k)
            for p in walls + displays { put(p.layer, p.size.width, p.size.height, Tilt.shown(p.deep - Tilt.travel * (deep[p.slot] ?? 0), t), p.at) }
            for p in lights { put(p.layer, p.size.width, p.size.height, Tilt.shown(p.deep, t), p.at) }
            put(front, f.width, f.height, flat); front.opacity = Float(1 - max(0, v - 0.6) / 0.35)
            put(back, Tilt.wide * Tilt.mm, Tilt.tall * Tilt.mm, flat * Tilt.plane(0, 1).inverse); back.opacity = Float(o)
        }
    }
}
/// the tilted Neo with everything it depends on
struct TryNeo: View {
    @ObservedObject var s: Studio
    @ObservedObject var lamps: Lamps
    @ObservedObject var pressed: Pressed
    let k: CGFloat, done: () -> Void
    var body: some View {
        let l = [0, 1].map { TouchView.light(s, lamps, $0) }
        TiltView(on: s.trying, k: k, wall: Walls.slices(s.page.wall), keys: pressed.now, lamps: l.map { NSColor($0.fill) }, power: l[0].glow, photos: s.photosNow, done: done)
            .accessibilityElement(children: .contain)
            .accessibilityChildren { ForEach(s.page.items()) { it in
                Button("\(it.key.label ?? Kind.of(it.key).name), key \(it.slot + 1)") { s.press(it.slot, true); DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { s.press(it.slot, false) } }
            } }
    }
}
