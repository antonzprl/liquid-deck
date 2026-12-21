// Wallpapers that move. A frame is the whole deck drawn at one moment; it is cut into the same pieces as a still
// wallpaper (Walls.pieces) and handed to the glass room (the Neo), the window and the touch lights. A press sends a
// ripple through the wallpaper under the glass. Frames are only drawn while someone can see them.
import AppKit
import CoreImage
import SwiftUI

final class Motion {
    static let shared = Motion()
    /// one moment of a moving wallpaper, cut for one model
    struct Frame { let wall: String, n: Int, board: Board, pieces: [String: CGImage], backdrops: [Int: CGImage] }
    private(set) var frame: Frame?
    /// called on the main thread after each new frame
    var onFrame: [(Frame) -> Void] = []
    /// whether frames may be drawn now: the Mac awake, live glass working, a deck or the window there
    var allowed: () -> Bool = { true }
    static let k = 2.0 / 3                          // frames are drawn at 2 pixels per key unit, as the glass room photographs
    static let idle = 300.0                         // seconds without anyone at the Mac or the deck before it holds still
    static let rippleTime = 1.3
    private(set) var wall: String?                  // the built-in wallpaper that moves now
    private var timer: Timer?, busy = false, n = 0, started = Date(), touched = Date(), presses: [(CGPoint, Date)] = []
    private let q = DispatchQueue(label: "motion", qos: .userInitiated)
    private var sky = LivingSky(), shading: CIImage?
    private lazy var ci = CIContext(options: [.workingColorSpace: Glass.srgb, .outputColorSpace: Glass.srgb])
    private(set) var times: [Double] = [], frames = 0, held = false

    /// the piece of a wallpaper that moves, if it does and a frame is there
    func piece(_ w: String, _ name: String) -> CGImage? { now(w)?.pieces[name] }
    func backdrop(_ w: String, _ i: Int) -> CGImage? { now(w)?.backdrops[i] }
    func runs(_ w: String) -> Bool { now(w) != nil }
    private func now(_ w: String) -> Frame? { guard let f = frame, f.board === Board.now, wall == f.wall, Walls.moving(w) == f.wall else { return nil }; return f }

    /// the page on the deck shows this wallpaper now
    func follow(_ w: String) {
        let m = Walls.moving(w)
        if m == wall && (m == nil || frame?.board === Board.now) { return }
        wall = m; timer?.invalidate(); timer = nil; frame = nil; presses = []
        guard let m else { return }
        let t = Timer(timeInterval: 1 / Scenery.fps(m), repeats: true) { [weak self] _ in self?.step() }
        RunLoop.main.add(t, forMode: .common); timer = t
        step()
    }
    /// another model: frames must be cut anew
    func reset() { let w = wall; wall = nil; frame = nil; timer?.invalidate(); timer = nil; if let w { follow(w) } }
    /// a key went down: a ripple runs out from it through the wallpaper
    func press(_ slot: Int) {
        touched = Date()
        guard wall != nil, slot < Board.now.keys, let r = Walls.pieces(Board.now, Motion.k).first(where: { $0.0 == GlassRoom.piece(slot) })?.1 else { return }
        presses = presses.filter { -$0.1.timeIntervalSinceNow < Motion.rippleTime } + [(CGPoint(x: r.midX, y: r.midY), Date())]
    }
    /// someone used the deck or the Mac
    func poke() { touched = Date() }
    private var away: Bool {
        if FAKE != nil { return false }
        let mac = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        return min(mac, -touched.timeIntervalSinceNow) > Motion.idle
    }
    private func step() {
        guard let w = wall, !busy else { return }
        held = !allowed() || away
        if held && frame != nil { return }
        busy = true; n += 1
        let b = Board.now, num = n, t = Date().timeIntervalSince(started), state = LivingSky.now()
        let ripples = presses.map { ($0.0, -$0.1.timeIntervalSinceNow / Motion.rippleTime) }.filter { $0.1 < 1 }
        q.async { [self] in
            let t0 = Date()
            var im = sky.frame(b, k: Motion.k, at: t, state)
            if !ripples.isEmpty { im = ripple(im, ripples) }
            var pieces: [String: CGImage] = [:]
            for (name, r) in Walls.pieces(b, Motion.k) { if let c = im.cropping(to: r) { pieces[name] = c } }
            var backdrops: [Int: CGImage] = [:]
            for i in b.slots { if let p = pieces[GlassRoom.piece(i)] { backdrops[i] = GlassRoom.backdrop(piece: p, i) } }
            let f = Frame(wall: w, n: num, board: b, pieces: pieces, backdrops: backdrops), dt = -t0.timeIntervalSinceNow * 1000
            DispatchQueue.main.async { [self] in
                busy = false
                guard wall == w, b === Board.now else { return }
                frame = f; frames += 1; times.append(dt); if times.count > 300 { times.removeFirst(100) }
                for o in onFrame { o(f) }
                NotificationCenter.default.post(name: Motion.changed, object: nil)
            }
        }
    }
    static let changed = Notification.Name("motion frame")

