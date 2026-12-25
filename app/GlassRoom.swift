// Draws every key with live Liquid Glass. Scene = one button (glass, light, contents); the window shows scenes directly,
// GlassRoom holds a whole deck of them in a window far outside the screen and photographs it for the device.
import AppKit
import SwiftUI

/// everything one button looks like right now. Lengths in key units: a key is 96, the next one starts 126 further
struct SceneInput: Equatable {
    enum Form { case tile, tall, bar, strip }
    var form = Form.tile, look = GlassLook(), pane = Pane(), image: CGImage?, fill = "#f8f8f8"
    var near: [CGPoint] = []                // neighbours this drop flows into (offsets in units)
    var hidden = false                      // its glass is drawn by the neighbour it has merged with
    var ripple = -1.0, voice = 0.0, turn = 0.0, glass = true
    var strip: [KnobFace] = []              // the fields of the touch strip
    var below = ""                          // wallpaper under the glass
    var icon: CGImage?, named = 0           // an app's icon instead of glass, or your own one, which may lie on glass; its name: 1 below it, -1 above it
    var over: CGImage?                      // a visitor on the upper key of the volume (add-ons)
    var badge = ""                          // another device hands the app over: which kind
    static func == (a: SceneInput, b: SceneInput) -> Bool {
        guard a.strip == b.strip else { return false }
        return a.form == b.form && a.look == b.look && a.pane == b.pane && a.image === b.image && a.fill == b.fill && a.near == b.near && a.hidden == b.hidden
            && a.ripple == b.ripple && a.voice == b.voice && a.turn == b.turn && a.glass == b.glass && a.below == b.below
            && a.icon === b.icon && a.named == b.named && a.badge == b.badge && a.over === b.over
    }
}

