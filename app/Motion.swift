// Wallpapers that move. A frame is the whole deck drawn at one moment; it is cut into the same pieces as a still
// wallpaper (Walls.pieces) and handed to the glass room (the Neo), the window and the touch lights. Frames are only
// drawn while someone can see them. In low power it holds still and only follows the sun.
import AppKit
import SwiftUI

final class Motion {
    static let shared = Motion()
    /// one moment of a moving wallpaper, cut for one model
    struct Frame { let wall: String, n: Int, board: Board, pieces: [String: CGImage], backdrops: [Int: CGImage], tall: [Int: CGImage] }       // tall: two keys with the gap between them, by the upper one
    private(set) var frame: Frame?
    /// called on the main thread after each new frame
    var onFrame: [(Frame) -> Void] = []
    /// whether frames may be drawn now: the Mac awake, live glass working, a deck or the window there
    var allowed: () -> Bool = { true }
    static let k = 2.0 / 3                          // frames are drawn at 2 pixels per key unit, as the glass room photographs
    static let idle = 300.0                         // seconds without anyone at the Mac or the deck before it holds still
    private(set) var wall: String?                  // the built-in wallpaper that moves now
    private var timer: Timer?, busy = false, n = 0, started = Date(), touched = Date(), stopped: Double?, sun: LivingSky.State?       // stopped: where it holds still in low power
    private let q = DispatchQueue(label: "motion", qos: .userInitiated)
    private var movers: [String: Mover] = [:]           // on q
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
        wall = m; frame = nil
        q.async { [self] in movers = movers.filter { !($0.value is ClipMover) } }          // a video begins anew with the picture that shows first
        pace()
    }
    /// full or low power
    func pace() {
        timer?.invalidate(); timer = nil
        guard let m = wall else { return }
        if Power.low { if stopped == nil { stopped = -started.timeIntervalSinceNow } } else if let s = stopped { started = Date(timeIntervalSinceNow: -s); stopped = nil }       // goes on where it stopped
        let t = Timer(timeInterval: Power.low ? 20 : 1 / Scenery.fps(m), repeats: true) { [weak self] _ in self?.step() }
        RunLoop.main.add(t, forMode: .common); timer = t
        step()
    }
    /// another model: frames must be cut anew
    func reset() { let w = wall; wall = nil; frame = nil; timer?.invalidate(); timer = nil; if let w { follow(w) } }
    /// someone used the deck or the Mac
    func poke() { touched = Date() }
    var away: Bool {
        if FAKE != nil { return false }
        let mac = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        return min(mac, -touched.timeIntervalSinceNow) > Motion.idle
    }
    private func step() {
        guard let w = wall, !busy else { return }
        held = !allowed() || away
        let state = LivingSky.now().rounded
        if frame != nil && (held || Power.low && (state == sun || !Walls.isBuiltIn(w))) { return }
        busy = true; n += 1; sun = state
        let b = Board.now, num = n, t = stopped ?? Date().timeIntervalSince(started), rests = Power.low
        q.async { [self] in
            let t0 = Date()
            let m = movers[w] ?? Scenery.mover(w); movers = [w: m]; (m as? ClipMover)?.rests = rests
            let im = m.frame(b, k: Motion.k, at: t, state)
            var pieces: [String: CGImage] = [:], tall: [Int: CGImage] = [:]
            let cut = Walls.pieces(b, Motion.k), at = Dictionary(cut) { a, _ in a }
            for (name, r) in cut { if let c = im.cropping(to: r) { pieces[name] = c } }
            for i in 0..<b.keys { if let u = at[GlassRoom.piece(i)], let l = at[GlassRoom.piece(i + b.cols)], b.row(i) % 2 == 0 { tall[i] = im.cropping(to: u.union(l)) } }
            var backdrops: [Int: CGImage] = [:]
            for i in b.slots { if let p = pieces[GlassRoom.piece(i)] { backdrops[i] = GlassRoom.backdrop(piece: p, i) } }
            let f = Frame(wall: w, n: num, board: b, pieces: pieces, backdrops: backdrops, tall: tall), dt = -t0.timeIntervalSinceNow * 1000
            DispatchQueue.main.async { [self] in
                busy = false
                guard wall == w, b === Board.now else { return }
                frame = f; frames += 1; times.append(dt); if times.count > 300 { times.removeFirst(100) }
                if frames % 36 == 0, !Power.low, FAKE == nil { Power.shared.signs.sky = times.suffix(36).sorted()[min(18, times.count - 1)] }       // can this Mac keep up?
                for o in onFrame { o(f) }
                NotificationCenter.default.post(name: Motion.changed, object: nil)
            }
        }
    }
    static let changed = Notification.Name("motion frame")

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
            CATransaction.begin(); CATransaction.setDisableActions(true)
            layer!.contents = backdrop ? f.backdrops[slot] : tall ? f.tall[slot] : f.pieces[GlassRoom.piece(slot)]
            CATransaction.commit()
        }
    }
    func makeNSView(context: Context) -> V { let v = V(frame: .zero); v.slot = slot; v.tall = tall; v.backdrop = backdrop; v.show(); return v }
    func updateNSView(_ v: V, context: Context) { v.slot = slot; v.tall = tall; v.backdrop = backdrop; v.show() }
}
