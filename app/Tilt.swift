// Try: the deck in space. Render.swift draws it, on its displays lie the pictures GlassRoom takes for the real one, so both show
// exactly the same glass. You turn it with the mouse; it stays where you leave it, and a double click brings it back.
import SwiftUI
import QuartzCore
import simd

/// newest picture of every display of the deck, also of the empty keys
final class Photos { var now: [Int: CGImage] = [:] { didSet { onChange?() } }; var onChange: (() -> Void)? }
/// what is pressed right now, with the mouse or on the Neo itself
final class Pressed: ObservableObject { @Published var now: Set<Int> = [] }

enum Tilt {
    static let wide = 1.6                                  // the drawing is this much larger than the deck, so nothing is cut off when it turns
    static var pose = Pose(yaw: Pose.home.yaw, pitch: Pose.home.pitch, t: 0)       // on the screen right now
    static var goal = Pose.home { didSet { moved?() } }     // where the mouse wants it
    static var moved: (() -> Void)?
    static var seen: Double { shown ? pose.t : -1 }         // tests
    fileprivate(set) static var shown = false
    /// this model can be shown in space, and you want it
    static var can: Bool { Board.now.art != nil && GlassLayer.works && !Walls.calculated }
    static var works: Bool { can && Power.solid }
    /// mm the drawing shows
    static func span(_ b: Board) -> SIMD2<Double> { SIMD2(b.face.width, b.face.height) * wide / b.mm }

    /// point of the deck in space -> the same point on the flat one, in key units from the top left corner. z: how high above the face, else the top of the keys
    static func flat(_ p: CGPoint, _ b: Board, z: Double? = nil) -> CGPoint {
        let f = b.face, q = pose.flat(SIMD2((p.x - f.width / 2) / b.mm, (f.height / 2 - p.y) / b.mm), z ?? b.solid.top)
        return CGPoint(x: q.x * b.mm + f.width / 2, y: f.height / 2 - q.y * b.mm)
    }
    /// and the other way round
    static func shown(_ p: CGPoint, _ b: Board, z: Double? = nil) -> CGPoint {
        let f = b.face, q = pose.shown(SIMD3(Float((p.x - f.width / 2) / b.mm), Float((f.height / 2 - p.y) / b.mm), Float(z ?? b.solid.top)))
        return CGPoint(x: q.x * b.mm + f.width / 2, y: f.height / 2 - q.y * b.mm)
    }

    // ---------- turning it ----------
    private static var from = Pose.home
    static func grab() { from = goal }
    /// d: way of the mouse in points. Past the end it gets heavy, and let go it returns to where it can stay
    static func drag(_ d: CGSize, free: Bool = true) {
        func soft(_ v: Double, _ r: ClosedRange<Double>) -> Double { let c = min(max(v, r.lowerBound), r.upperBound); return free ? c + (v - c) * 0.22 : c }
        goal.yaw = soft(from.yaw + d.width * 0.32, -48...48); goal.pitch = soft(from.pitch - d.height * 0.32, -28...58)
    }
    static func reset() { goal = .home }
}

/// draws the deck between straight and in space
struct TiltView: NSViewRepresentable {
    let on: Bool, keys: Set<Int>, lamps: [[SIMD4<Float>]], glow: Double, photos: Photos
    var turned: [Double] = [], pushed: Set<Int> = []          // the dials: degrees, and which are down
    let done: () -> Void                    // it is straight again
    func makeNSView(context: Context) -> V { V() }
    func updateNSView(_ v: V, context: Context) { v.done = done; v.show(self) }
    static func dismantleNSView(_ v: V, coordinator: ()) { v.stop() }