final class SceneLayer: CALayer {
    fileprivate let top = CALayer(), guest = CALayer()
    private var glass = GlassLayer()
    private let shade = CALayer(), hole = CAShapeLayer(), clip = CALayer(), fill = CALayer(), glow = CAGradientLayer(), ring = CAGradientLayer(), edge = CAGradientLayer()
    fileprivate let art = CALayer(), frame2 = CALayer(), badge = CALayer()        // an app's icon, cut by frame2 when the glass is rounder
    private var last: (SceneInput, CGFloat)?, strip: StripLayer?
    override init() {
        super.init()
        shade.mask = hole; hole.fillRule = .evenOdd; shade.shadowColor = .black
        clip.masksToBounds = true; clip.cornerCurve = .continuous
        for g in [glow, ring, edge] { g.type = .radial; g.startPoint = CGPoint(x: 0.5, y: 0.5); g.endPoint = CGPoint(x: 1, y: 1) }
        top.contentsGravity = .resize; top.minificationFilter = .trilinear; top.magnificationFilter = .linear
        art.contentsGravity = .resize; art.minificationFilter = .trilinear; badge.contentsGravity = .resize; badge.minificationFilter = .trilinear; frame2.cornerCurve = .continuous
        frame2.addSublayer(art)
        for l in [shade, glass, frame2, clip, top, badge, guest] { addSublayer(l) }
        for l in [fill, edge, glow, ring] { clip.addSublayer(l) }
        for l in [shade, hole, clip, fill, glow, ring, edge, top, glass, art, frame2, badge, guest] { l.delegate = Still.shared }
    }
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }

    static func rect(_ i: SceneInput) -> CGRect {
        let p = i.pane
        switch i.form {
        case .strip: return Board.now.strip
        case .bar: return CGRect(x: 9, y: 8, width: 224, height: 42)
        case .tall:
            let z = min(1.1, i.look.size), w = min(96, p.w / 3 * z), h = min(220, p.h / 3 * 222 / 225), y = 111 + (p.cy - 338) / 3 * 222 / 225
            return CGRect(x: 48 - w / 2, y: y - h / 2, width: w, height: h)
        case .tile: let s = min(96, p.s * 96 / 144 * i.look.size); return CGRect(x: 48 - s / 2, y: 48 - s / 2, width: s, height: s)
        }
    }
    /// where the icon of an app is: exactly where the glass would be, smaller and moved when a name stands next to it
    static func body(_ i: SceneInput) -> CGRect {
        let r = rect(i)
        guard i.icon != nil, i.named != 0 else { return r }
        let s = r.width * 0.74, y = 48 + (i.named > 0 ? -12 : 9) * r.width / 78.7
        return CGRect(x: 48 - s / 2, y: y - s / 2, width: s, height: s)
    }
    static func radius(_ i: SceneInput, _ r: CGRect) -> CGFloat { min(r.width, r.height) / 2 * (i.form == .tile ? max(0.02, min(1, i.look.round)) : max(0.02, min(1, i.look.round * (i.form == .tall ? 1.98 : 1.66)))) }

    func show(_ i: SceneInput, unit u: CGFloat) {
        if i.form == .strip {
            if strip == nil { let s = StripLayer(); sublayers?.forEach { $0.isHidden = true }; addSublayer(s); strip = s }
            strip!.show(i, unit: u); return
        }
        if let l = last, l.0 == i, l.1 == u { return }
        let stale = last.map { $0.0.below != i.below } ?? false
        last = (i, u)
        CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
        if stale { let n = GlassLayer(); n.delegate = Still.shared; replaceSublayer(glass, with: n); glass = n }      // macOS sometimes keeps bending the old wallpaper
        let r0 = SceneLayer.body(i), rad = SceneLayer.radius(i, r0) * u
        func px(_ r: CGRect) -> CGRect { CGRect(x: r.minX * u, y: r.minY * u, width: r.width * u, height: r.height * u) }
        let r = px(r0)
        // glass, with room around it for neighbours
        var look = i.look
        if i.voice > 0 { look.glow = min(1, look.glow + i.voice * 0.9); look.light *= 1 + i.voice; look.bend *= 1 + 0.7 * i.voice }
        glass.isHidden = i.hidden || !i.glass
        let m: CGFloat = i.near.isEmpty ? 30 : max(140, Board.now.dx + 14)
        let whole = CGRect(x: -m, y: -m, width: (i.form == .bar ? 248 : 96) + 2 * m, height: (i.form == .bar ? 58 : i.form == .tall ? 222 : 96) + 2 * m)
        glass.frame = px(whole)
        if i.glass {
            var shapes = [GlassShape(rect: r.offsetBy(dx: m * u, dy: m * u), radius: rad)]
            let rest = { let s = 78.7 * i.look.size; return CGRect(x: 48 - s / 2, y: 48 - s / 2, width: s, height: s) }()
            for n in i.near { shapes.append(GlassShape(rect: px(rest.offsetBy(dx: n.x + m, dy: n.y + m)), radius: rest.width / 2 * i.look.round * u)) }
            glass.show(look, unit: u, shapes, melt: i.near.isEmpty ? 0 : max(0, min(1.2, i.pane.lift)) * 100 * u, turn: i.turn)
        }
        // shadow only around the glass, never below it
        let path = outline(r, rad)
        let around = CGMutablePath(); around.addRect(px(whole)); around.addPath(path)
        hole.path = around
        shade.isHidden = i.hidden || look.shadow <= 0 || !(i.glass || i.icon != nil)
        shade.shadowPath = path; shade.shadowOpacity = Float(min(1, look.shadow * (1 + 0.6 * i.pane.lift))); shade.shadowRadius = (4 + 5 * look.shadow) * u; shade.shadowOffset = CGSize(width: 0, height: (1.5 + 3 * look.shadow) * u)
        // an app: its icon has the outline of Apple's icons, like the glass. A rounder glass rounds it too
        frame2.isHidden = i.icon == nil; art.contents = i.icon
        if i.icon != nil {
            let round = i.look.round > GlassLook().round + 0.01, w = r.width / Apps.body, o = round ? CGPoint(x: r.width / 2, y: r.height / 2) : CGPoint(x: r.midX, y: r.midY)
            frame2.frame = round ? r : bounds; frame2.masksToBounds = round; frame2.cornerRadius = round ? min(rad, r.width / 2) : 0
            art.frame = CGRect(x: o.x - w / 2, y: o.y - w / 2, width: w, height: w)
        }
        badge.isHidden = i.badge.isEmpty; if !i.badge.isEmpty { badge.contents = Apps.shared.badge(drawn: i.badge); let s = r0.width * 0.29; badge.frame = px(CGRect(x: r0.maxX - s * 0.93, y: r0.maxY - s * 0.93, width: s, height: s)) }
        // light and level inside the glass
        clip.frame = r; clip.cornerRadius = min(rad, r.width / 2, r.height / 2)
        fill.isHidden = i.form != .tall
        if i.form == .tall { let h = r.height * max(0, min(1, i.pane.level)); fill.frame = CGRect(x: 0, y: r.height - h, width: r.width, height: h); fill.backgroundColor = glass.hexColor(i.fill, 1) }
        let lit = max(0, min(1, i.pane.lit))
        glow.isHidden = lit <= 0; glow.frame = clip.bounds
        glow.colors = i.icon != nil && !i.glass ? [CGColor(gray: 0, alpha: 0.24 * lit), CGColor(gray: 0, alpha: 0.24 * lit)] : [CGColor(gray: 1, alpha: 0.24 * lit), CGColor(gray: 1, alpha: (i.pane.on ? 0.24 : 0.05) * lit)]      // on: chosen, lit right to its edge. A pressed icon gets darker, as on the home screen
        edge.isHidden = look.glow <= 0 || i.hidden || !i.glass; edge.frame = clip.bounds.insetBy(dx: -r.width * 0.12, dy: -r.height * 0.12)
        edge.colors = [0, 0, 0.3 * look.glow, 0.75 * look.glow].map { CGColor(gray: 1, alpha: $0) }; edge.locations = [0, 0.4, 0.75, 1]
        ring.isHidden = i.ripple < 0 || i.ripple >= 1
        if !ring.isHidden {
            let d = max(r.width, r.height) * 1.5, t = 1 - pow(1 - i.ripple, 2), a = 0.75 * i.look.ripple * (1 - i.ripple)
            ring.frame = CGRect(x: (r.width - d) / 2, y: (r.height - d) / 2, width: d, height: d)
            ring.colors = [0, a * 0.25, a, 0].map { CGColor(gray: 1, alpha: $0) }
            ring.locations = [max(0, t - 0.32), max(0.01, t - 0.1), max(0.02, t), min(1, t + 0.07)].map { NSNumber(value: $0 * 0.72) }
        }
        // what the engine draws, growing along with the glass
        top.contents = i.image; top.isHidden = i.image == nil
        guest.contents = i.over; guest.isHidden = i.over == nil; guest.frame = px(CGRect(x: 0, y: 0, width: 96, height: 96))
        switch i.form {
        case .strip: break
        case .bar: top.frame = px(CGRect(x: 5, y: 4, width: 232, height: 50))
        case .tile: let s = 96 * i.pane.k * min(1.15, 0.4 + 0.6 * i.look.size); top.frame = px(CGRect(x: 48 - s / 2, y: 48 - s / 2, width: s, height: s))
        case .tall:          // the engine draws the symbol for the resting slider; it keeps its distance to the lower end
            let z = r0.width / (154.88 / 3), c0 = 126 + (338.0 + 255.2 - 0.656 * 154.88 - 388) / 3, c = r0.maxY - 0.656 * r0.width
            top.frame = px(CGRect(x: 48 - 48 * z, y: c - (c0 - 126) * z, width: 96 * z, height: 96 * z))
        }
    }
}

