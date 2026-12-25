// Dials and the touch strip of the + models. The engine says what volume, song and timer are worth; the strip is drawn here,
// because it moves with every turn: the field of the dial you turn grows into a big slider and shrinks back afterwards.
import AppKit

/// what a dial does. Saved in the layout
struct Knob: Codable, Equatable {
    var kind: String                            // for a channel of Wave Link "wave:" and its id
    var name: String?                           // of that channel, to show it while Wave Link isn't open
    static let wave = "wave:", standard = ["vol", "spotify", "focus", "pages", "light", "none"]
    struct Sort: Identifiable { let id, name, icon, turn, press: String }
    static let all = [
        Sort(id: "vol", name: "Volume", icon: "speaker.wave.2.fill", turn: "Louder or quieter", press: "Mute"),
        Sort(id: "spotify", name: "Spotify", icon: "music.note", turn: "Next or previous track", press: "Play or pause"),
        Sort(id: "focus", name: "Focus Timer", icon: "timer", turn: "Change the length", press: "Start or pause"),
        Sort(id: "pages", name: "Pages", icon: "square.on.square", turn: "Change the page", press: "Back to the first page"),
        Sort(id: "light", name: "Brightness", icon: "sun.max.fill", turn: "Brightness of the Stream Deck", press: "Full brightness and back"),
        Sort(id: "wave", name: "Wave Link", icon: "slider.vertical.3", turn: "Volume of one of its channels", press: "Mute that channel"),
        Sort(id: "none", name: "Nothing", icon: "circle.dashed", turn: "Does nothing", press: "")]
    static func of(_ id: String) -> Sort { all.first { $0.id == (id.hasPrefix(wave) ? "wave" : id) } ?? all.last! }
}
extension Page {
    /// safe to ask for a dial only the previous model had
    func knob(_ i: Int) -> String { let k = knobs; return k.indices.contains(i) ? k[i] : "none" }
    /// one for every dial; a page that never chose any has the standard ones
    var knobs: [String] {
        let l = dials?.map(\.kind) ?? Knob.standard
        return (0..<Board.now.dials).map { $0 < l.count ? (l[$0].hasPrefix(Knob.wave) ? l[$0] : Knob.of(l[$0]).id) : "none" }
    }
}

/// what the strip shows for one dial right now
struct KnobFace: Equatable {
    var kind = "none", icon = "", tint = "#ffffff", text = "", title = "", sub = "", art = ""
    var level = 0.0, grow = 0.0, lit = false, dim = false
    var here = false, loud = -1.0                 // Wave Link: the app in front plays there; how loud it is right now, -1: not shown
}

/// the state of all dials. Main thread only
final class Knobs: ObservableObject {
    var onChange: () -> Void = {}
    var brightness = 75.0
    private(set) var kinds: [String] = [], angle: [Double] = []
    private var info: [String: [String: Any]] = [:]
    private var grow: [Double] = [], speed: [Double] = [], until: [Date] = [], level: [Double] = []
    private(set) var down: [Bool] = []
    private var loud: [String: Double] = [:]        // channel of Wave Link -> how loud it is
    private var timer: Timer?, last = Date()
    static let stay = 1.0                       // seconds a field stays big after the last turn

    /// the dials of the page that is open; one that keeps its job also keeps its movement
    func use(_ k: [String]) {
        if k == kinds { return }
        if k.count != kinds.count {
            let n = k.count
            grow = Array(repeating: 0, count: n); speed = grow; level = grow; angle = grow; until = Array(repeating: .distantPast, count: n); down = Array(repeating: false, count: n)
        }
        for i in k.indices where !kinds.indices.contains(i) || kinds[i] != k[i] { grow[i] = 0; speed[i] = 0; until[i] = .distantPast; level[i] = target(k[i]) }
        kinds = k; changed()
    }
    func heard(_ p: [String: Any]) {
        if let l = p["loud"] as? [String: Any] {
            loud = l.compactMapValues { ($0 as? NSNumber)?.doubleValue }
            if p.count == 1 { changed(); return }            // Wave Link sends them smoothly, nothing to animate
        }
        for (k, v) in p { if let d = v as? [String: Any] { info[k] = d } }
        run(); changed()
    }
    func turned(_ i: Int, _ n: Int) {
        guard kinds.indices.contains(i) else { return }
        angle[i] += Double(n) * 15
        if kinds[i] != "none" { until[i] = Date().addingTimeInterval(Knobs.stay) }
        run(); changed()
    }
    func push(_ i: Int, _ on: Bool) { if down.indices.contains(i), down[i] != on { down[i] = on; changed() } }
    func refresh() { run(); changed() }
    private func changed() { objectWillChange.send(); onChange() }