    /// rings of water spreading from pressed keys; the glass above bends them
    func ripple(_ im: CGImage, _ rs: [(CGPoint, Double)]) -> CGImage {
        if shading == nil {
            let g = Glass.context(64, 64)
            g.drawLinearGradient(Scenery.gradient([CGColor(gray: 1, alpha: 0.35), CGColor(gray: 1, alpha: 0), CGColor(gray: 0, alpha: 0.25)]), start: CGPoint(x: 0, y: 64), end: CGPoint(x: 64, y: 0), options: [])
            shading = CIImage(cgImage: g.makeImage()!)
        }
        let all = CGRect(x: 0, y: 0, width: im.width, height: im.height)
        var out = CIImage(cgImage: im)
        for (c, t) in rs {
            guard let f = CIFilter(name: "CIRippleTransition") else { break }
            f.setValue(out, forKey: kCIInputImageKey); f.setValue(out, forKey: kCIInputTargetImageKey); f.setValue(shading, forKey: kCIInputShadingImageKey)
            f.setValue(CIVector(x: c.x, y: all.height - c.y), forKey: kCIInputCenterKey); f.setValue(CIVector(cgRect: all), forKey: kCIInputExtentKey)
            f.setValue(t, forKey: kCIInputTimeKey); f.setValue(50 * Motion.k, forKey: kCIInputWidthKey); f.setValue(9 * (1 - t), forKey: kCIInputScaleKey)
            if let o = f.outputImage { out = o.cropped(to: all) }
        }
        return ci.createCGImage(out, from: all) ?? im
    }
}

/// a piece of a moving wallpaper in the window; follows the frames by itself, without SwiftUI drawing anything anew
struct MotionPiece: NSViewRepresentable {
    let slot: Int, tall: Bool, backdrop: Bool          // backdrop: as the glass room gets it (the Infobar, the touch strip)
    final class V: NSView {
        var slot = 0, tall = false, backdrop = false
        override init(frame: NSRect) {
            super.init(frame: frame); wantsLayer = true; layer!.contentsGravity = .resize; layer!.magnificationFilter = .linear
            NotificationCenter.default.addObserver(self, selector: #selector(show), name: Motion.changed, object: nil)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func hitTest(_ p: NSPoint) -> NSView? { nil }
        @objc func show() {
            guard let f = Motion.shared.frame, f.board === Board.now else { return }
            let b = Board.now
            CATransaction.begin(); CATransaction.setDisableActions(true)
            if backdrop { layer!.contents = f.backdrops[slot] }
            else if tall, let a = f.pieces["c\(b.col(slot))r\(b.row(slot))"], let c = f.pieces["c\(b.col(slot))r\(b.row(slot) + 1)"] {
                layer!.contents = Walls.column(a, f.pieces["c\(b.col(slot))gap\(b.row(slot) / 2 == 0 ? "" : "b\(b.row(slot) / 2)")"], c)
            } else { layer!.contents = f.pieces[GlassRoom.piece(slot)] }
            CATransaction.commit()
        }
    }
    func makeNSView(context: Context) -> V { let v = V(frame: .zero); v.slot = slot; v.tall = tall; v.backdrop = backdrop; v.show(); return v }
    func updateNSView(_ v: V, context: Context) { v.slot = slot; v.tall = tall; v.backdrop = backdrop; v.show() }
}