/// things that move by themselves
final class Alive: ObservableObject {
    @Published var owner = ""            // pressed key that flows into its neighbours
    var knobs = Knobs()
    var voice = 0.0, voiceAt = "", album: String?, ripples: [String: Date] = [:]
    static let rippleTime = 0.55
    func ripple(_ k: String) -> Double { ripples[k].map { -$0.timeIntervalSinceNow / Alive.rippleTime }.flatMap { $0 < 1 ? $0 : nil } ?? -1 }
    var moving: Bool { ripples.values.contains { -$0.timeIntervalSinceNow < Alive.rippleTime + 0.05 } }
    /// light from the left in the morning, from above at noon, from the right in the evening
    static func sun(_ d: Date = Date()) -> Double {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d), h = Double(c.hour!) + Double(c.minute!) / 60
        return (h >= 6 && h <= 20 ? (h - 13) / 7 * 80 : ((h > 20 ? h - 20 : h + 4) / 10 - 0.5) * -80).rounded()
    }
    /// strongest colour of a cover, bright enough for glass
    static func color(_ path: String) -> String? {
        guard !path.isEmpty, let im = Glass.load(path) else { return nil }
        let g = Glass.context(12, 12); g.draw(im, in: CGRect(x: 0, y: 0, width: 12, height: 12))
        let p = g.data!.bindMemory(to: UInt8.self, capacity: 576)
        var sum = [0.0, 0, 0], w = 0.0001
        for i in 0..<144 { let c = (0..<3).map { Double(p[i * 4 + $0]) / 255 }, s = pow(c.max()! - c.min()!, 1.5) + 0.01; for k in 0..<3 { sum[k] += c[k] * s }; w += s }
        let c = sum.map { $0 / w }, m = max(c.max()!, 0.05)
        return "#" + c.map { String(format: "%02x", Int(min(1, $0 / m * 0.9) * 255)) }.joined()
    }
}