    private func num(_ k: String, _ n: String) -> Double { (info[k]?[n] as? NSNumber)?.doubleValue ?? 0 }
    private func yes(_ k: String, _ n: String) -> Bool { (info[k]?[n] as? NSNumber)?.boolValue ?? false }
    private func channel(_ kind: String) -> [String: Any]? { (info["wave"]?["channels"] as? [String: Any])?[String(kind.dropFirst(Knob.wave.count))] as? [String: Any] }
    private func target(_ kind: String) -> Double {
        if kind.hasPrefix(Knob.wave) { return (channel(kind)?["level"] as? NSNumber)?.doubleValue ?? 0 }
        switch kind {
        case "vol": return yes("vol", "muted") ? 0 : num("vol", "level")
        case "focus": return max(0, min(1, num("focus", "level")))
        case "light": return brightness / 100
        default: return 0
        }
    }
    private func run() {
        if timer != nil { return }
        last = Date()
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.step() }
        RunLoop.main.add(t, forMode: .common); timer = t
    }
    private func step() {
        let now = Date(); var t = min(0.1, now.timeIntervalSince(last)), still = true, moved = false
        last = now
        let w = 2 * Double.pi / 0.42, z = 0.74
        while t > 0 {
            let h = min(0.004, t); t -= h
            for i in kinds.indices { let on = now < until[i] ? 1.0 : 0; speed[i] += (w * w * (on - grow[i]) - 2 * z * w * speed[i]) * h; grow[i] += speed[i] * h }
        }
        for i in kinds.indices {
            let on = now < until[i] ? 1.0 : 0
            if abs(grow[i] - on) < 0.002, abs(speed[i]) < 0.02 { grow[i] = on; speed[i] = 0 } else { moved = true }
            let d = target(kinds[i]) - level[i]
            if abs(d) < 0.002 { if d != 0 { level[i] += d; moved = true } } else { level[i] += d * 0.35; moved = true }
            if on == 1 { still = false }
        }
        if moved { changed() } else if still { timer?.invalidate(); timer = nil }
    }

    func faces(_ layout: Layout, _ page: Page) -> [KnobFace] {
        let k = page.knobs
        return k.indices.map { i in
            var f = KnobFace(kind: k[i], icon: Knob.of(k[i]).icon)
            if kinds == k { f.level = level[i]; f.grow = grow[i]; f.lit = down[i] } else { f.level = target(k[i]) }
            switch k[i] {
            case let w where w.hasPrefix(Knob.wave):
                let c = channel(w), name = c?["name"] as? String ?? page.dials.flatMap { $0.indices.contains(i) ? $0[i].name : nil } ?? "", state = info["wave"]?["state"] as? String ?? "off"
                f.dim = (c?["muted"] as? NSNumber)?.boolValue ?? true
                f.title = name.isEmpty ? "Wave Link" : name
                f.icon = c == nil ? "slider.vertical.3" : c?["mic"] as? Bool == true ? (f.dim ? "mic.slash.fill" : "mic.fill") : f.dim ? "speaker.slash.fill" : "speaker.wave.2.fill"
                f.art = f.dim ? "" : Knobs.icon(c?["app"] as? String ?? "")
                f.text = c != nil ? (f.dim ? "Muted" : "\(Int((target(w) * 100).rounded()))%") : state == "off" || w == Knob.wave ? "Set Up" : state == "on" ? "Gone" : "Not Open"
                if c == nil { f.sub = f.text }                   // says why there is no volume
                let id = String(w.dropFirst(Knob.wave.count))
                f.here = c != nil && info["wave"]?["here"] as? String == id
                if c != nil, !f.dim, yes("wave", "levels") { f.loud = loud[id] ?? 0 }
            case "vol":
                let muted = yes("vol", "muted"), out = info["vol"]?["out"] as? String ?? ""
                f.icon = !out.isEmpty ? out : muted || num("vol", "level") == 0 ? "speaker.slash.fill" : "speaker.wave.3.fill"
                f.text = info["vol"] == nil ? "" : muted ? "Muted" : "\(Int((num("vol", "level") * 100).rounded()))%"
            case "spotify":
                let d = info["spotify"], name = d?["name"] as? String ?? ""
                f.art = d?["art"] as? String ?? ""
                f.title = name.isEmpty ? d?["app"] as? String ?? "Spotify" : name          // app: Apple Music or Cider, if it plays there
                f.sub = name.isEmpty ? (d?["app"] != nil && yes("spotify", "playing") ? "Playing" : yes("spotify", "running") ? "Nothing playing" : "Not open") : yes("spotify", "playing") ? d?["artist"] as? String ?? "" : "Paused"
            case "focus":
                let on = yes("focus", "running"), s = Int(num("focus", "left")), done = yes("focus", "done"), rest = yes("focus", "idle")
                f.tint = "#ff9f0a"
                f.text = info["focus"] == nil ? "" : done ? "Done" : rest ? "\(Int(num("focus", "min"))) min" : s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
                if !on && !done && !rest { f.icon = "pause.fill" }
            case "pages":
                let n = layout.pages.firstIndex { $0.id == page.id } ?? 0
                f.title = page.name.isEmpty ? "Page" : page.name; f.sub = "\(n + 1) of \(layout.pages.count)"; f.text = "\(n + 1)/\(layout.pages.count)"
            case "light": f.text = "\(Int(brightness.rounded()))%"; f.tint = "#ffd60a"
            default: break
            }
            return f
        }
    }
}