    final class V: FromTop {
        private let metal = CAMetalLayer()
        private var t = Spring(), yaw = Spring(Tilt.goal.yaw), pitch = Spring(Tilt.goal.pitch), deep: [Double] = [], down: [Double] = [], angle: [Double] = []
        private var solid = Board.now.solid, board = Board.now
        private var last = 0.0, link: CADisplayLink?, now: TiltView?, fresh = false          // fresh: something other than the pose is new
        private var took: [Double] = [], slow = 0, late = false                             // late: something else keeps the graphics chip busy, so this time it is drawn simply
        private var textures: [Int: (CGImage, MTLTexture)] = [:]
        var done: () -> Void = {}
        /// moves to its goal and only just overshoots
        struct Spring {
            var at: Double, speed = 0.0; init(_ a: Double = 0) { at = a }
            mutating func step(_ to: Double, _ dt: Double, _ k: Double, _ c: Double) { var d = dt; while d > 0 { let h = min(d, 0.004); speed += (k * (to - at) - c * speed) * h; at += speed * h; d -= h } }
            func still(_ to: Double, _ e: Double) -> Bool { abs(to - at) < e && abs(speed) < e * 10 }
        }

        init() {
            super.init(frame: .zero)
            metal.device = Render.shared?.device; metal.pixelFormat = Render.format; metal.isOpaque = false; metal.framebufferOnly = true; metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
            metal.presentsWithTransaction = true; metal.delegate = Still.shared      // together with the window, so nothing flashes when it takes over from Edit
            layer = metal; wantsLayer = true; setAccessibilityElement(false); deep = [Double](repeating: 0, count: Board.now.keys); down = [Double](repeating: 0, count: Board.now.dials)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func hitTest(_ p: NSPoint) -> NSView? { nil }

        func show(_ n: TiltView) {
            if board !== Board.now {          // another model
                board = Board.now; solid = board.solid; textures = [:]; now = nil
                deep = [Double](repeating: 0, count: board.keys); down = [Double](repeating: 0, count: board.dials); angle = n.turned
            }
            if angle.count != n.turned.count { angle = n.turned }
            let o = now; now = n          // Wave Link tells about its sound 20 times a second: draw only what looks different
            if o == nil || o!.on != n.on || o!.keys != n.keys || o!.lamps != n.lamps || o!.glow != n.glow || o!.turned != n.turned || o!.pushed != n.pushed { fresh = true }
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { jump() }
            wake()
        }
        private var to: Double { now?.on == true ? 1 : 0 }
        private func jump() { t = Spring(to); yaw = Spring(Tilt.goal.yaw); pitch = Spring(Tilt.goal.pitch) }
        private var settled: Bool {
            t.still(to, 0.0005) && yaw.still(Tilt.goal.yaw, 0.01) && pitch.still(Tilt.goal.pitch, 0.01) && deep.enumerated().allSatisfy { $1 == (now?.keys.contains($0) == true ? 1 : 0) } && down.enumerated().allSatisfy { $1 == (now?.pushed.contains($0) == true ? 1 : 0) } && angle == now?.turned ?? []
        }
        /// only the one in the window: SwiftUI makes a second one for VoiceOver
        private func wake() {
            guard window != nil, now != nil else { return }
            Tilt.shown = true
            if !settled || fresh { if link == nil { took = []; slow = 0; draw(); last = CACurrentMediaTime(); link = displayLink(target: self, selector: #selector(step)); if Power.low { link?.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60) }; link?.add(to: .main, forMode: .common) } }
        }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil {
                now?.photos.onChange = { [weak self] in self?.fresh = true; self?.wake() }; Tilt.moved = { [weak self] in self?.wake() }
                wake()
            } else { link?.invalidate(); link = nil }
        }
        override func layout() { super.layout(); fresh = true; if window != nil { draw(); wake() } }
        override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); fresh = true; wake() }
        func stop() { if window != nil { Tilt.shown = false; Tilt.moved = nil; now?.photos.onChange = nil }; link?.invalidate(); link = nil }

        @objc private func step() {
            let n = CACurrentMediaTime(), d = min(0.05, n - last); last = n
            t.step(to, d, 130, 19); yaw.step(Tilt.goal.yaw, d, 260, 29); pitch.step(Tilt.goal.pitch, d, 260, 29)
            func near(_ a: inout Double, _ g: Double, _ e: Double) { a = abs(g - a) < e ? g : a + (g - a) * min(1, d * 26) }
            for i in deep.indices { near(&deep[i], now?.keys.contains(i) == true ? 1 : 0, 0.04) }
            for i in down.indices { near(&down[i], now?.pushed.contains(i) == true ? 1 : 0, 0.04) }
            for i in angle.indices { near(&angle[i], now?.turned[i] ?? 0, 0.4) }
            if settled { jump() }
            draw()
            if settled && !fresh { link?.invalidate(); link = nil; if to == 0 { DispatchQueue.main.async { [done] in done() } } }
        }
        private func draw() {
            guard let r = Render.shared, let n = now, bounds.width > 1 else { return }
            let light = Power.low || late, z = min(window?.backingScaleFactor ?? 2, light ? 1.5 : 4), size = CGSize(width: (bounds.width * z).rounded(), height: (bounds.height * z).rounded())
            if metal.drawableSize != size { metal.drawableSize = size; metal.contentsScale = z }
            guard let d = metal.nextDrawable(), let c = r.queue.makeCommandBuffer() else { return }
            fresh = false
            for (i, im) in n.photos.now where textures[i]?.0 !== im { if let x = r.texture(im) { textures[i] = (im, x) } }
            var s = Render.State(); s.light = light
            s.pose = Pose(yaw: yaw.at, pitch: pitch.at, t: t.at).of(solid); s.turned = angle; s.pushed = down; s.finish = Render.finish; s.deep = deep; s.lamps = n.lamps; s.glow = n.glow
            s.span = Tilt.span(Board.now); Tilt.pose = s.pose
            r.draw(Board.now, s, textures.mapValues { $0.1 }, to: d.texture, c)
            if !light, Prefs.shared.power != .full { c.addCompletedHandler { [weak self] x in let ms = (x.gpuEndTime - x.gpuStartTime) * 1000; DispatchQueue.main.async { self?.took(ms) } } }
            c.commit(); c.waitUntilScheduled(); d.present()
        }
        private func took(_ ms: Double) {
            took.append(ms); guard took.count >= 12 else { return }
            slow = took.sorted()[6] > Power.most * 1.4 ? slow + 1 : 0        // twice in a row: at the start of a movement the chip still runs slowly
            if slow > 1, !late { late = true; fresh = true; log("3D: drawn simply for now, the graphics chip is busy") }
            took = []
        }
    }
}
/// the deck in space with everything it depends on
struct TryNeo: View {
    @ObservedObject var s: Studio
    @ObservedObject var lamps: Lamps
    @ObservedObject var pressed: Pressed
    @ObservedObject var knobs: Knobs
    let k: CGFloat, done: () -> Void
    var body: some View {
        let f = Board.now.face, l = [0, 1].map { TouchView.light(s, lamps, $0) }, power = s.store.layout.lights ?? Layout.lights
        let along = [0, 1].map { i -> [SIMD4<Float>] in
            if s.page.touch.color == "match", let c = lamps.strips?[i], !c.isEmpty { return c.map { TryNeo.linear($0, 0.3 + 0.7 * power) } }
            let c = NSColor(l[i].fill).usingColorSpace(.sRGB) ?? .black; return [TryNeo.linear([c.redComponent, c.greenComponent, c.blueComponent], c.alphaComponent)]
        }
        TiltView(on: s.trying && Tilt.works, keys: pressed.now, lamps: along, glow: l[0].glow, photos: s.photosNow, turned: knobs.angle, pushed: Set(knobs.down.indices.filter { knobs.down[$0] }), done: done)
            .frame(width: f.width * k * Tilt.wide, height: f.height * k * Tilt.wide)
            .accessibilityElement(children: .contain)
            .accessibilityChildren {
                ForEach(0..<Board.now.dials, id: \.self) { i in let kind = Knob.of(s.page.knob(i))
                    Button("Dial \(i + 1), \(kind.name)") { s.deck.dial(.tap(i)) }.accessibilityAdjustableAction { d in s.deck.dial(.turn(i, d == .increment ? 1 : -1)) } }
                ForEach(s.page.items()) { it in
                Button("\(it.key.label ?? Kind.of(it.key).name), key \(it.slot + 1)") { s.press(it.slot, true); DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { s.press(it.slot, false) } }
            } }
    }
    /// a color as it adds up like light
    private static func linear(_ c: [Double], _ a: Double) -> SIMD4<Float> { let v = c.map { Float(pow(max(0, $0 * a + 0.03 * (1 - a)), 2.2)) }; return SIMD4(v[0], v[1], v[2], 1) }
}