/// one of your own icons on a key
func wear(_ i: inout SceneInput, _ icon: Icon, _ image: CGImage?, _ k: Key?) {
    i.icon = image; i.glass = icon.onGlass; i.look = icon.look(on: i.look)
    i.named = (k?.label ?? "").isEmpty ? 0 : k?.labelAt == "top" ? -1 : 1
}

extension Layout {
    /// glass that can melt with its neighbours: not the icon of an app, and only in its full size
    private func drop(_ k: Key?) -> Bool { k.map { k in !Kind.of(k).tall && Apps.face(k).map { $0.glass && (k.label ?? "").isEmpty } ?? true && Icons.face(k).map { $0.glass && $0.icon.look == nil && $0.icon.worn != .dark && (k.label ?? "").isEmpty } ?? true } ?? false }
    func look(_ p: Page, _ slot: Int?) -> GlassLook { (slot.flatMap { $0 < Board.now.keys ? p.slots[p.top($0)]?.glass : nil }) ?? p.glass ?? glass ?? GlassLook() }
    /// the same answer for the Neo and the window
    func scene(_ p: Page, _ slot: Int, _ faces: Faces, _ a: Alive) -> SceneInput {
        let b = Board.now
        var i = SceneInput()
        if slot == b.bar, b.dials > 0 {
            i.form = .strip; i.below = Walls.slices(p.wall); i.look = look(p, nil); i.strip = a.knobs.faces(self, p)
            if i.look.album, i.look.tint == nil, let c = a.album { i.look.tint = c; i.look.tintAmount = 0.2 }
            if i.look.voice { i.voice = (a.voice * 40).rounded() / 40 }
            if i.look.sun { i.turn = Alive.sun() }
            return i
        }
        let k = slot < b.keys ? p.slots[slot] : nil, tall = k.map { Kind.of($0).tall } ?? false, f = faces.now["\(p.id)-\(tall ? slot + b.cols : slot)"]
        i.form = slot == b.bar ? .bar : tall ? .tall : .tile; i.below = Walls.slices(p.wall)
        i.look = look(p, slot); i.pane = f?.glass ?? Pane(); i.image = f?.image
        if tall { i.fill = k?.tint ?? "#f8f8f8" } else if let t = k?.tint { i.look.tint = t; i.look.tintAmount = 0.8 }
        if tall { i.over = faces.now["\(p.id)-\(slot)"].flatMap { $0.guest ? $0.image : nil } } else if k == nil, f?.guest == true { i.glass = false }          // an empty key has no glass, only its visitor
        if let k, let f = Apps.face(k) {
            i.icon = f.image; i.glass = f.glass
            i.named = (k.label ?? "").isEmpty ? 0 : k.labelAt == "top" ? -1 : 1
        } else if let k, let f = Icons.face(k) { wear(&i, f.icon, f.image, k) }
        if let k, k.press != nil, let app = Apps.opens(k) { i.badge = Apps.shared.badge(app) ?? "" }
        if i.look.album, i.look.tint == nil, let c = a.album { i.look.tint = c; i.look.tintAmount = 0.2 }
        if i.look.voice, slot == b.bar || (a.voiceAt.isEmpty ? k?.kind == "dictate" : a.voiceAt == "p\(p.id)-\(slot)") || k?.glass != nil { i.voice = (a.voice * 40).rounded() / 40 }
        if i.look.sun { i.turn = Alive.sun() }
        if i.look.ripple > 0 { i.ripple = a.ripple("\(p.id)-\(slot)") }
        guard i.look.merge, slot < b.keys, drop(k) else { return i }
        // merging drops: a pressed key reaches for its neighbours; those let it draw their glass
        func lift(_ s: Int) -> Double { faces.now["\(p.id)-\(s)"]?.glass?.lift ?? 0 }
        func around(_ s: Int) -> [Int] { (0..<b.keys).filter { n in b.besides(n, s) && drop(p.slots[n]) && p.slots[n]?.tint == k?.tint && p.slots[n]?.glass == k?.glass } }
        let owner = (0..<b.keys).first { drop(p.slots[$0]) && lift($0) > 0.03 && look(p, $0).merge }
        if owner == slot { i.near = around(slot).map { n -> CGPoint in let x = b.dx * CGFloat(b.col(n) - b.col(slot)), y = CGFloat(126 * (b.row(n) - b.row(slot))); return CGPoint(x: x, y: y) } }
        else if let o = owner, lift(slot) <= 0.03, around(o).contains(slot) { i.hidden = true }
        return i
    }
}