extension Knobs {
    private static var icons: [String: String] = [:]
    /// picture of the app a channel belongs to, "" for several apps or none
    static func icon(_ bundle: String) -> String {
        if bundle.isEmpty { return "" }
        if let i = icons[bundle] { return i }
        let i = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle).flatMap { Walls.icon(ofApp: $0.path) } ?? ""
        icons[bundle] = i; return i
    }
}

/// The strip itself, in units of its own: every dial has 160 x 80
final class StripLayer: CALayer {
    private var glass = GlassLayer()
    private let shade = CALayer(), hole = CAShapeLayer(), top = CALayer()
    private var last: (SceneInput, CGFloat)?, drawn: ([KnobFace], CGFloat)?
    private var bars: [CALayer] = []             // the sound inside the volume. It changes 20 times a second: layers of its own, or text and icons would be drawn anew each time
    override init() {
        super.init()
        shade.mask = hole; hole.fillRule = .evenOdd; shade.shadowColor = .black; top.contentsGravity = .resize
        for l in [shade, glass, top] { addSublayer(l) }
        for l in [shade, hole, glass, top, self] { l.delegate = Still.shared }
    }
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }

    /// where the fields lie: side by side, or one big and the others close together
    static func fields(_ g: [Double]) -> [CGRect] {
        let n = CGFloat(g.count); guard n > 1 else { return [] }
        let p = CGFloat(max(0, min(1, g.max()!))), gap = 16 - 8 * p, room = 160 * n - 16 - gap * (n - 1)
        let small = (160 * n - 16 - 8 * (n - 1) - 336) / (n - 1), w = g.map { max(0.4, 1 + CGFloat($0) * (336 / small - 1)) }, all = w.reduce(0, +)
        var x: CGFloat = 8
        return w.map { let r = CGRect(x: x, y: 8, width: room * $0 / all, height: 64); x = r.maxX + gap; return r }
    }
    static func radius(_ l: GlassLook) -> CGFloat { 32 * max(0.02, min(1, l.round * 1.56)) }

    /// u: points per key unit
    func show(_ i: SceneInput, unit u: CGFloat) {
        if let l = last, l.0 == i, l.1 == u { return }
        CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
        if let l = last, l.0.below != i.below { let n = GlassLayer(); n.delegate = Still.shared; replaceSublayer(glass, with: n); glass = n }
        last = (i, u)
        let z = Board.now.strip.height / 80 * u, f = StripLayer.fields(i.strip.map(\.grow)), m: CGFloat = 30, r = StripLayer.radius(i.look)
        let whole = CGRect(x: 0, y: 0, width: 160 * CGFloat(i.strip.count) * z, height: 80 * z), out = whole.insetBy(dx: -m * z, dy: -m * z)
        func px(_ q: CGRect, _ d: CGFloat = 0) -> CGRect { CGRect(x: (q.minX + d) * z, y: (q.minY + d) * z, width: q.width * z, height: q.height * z) }
        let on = f.indices.filter { i.strip[$0].kind != "none" }
        var look = i.look
        if i.voice > 0 { look.glow = min(1, look.glow + i.voice * 0.9); look.light *= 1 + i.voice; look.bend *= 1 + 0.7 * i.voice }
        glass.isHidden = on.isEmpty; glass.frame = out
        // on the way the drops hang together a little
        let g = max(0, min(1, i.strip.map(\.grow).max() ?? 0)), melt = 4 * g * (1 - g) * 22
        if !on.isEmpty { glass.show(look, unit: z, on.map { GlassShape(rect: px(f[$0], m), radius: r * z) }, melt: melt * z, turn: i.turn) }
        let path = CGMutablePath(); for n in on { path.addRoundedRect(in: px(f[n]), cornerWidth: r * z, cornerHeight: r * z) }
        let around = CGMutablePath(); around.addRect(out); around.addPath(path)
        hole.path = around; shade.isHidden = look.shadow <= 0 || on.isEmpty
        shade.shadowPath = path; shade.shadowOpacity = Float(min(1, look.shadow)); shade.shadowRadius = (4 + 5 * look.shadow) * z; shade.shadowOffset = CGSize(width: 0, height: (1.5 + 3 * look.shadow) * z)
        // a field that rests shows its sound with a layer; one that changes its size has it in the picture, below its text
        var still = i.strip; let rests = f.indices.map { still[$0].grow == 0 && StripLayer.narrow(f[$0]) == 0 }
        for n in f.indices where rests[n] || StripLayer.narrow(f[n]) > 0.5 { still[n].loud = min(0, still[n].loud) }
        top.frame = whole
        if drawn?.0 != still || drawn?.1 != r { drawn = (still, r); top.contents = StripLayer.contents(still, f, r, scale: 2.5) }
        while bars.count < f.count { let b = CALayer(), g = CALayer(); b.masksToBounds = true; g.backgroundColor = StripLayer.hex("#30d158"); for l in [b, g] { l.delegate = Still.shared }; b.addSublayer(g); addSublayer(b); bars.append(b) }
        for (n, b) in bars.enumerated() {
            guard f.indices.contains(n), rests[n], i.strip[n].loud > 0, i.strip[n].sub.isEmpty else { b.isHidden = true; continue }
            let t = StripLayer.track(f[n]); b.isHidden = false; b.frame = px(t); b.cornerRadius = 3.5 * z
            b.sublayers![0].frame = CGRect(x: 0, y: 0, width: t.width * z * max(0, min(1, i.strip[n].level)) * min(1, i.strip[n].loud), height: t.height * z)
        }
    }
    /// the bar in a field that rests, and how little room is left beside a big one: from 0.5 on there is no bar
    private static func track(_ r: CGRect) -> CGRect { CGRect(x: r.minX + 16, y: r.minY + 43, width: r.width - 32, height: 7) }
    private static func narrow(_ r: CGRect) -> CGFloat { 1 - soft((r.width - 116) / 22) }

    /// without live glass: the same strip with plain panes
    static func plain(_ i: SceneInput, _ back: CGImage?, unit u: CGFloat) -> CGImage? {
        let s = Board.now.strip, g = Glass.context(Int(s.width * u), Int(s.height * u)), all = CGRect(x: 0, y: 0, width: g.width, height: g.height), f = fields(i.strip.map(\.grow)), z = s.height / 80 * u, r = radius(i.look)
        if let back { g.draw(back, in: all) }
        g.saveGState(); g.translateBy(x: 0, y: CGFloat(g.height)); g.scaleBy(x: z, y: -z)
        for n in f.indices where i.strip[n].kind != "none" {
            let p = CGPath(roundedRect: f[n], cornerWidth: r, cornerHeight: r, transform: nil)
            g.addPath(p); g.setFillColor(CGColor(gray: 1, alpha: 0.16)); g.fillPath(); g.addPath(p); g.setStrokeColor(CGColor(gray: 1, alpha: 0.45)); g.setLineWidth(0.8); g.strokePath()
        }
        g.restoreGState()
        if let c = contents(i.strip, f, r, scale: 2.5) { g.draw(c, in: all) }
        return g.makeImage()
    }

    // ---------- what lies on the glass ----------
    private static func mix(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
    private static func soft(_ x: CGFloat) -> CGFloat { let t = max(0, min(1, x)); return t * t * (3 - 2 * t) }
    private static var covers: [String: NSImage] = [:]
    private static func cover(_ path: String) -> NSImage? {
        if path.isEmpty { return nil }
        if let c = covers[path] { return c }
        guard let i = NSImage(contentsOfFile: path) else { return nil }
        if covers.count > 8 { covers = [:] }
        covers[path] = i; return i
    }
    private static func words(_ s: String, _ size: CGFloat, _ c: NSColor) -> NSAttributedString {
        let p = NSMutableParagraphStyle(); p.lineBreakMode = .byTruncatingTail
        return NSAttributedString(string: s, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold), .foregroundColor: c, .paragraphStyle: p])
    }
    private static func symbol(_ n: String, _ size: CGFloat, _ c: NSColor, level: Double, at p: CGPoint, alpha: CGFloat = 1) {
        let conf = NSImage.SymbolConfiguration(pointSize: size, weight: .semibold).applying(.init(paletteColors: [c]))
        guard let i = (n == "speaker.wave.3.fill" ? NSImage(systemSymbolName: n, variableValue: max(0.01, level), accessibilityDescription: nil) : NSImage(systemSymbolName: n, accessibilityDescription: nil))?.withSymbolConfiguration(conf) else { return }
        i.draw(in: NSRect(x: p.x - i.size.width / 2, y: p.y - i.size.height / 2, width: i.size.width, height: i.size.height), from: .zero, operation: .sourceOver, fraction: alpha, respectFlipped: true, hints: nil)
    }
    static func contents(_ l: [KnobFace], _ f: [CGRect], _ radius: CGFloat, scale: CGFloat) -> CGImage? {
        guard !f.isEmpty else { return nil }
        let W = 160 * CGFloat(l.count), g = Glass.context(Int(W * scale), Int(80 * scale))
        g.translateBy(x: 0, y: CGFloat(g.height)); g.scaleBy(x: scale, y: -scale)
        NSGraphicsContext.saveGraphicsState(); defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: true)
        for (k, r) in zip(l, f) where k.kind != "none" {
            g.saveGState()
            let edge = CGPath(roundedRect: r, cornerWidth: min(radius, r.width / 2), cornerHeight: radius, transform: nil)
            g.addPath(edge); g.clip()
            if k.here { g.setFillColor(CGColor(gray: 1, alpha: 0.24)); g.fill(r) }
            if k.lit { g.setFillColor(CGColor(gray: 1, alpha: 0.18)); g.fill(r) }
            let t = soft(CGFloat(k.grow)), c = narrow(r) * (1 - t)       // t: big, c: too narrow for everything
            if k.kind == "spotify" || k.kind == "pages" || !k.sub.isEmpty { media(g, k, r, t, c, scale) } else { slider(g, k, r, t, c, radius, scale) }
            g.restoreGState()
        }
        return g.makeImage()
    }
    /// symbol, value and a bar. Growing, the bar swells until it fills the glass
    private static func slider(_ g: CGContext, _ k: KnobFace, _ r: CGRect, _ t: CGFloat, _ c: CGFloat, _ radius: CGFloat, _ scale: CGFloat) {
        func at(_ a: CGFloat, _ small: CGFloat, _ big: CGFloat) -> CGFloat { mix(mix(a, small, c), big, t) }
        let tint = NSColor(cgColor: hex(k.tint))!, orange = k.kind == "focus"
        let track = CGRect(x: mix(r.minX + 16, r.minX, t), y: mix(r.minY + 43, r.minY, t), width: mix(r.width - 32, r.width, t), height: mix(7, r.height, t)), rad = min(track.width / 2, track.height / 2, mix(3.5, radius, min(1, t * 1.6)))
        var fill = track; fill.size.width *= max(0, min(1, k.level))
        let art = cover(k.art), named = !k.title.isEmpty, full: CGFloat = k.dim ? 0.4 : 0.97       // muted: the level stays, but faint
        let show = 1 - soft(c * 2)
        if show > 0.01 {
            let p = CGPath(roundedRect: track, cornerWidth: rad, cornerHeight: rad, transform: nil)
            g.saveGState(); g.setAlpha(show); g.addPath(p); g.setFillColor(CGColor(gray: 1, alpha: 0.22 * (1 - t))); g.fillPath()
            g.addPath(p); g.clip(); g.setFillColor(orange ? hex(k.tint) : CGColor(gray: 1, alpha: full)); g.fill(fill)
            if k.loud > 0, t < 1 { var now = fill; now.size.width *= min(1, k.loud); g.setAlpha(show * (1 - t)); g.setFillColor(hex("#30d158")); g.fill(now) }        // the sound, inside its volume
            g.restoreGState()
        }
        let text = words(k.text, at(17, 14, 24), .white).size()
        func draw(_ icon: NSColor, _ ink: NSColor) {
            let mid = CGPoint(x: at(r.minX + (named ? 26 : 27), r.midX, r.minX + 38), y: at(r.minY + 23, r.minY + 22, r.midY))
            if let art { let d = at(24, 24, 42); art.draw(in: CGRect(x: mid.x - d / 2, y: mid.y - d / 2, width: d, height: d), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue]) }
            else { symbol(k.icon, at(named ? 15 : 17, 17, 24), icon, level: k.level, at: mid) }
            if named {                      // which channel; its value only while there is room for it
                let n = words(k.title, at(14, 14, 20), ink), h = n.size().height, x = mid.x + at(16, 16, 28)
                g.saveGState(); g.setAlpha(1 - soft(c * 2))
                n.draw(with: CGRect(x: x, y: mid.y - h / 2, width: max(1, r.maxX - mix(12, 34 + text.width, t) - x), height: h), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]); g.restoreGState()
            }
            g.saveGState(); defer { g.restoreGState() }; if named { g.setAlpha(max(soft(t * 2 - 1), soft(c * 2 - 1))) }
            let s = words(k.text, at(17, 14, 24), ink)
            s.draw(at: CGPoint(x: at(r.maxX - 16 - text.width / 2, r.midX, r.maxX - 24 - text.width / 2) - text.width / 2, y: at(r.minY + 23, r.minY + 44, r.midY) - text.height / 2))
        }
        // what lies on the filled part is dark, the rest light
        g.saveGState(); g.addRect(r); if t > 0 { g.addRect(fill) }; g.clip(using: .evenOdd)
        g.setShadow(offset: CGSize(width: 0, height: -1 * scale), blur: 2.5 * scale, color: CGColor(gray: 0, alpha: 0.35))
        draw(k.kind == "vol" || named ? .white : tint, orange && t < 0.5 ? tint : .white); g.restoreGState()
        if t > 0 { g.saveGState(); g.clip(to: fill); draw(NSColor(white: 0, alpha: 0.55), NSColor(white: 0, alpha: 0.7)); g.restoreGState() }
    }
    /// a cover or symbol with two lines
    private static func media(_ g: CGContext, _ k: KnobFace, _ r: CGRect, _ t: CGFloat, _ c: CGFloat, _ scale: CGFloat) {
        func at(_ a: CGFloat, _ small: CGFloat, _ big: CGFloat) -> CGFloat { mix(mix(a, small, c), big, t) }
        let art = cover(k.art), side = art == nil ? at(26, 26, 40) : at(40, 40, 48), pages = k.kind == "pages"
        let mid = CGPoint(x: at(r.minX + (art == nil ? 27 : 32), r.midX, r.minX + 36), y: at(r.midY, pages ? r.minY + 22 : r.midY, r.midY))
        g.saveGState()
        g.setShadow(offset: CGSize(width: 0, height: -1 * scale), blur: 2.5 * scale, color: CGColor(gray: 0, alpha: 0.35))
        if let art {
            let q = CGRect(x: mid.x - side / 2, y: mid.y - side / 2, width: side, height: side)
            g.saveGState(); g.addPath(CGPath(roundedRect: q, cornerWidth: side * 0.22, cornerHeight: side * 0.22, transform: nil)); g.clip()
            art.draw(in: q, from: .zero, operation: .sourceOver, fraction: k.sub == "Paused" ? 0.6 : 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue]); g.restoreGState()
        } else { symbol(k.icon, at(18, 17, 26), .white, level: 1, at: mid) }
        let x = mid.x + side / 2 + at(8, 8, 14), w = r.maxX - 12 - x
        if c < 0.5, w > 10 {                // one text leaves before the other comes
            g.saveGState(); g.setAlpha(1 - soft(c * 2))
            let a = words(k.title, at(14, 14, 19), .white), b = words(k.sub, at(12, 12, 14), NSColor(white: 1, alpha: 0.66)), ha = a.size().height, hb = b.size().height, y = r.midY - (ha + hb) / 2
            a.draw(with: CGRect(x: x, y: y, width: w, height: ha), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]); b.draw(with: CGRect(x: x, y: y + ha, width: w, height: hb), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
            g.restoreGState()
        }
        if pages, c > 0.5 { g.setAlpha(soft(c * 2 - 1)); let s = words(k.text, 14, .white), z = s.size(); s.draw(at: CGPoint(x: r.midX - z.width / 2, y: r.minY + 44 - z.height / 2)) }
        g.restoreGState()
    }
    private static func hex(_ s: String) -> CGColor { let v = UInt64(s.dropFirst(), radix: 16) ?? 0xffffff; return CGColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
}