/// counts from the top left; macOS turns its layer accordingly
class FromTop: NSView { override var isFlipped: Bool { true } }

/// a scene in the app's window
struct SceneView: NSViewRepresentable {
    let input: SceneInput, unit: CGFloat
    final class V: FromTop {
        let scene = SceneLayer()
        override init(frame: NSRect) { super.init(frame: frame); let l = CALayer(); l.addSublayer(scene); layer = l; wantsLayer = true }
        required init?(coder: NSCoder) { fatalError() }
        override func hitTest(_ p: NSPoint) -> NSView? { nil }
    }
    func makeNSView(context: Context) -> V { V(frame: .zero) }
    func updateNSView(_ v: V, context: Context) { v.scene.show(input, unit: unit) }
}

/// the deck made of glass, outside the screen. Belongs to one model; another one gets a new room
final class GlassRoom {
    private let board = Board.now, u: CGFloat, W: CGFloat, H: CGFloat          // u: points per key unit
    private var closed = false
    static var blind = ENV["NEO_BLIND"] != nil              // tests: as if the display was asleep
    private final class OffWindow: NSWindow { override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { r } }
    private let window: NSWindow, root = CALayer(), walls: [CALayer], old: [CALayer], scenes: [SceneLayer], bits: [CALayer]
    private let q = DispatchQueue(label: "glass room", qos: .userInteractive)
    private let layout: () -> (Layout, Page), faces: Faces, alive: Alive, out: (Int, Int, CGImage) -> Void
    private var shown: [Int: (SceneInput?, String)] = [:], wall = "", fadeAt = Date.distantPast, count = 0, busy = false, again = false, misses = 0, page = -1
    private var plain: [Int: SceneInput] = [:]           // keys currently shown without live glass
    private var moved = -1                               // the frame of a moving wallpaper under the glass, -1 for a still one
    /// pictures arrive: false while the display sleeps
    var live: Bool { misses <= 3 }
    private(set) var times: [Double] = []

    init?(faces: Faces, alive: Alive, layout: @escaping () -> (Layout, Page), out: @escaping (Int, Int, CGImage) -> Void) {
        guard GlassLayer.works else { return nil }
        self.faces = faces; self.alive = alive; self.layout = layout; self.out = out
        u = CGFloat(Double(ENV["NEO_UNIT"] ?? "") ?? 2); W = board.width * u; H = board.height * u
        let n = board.slots
        window = OffWindow(contentRect: NSRect(x: 0, y: 0, width: W, height: H), styleMask: .borderless, backing: .buffered, defer: false)
        walls = n.map { _ in CALayer() }; old = n.map { _ in CALayer() }; scenes = n.map { _ in SceneLayer() }; bits = (0..<6).map { _ in CALayer() }
        window.isReleasedWhenClosed = false; window.ignoresMouseEvents = true; window.hasShadow = false; window.isExcludedFromWindowsMenu = true
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]; window.animationBehavior = .none; window.setAccessibilityElement(false)
        window.backgroundColor = .black; window.colorSpace = .sRGB        // our pictures are sRGB: otherwise macOS converts every one of them for the monitor
        let v = FromTop(frame: window.contentView!.bounds); root.backgroundColor = .black; v.layer = root; v.wantsLayer = true; window.contentView = v
        for i in n {
            let p = board.place(i), m: CGFloat = i == board.bar ? 0 : 15
            for l in [walls[i], old[i]] { l.frame = CGRect(x: (p.minX - m) * u, y: (p.minY - m) * u, width: (p.width + 2 * m) * u, height: (p.height + 2 * m) * u); l.delegate = Still.shared; root.addSublayer(l) }
            old[i].opacity = 0
        }
        for i in n { let p = board.place(i); scenes[i].frame = CGRect(x: p.minX * u, y: p.minY * u, width: p.width * u, height: p.height * u); scenes[i].delegate = Still.shared; root.addSublayer(scenes[i]) }
        for (n, b) in bits.enumerated() { b.frame = CGRect(x: CGFloat(n) * 8, y: H - 8, width: 8, height: 8); b.delegate = Still.shared; root.addSublayer(b) }
        park(); window.orderBack(nil)
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.park(); self?.refresh(all: true) }
        window.displayIfNeeded(); CATransaction.flush()
        let t0 = Date(); var ok = false
        while !ok && -t0.timeIntervalSinceNow < 1.5 { ok = !GlassRoom.blind && Shot.of(window) != nil; if !ok { RunLoop.current.run(until: Date().addingTimeInterval(0.03)) } }
        log("glass room: \(ok ? "ready" : "no picture") after \(Int(-t0.timeIntervalSinceNow * 1000)) ms")
        // started while the display sleeps, which an update does when nobody is there: the pictures come once it is on again
        if !ok, GlassRoom.blind || CGDisplayIsAsleep(CGMainDisplayID()) != 0 || CommandLine.arguments.contains("--quiet") { misses = 4 }
        else if !ok { window.orderOut(nil); return nil }
    }
    func photo(_ path: String) { if let i = Shot.of(window) { Glass.save(i, path); print("ROOM \(i.width)x\(i.height) marker \(String(describing: read(i))) want \(count)") } }      // tests
    /// another model is there: this room's pictures no longer fit
    func close() { closed = true; window.orderOut(nil) }
    private func park() { window.setFrameOrigin(NSPoint(x: (NSScreen.screens.map(\.frame.minX).min() ?? 0) - 4000, y: 0)) }

    /// something changed: take new pictures of the keys concerned. While one is being taken, the newest state waits
    func refresh(all: Bool = false) {
        if closed { return }
        if all { shown = [:] }
        if busy { again = true; return }
        let (lay, p) = layout(), dir = Walls.slices(p.wall), fading = -fadeAt.timeIntervalSinceNow < 1.2
        if page != p.id { shown = [:] }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        var every = false
        if let f = Motion.shared.frame, Motion.shared.runs(p.wall) {         // a wallpaper that moves: each frame under every key
            if f.n != moved { for i in board.slots { walls[i].contents = f.backdrops[i]; old[i].opacity = 0 }; moved = f.n; every = true }
            wall = dir
        } else if moved >= 0 { moved = -1; wall = "" }       // it stopped: back to the still picture
        if moved >= 0 {
        } else if dir != wall {
            let soft = !wall.isEmpty && page == p.id           // the sun moved on: fade. Another page: at once
            for i in board.slots { old[i].contents = soft ? walls[i].contents : nil; old[i].opacity = soft ? 1 : 0; walls[i].contents = GlassRoom.backdrop(dir, i) }
            wall = dir; fadeAt = soft ? Date() : .distantPast; shown = [:]
        } else if fading || old[0].opacity > 0 {
            let a = max(0, 1 + fadeAt.timeIntervalSinceNow / 1.1); for o in old { o.opacity = Float(a) }; shown = [:]
        }
        page = p.id
        var dirty: [Int] = []
        for i in board.slots {
            let empty = i < board.keys && p.slots[i] == nil && !(faces.now["\(p.id)-\(i)"]?.guest == true && p.top(i) == i), s: SceneInput? = empty ? nil : { var x = lay.scene(p, i, faces, alive); if old[0].opacity > 0 { x.below += "~" }; return x }()
            if !every, let l = shown[i], l.0 == s { continue }
            shown[i] = (s, dir); dirty.append(i)
            if let s, s.form == .tall { dirty.append(i + board.cols) }
            if let s, !s.near.isEmpty { dirty += (0..<board.keys).filter { board.besides($0, i) } }
            scenes[i].isHidden = s == nil
            if let s {
                if !s.near.isEmpty { root.insertSublayer(scenes[i], above: old.last!) }       // below its neighbours' icons, or it bends them
                scenes[i].show(s, unit: u)
            }
        }
        if dirty.isEmpty { CATransaction.commit(); return next() }
        count = (count + 1) % 64
        for (n, b) in bits.enumerated() { b.backgroundColor = CGColor(gray: count >> n & 1 == 1 ? 1 : 0, alpha: 1) }
        CATransaction.commit(); CATransaction.flush()
        busy = true
        let want = count, id = p.id, t0 = Date(), slots = Set(dirty).sorted()
        q.async { [self] in
            var im: CGImage?
            while -t0.timeIntervalSinceNow < (misses > 3 ? 0.02 : 0.15) { if !GlassRoom.blind, let x = Shot.of(window), read(x) == want { im = x; break }; usleep(1500) }
            if let im {
                if misses > 3 { log("glass room: live again") }
                misses = 0
                let z = CGFloat(im.width) / W * u
                for i in slots { let r = board.place(i); if let c = im.cropping(to: CGRect(x: r.minX * z, y: r.minY * z, width: r.width * z, height: r.height * z)) { out(id, i, c) } }
            } else { misses += 1; if misses == 4 { log("glass room: no new pictures (display asleep?)") } }
            let dt = -t0.timeIntervalSinceNow
            DispatchQueue.main.async { [self] in
                if closed { return }
                busy = false; times.append(dt); if times.count > 300 { times.removeFirst(100) }
                if im == nil { for i in slots { shown[i] = nil }; if misses > 3 { simple() }; DispatchQueue.main.asyncAfter(deadline: .now() + (misses > 3 ? 1 : 0.05)) { self.refresh() }; return }
                plain = [:]
                next()
            }
        }
    }
    /// while the display sleeps macOS draws no windows: the same picture with plain glass, so clock and icons stay right
    private func simple() {
        let (lay, p) = layout(), dir = Walls.slices(p.wall)
        for i in board.slots {
            let empty = i < board.keys && p.slots[i] == nil, under = i < board.keys && p.top(i) != i
            let s = lay.scene(p, under ? i - board.cols : i, faces, alive)
            if plain[i] == s { continue }
            plain[i] = s
            if s.form == .strip { if let im = StripLayer.plain(s, GlassRoom.backdrop(dir, i), unit: u) { out(p.id, i, im) }; continue }
            let r = board.place(i), g = Glass.context(Int(r.width * u), Int(r.height * u))
            if let b = GlassRoom.backdrop(dir, i) { let m: CGFloat = i == board.bar ? 0 : 15; g.draw(b, in: CGRect(x: -m * u, y: -m * u, width: (r.width + 2 * m) * u, height: (r.height + 2 * m) * u)) }
            if !empty || under {
                g.translateBy(x: 0, y: CGFloat(g.height)); g.scaleBy(x: u, y: -u); if under { g.translateBy(x: 0, y: -126) }
                let q = SceneLayer.body(s), c = min(SceneLayer.radius(s, q), q.width / 2, q.height / 2), path = outline(q, c)
                if s.glass { g.addPath(path); g.setFillColor(CGColor(gray: 1, alpha: 0.16)); g.fillPath() }
                g.saveGState(); g.scaleBy(x: 1 / u, y: 1 / u); let l = SceneLayer(); var w = s; w.near = []; w.hidden = false; w.image = nil; l.show(w, unit: u); l.art.contents = nil; l.badge.contents = nil; l.render(in: g)
                func put(_ im: CGImage?, _ f: CGRect) { if let im { g.saveGState(); g.translateBy(x: f.minX, y: f.maxY); g.scaleBy(x: 1, y: -1); g.draw(im, in: CGRect(origin: .zero, size: f.size)); g.restoreGState() } }
                put(s.icon, l.convert(l.art.frame, from: l.frame2)); put(s.image, l.top.frame); if !s.badge.isEmpty { put(Apps.shared.badge(drawn: s.badge), l.badge.frame) }
                g.restoreGState()
                if s.glass { g.addPath(path); g.setStrokeColor(CGColor(gray: 1, alpha: 0.45)); g.setLineWidth(0.8); g.strokePath() }
            }
            if let im = g.makeImage() { out(p.id, i, im) }
        }
    }
    private func next() {
        if again { again = false; refresh() }
        else if alive.moving || old[0].opacity > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + Power.pause) { self.refresh() } }
    }
    /// which state a picture shows: the six little squares in the corner count along
    private func read(_ im: CGImage) -> Int? {
        guard let d = im.dataProvider?.data, let p = CFDataGetBytePtr(d) else { return nil }
        let z = im.width / Int(W), y = im.height - 4 * z
        return (0..<6).reduce(0) { $0 | (p[y * im.bytesPerRow + (8 * $1 + 4) * z * im.bitsPerPixel / 8 + 1] > 127 ? 1 << $1 : 0) }
    }
    private static var cache: [String: CGImage] = [:]
    /// wallpaper of a key; into the gaps it goes on mirrored, so the glass always has something to bend
    static func backdrop(_ dir: String, _ i: Int) -> CGImage? {
        let b = Board.now, f = i == b.bar ? (b.dials > 0 ? "strip" : "infobar") : "c\(b.col(i))r\(b.row(i))"
        if let c = cache[dir + f] { return c }
        guard let im = Glass.load("\(dir)/\(f).png") else { return nil }
        let r = backdrop(piece: im, i)
        if cache.count > max(80, 4 * b.keys) { cache = [:] }
        cache[dir + f] = r
        return r
    }
    /// the name of the piece of wallpaper under a slot
    static func piece(_ i: Int) -> String { let b = Board.now; return i == b.bar ? (b.dials > 0 ? "strip" : "infobar") : "c\(b.col(i))r\(b.row(i))" }
    /// the same for a piece of wallpaper already in memory, for wallpapers that move
    static func backdrop(piece im: CGImage, _ i: Int) -> CGImage {
        let b = Board.now
        var r: CGImage
        if i == b.bar { r = b.dials > 0 ? im : Painter.barPicture(im, upright: true, scale: 2) }
        else {
            let g = Glass.context(252, 252)
            for x in -1...1 { for y in -1...1 {
                g.saveGState(); g.translateBy(x: CGFloat(30 + 192 * x + (x == 0 ? 0 : 192)), y: CGFloat(30 + 192 * y + (y == 0 ? 0 : 192))); g.scaleBy(x: x == 0 ? 1 : -1, y: y == 0 ? 1 : -1)
                g.draw(im, in: CGRect(x: 0, y: 0, width: 192, height: 192)); g.restoreGState()
            } }
            r = g.makeImage()!
        }
        return r
    }
}
