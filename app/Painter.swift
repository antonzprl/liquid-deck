// Turns the engine's pictures into what the deck wants and sends them. Only the newest picture per key counts.
import AppKit

final class Painter {
    static var bar: Int { Board.now.bar }
    private let q = DispatchQueue(label: "painter", qos: .userInteractive)
    private let lock = NSLock()
    private var waiting: [Int: (page: Int, uri: String, image: CGImage?)] = [:]
    private var busy = false
    // only touched on q
    private var link: Link?
    private var asleep = false, covered = false                  // covered: a screensaver lies over the buttons
    private var page = 0
    private var shown: [Int: [Int: [[UInt8]]]] = [:]      // page -> slot -> packets, for instant page changes and replugging
    private var light: [[UInt8]] = [[0, 0, 0], [0, 0, 0]]       // left, right
    private var strip: [[[UInt8]]]?                              // colors along each light instead; nil = one color
    private var brightness: Int?
    private var nap = 0                                          // seconds of the deck's own sleep timer before it was ours
    private var mute = false                                     // that timer cannot be read or written: left alone until it is plugged in anew
    private var dimming = false, slow = false                    // a brightness is on its way; it was slow once, said in the log
    var onFace: ((Int, Int, CGImage) -> Void)?           // for the window; set and cleared with watch()
    func watch(_ f: ((Int, Int, CGImage) -> Void)?) { q.async { self.onFace = f } }
    var onWriteError: (() -> Void)?
    var onStuck: ((Bool) -> Void)?                               // whether the deck refuses to change its brightness

    // ---------- pictures ----------
    func picture(page: Int, slot: Int, uri: String = "", image: CGImage? = nil) {
        lock.lock()
        waiting[slot] = (page, uri, image)
        let start = !busy; busy = true
        lock.unlock()
        if start { q.async { self.drain() } }
    }
    private func drain() {
        while true {
            lock.lock()
            let batch = waiting; waiting = [:]
            if batch.isEmpty { busy = false; lock.unlock(); return }
            lock.unlock()
            for (slot, job) in batch.sorted(by: { $0.key < $1.key }) where job.page == page {
                autoreleasepool {
                    guard let im = job.image ?? Painter.decode(job.uri) else { log("unreadable picture for slot \(slot)"); return }
                    let ps = Board.now.packets(slot, im)
                    onFace?(page, slot, slot == Painter.bar && Board.now.infobar ? Painter.barPicture(im, upright: true) : im)
                    shown[page, default: [:]][slot] = ps
                    send(ps)
                }
            }
        }
    }
    private func send(_ ps: [[UInt8]]) {
        guard let link, !asleep, !covered else { return }
        if !link.write(ps) { onWriteError?() }
    }
    private func repaint() {
        for (_, ps) in (shown[page] ?? [:]).sorted(by: { $0.key < $1.key }) { send(ps) }
        sendLight()
    }
    private func sendLight() {
        guard link != nil, !asleep, !covered, Board.now.touch else { return }
        // one color as a picture too: the plain command for it (0x06) held up a real Neo for 5 seconds each time
        for i in 0..<2 { send(Painter.stripPackets(Board.now.keys + i, strip?[i] ?? [light[i]])) }
    }
    /// Found on a real Neo: a key picture sent to a touch point lights its strip, reading the top of the picture from left to right
    /// (after the usual turn). A thin 96 x 16 picture is accepted but switches it off.
    static func stripPackets(_ index: Int, _ colors: [[UInt8]]) -> [[UInt8]] {
        let s = Board.now.px, c = Glass.context(s, s)
        let cs = colors.map { CGColor(srgbRed: CGFloat($0[0]) / 255, green: CGFloat($0[1]) / 255, blue: CGFloat($0[2]) / 255, alpha: 1) }
        if cs.count > 1, let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: cs as CFArray, locations: nil) {
            c.drawLinearGradient(g, start: .zero, end: CGPoint(x: s, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        } else { c.setFillColor(cs.first ?? CGColor(gray: 0, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: s, height: s)) }
        return jpegPackets(cmd: Cmd.key, index: UInt8(index), jpeg(keyPicture(c.makeImage()!), 1))
    }

    // ---------- state ----------
    func attach(_ l: Link) { q.async { self.link = l; self.asleep = false; self.covered = false; self.mute = false; self.dimming = false; self.slow = false; self.sendBrightness(); self.repaint(); self.stayAwake() } }
    /// The deck has a sleep timer of its own and probably keeps what Elgato's app set, so it could go dark in the middle of work. While it is ours,
    /// only "Turn Off When Away" decides. It gets its time back when the Mac sleeps or another program takes over.
    /// First the keys, then this: a deck that doesn't know the timer must not keep anyone waiting. Without a proper answer it is told nothing
    private func stayAwake() {
        guard let l = link, !mute else { return }
        q.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, self.link === l, !self.asleep else { return }
            let b = Board.now, t = Date()
            func say(_ s: String) { log("the deck's own sleep timer: \(s) (\(Int(-t.timeIntervalSinceNow * 1000)) ms)") }
            self.seconds(l) { s, a in
                guard self.link === l, !self.asleep else { return }
                guard let s else { self.mute = true; return say("no proper answer\(a.map { ", " + $0.prefix(8).map { String($0) }.joined(separator: " ") } ?? ""), left alone") }
                if s == 0 { return say("already off") }
                self.nap = s
                // what counts is what it says afterwards: a real Neo calls commands refused that it has obeyed, and for a moment it still says the old time
                l.tell(b.nap(0)) { ok in
                    func check(_ n: Int) {
                        self.q.asyncAfter(deadline: .now() + 0.3) { self.seconds(l) { now, _ in
                            guard self.link === l, !self.asleep else { return }
                            if now != 0, n < 5 { return check(n + 1) }
                            if now != 0 { self.nap = 0; self.mute = true }
                            say("\(s) s, \(now == 0 ? "off now" : "could not be switched off")\(ok ? "" : ", refused")")
                        } }
                    }
                    check(0)
                }
            }
        }
    }
    /// A deck answers one question late (measured on a real Neo): first comes what was left in its memory, an older answer or even our last command.
    /// So the first answer never counts
    private func seconds(_ l: Link, _ n: Int = 0, _ done: @escaping (Int?, [UInt8]?) -> Void) {
        let b = Board.now
        l.ask(b.napID) { a in self.q.async {
            if n > 0, let s = a.flatMap(b.nap) { done(s, a) } else if a == nil || n == 3 { done(nil, a) } else { self.seconds(l, n + 1, done) }
        } }
    }
    private func mayNap() { if nap > 0 { say(Board.now.nap(nap)) } }
    /// a last command before the deck is let go. A real Neo gets it at once but may take 5 seconds to say so: nobody waits for that
    private func say(_ c: [UInt8]) { guard let link else { return }; let d = DispatchSemaphore(value: 0); link.tell(c) { _ in d.signal() }; _ = d.wait(timeout: .now() + 0.5) }
    /// another model: nothing that was drawn for the old one may reach it
    func change(to b: Board) {
        q.sync { link = nil; covered = false; nap = 0; mute = false; shown = [:]; light = [[0, 0, 0], [0, 0, 0]]; strip = nil; lock.lock(); waiting = [:]; lock.unlock(); Board.now = b }
    }
    /// show the Elgato logo and let go
    func detach(logo: Bool) { q.sync { if logo { say(Board.now.logo); mayNap() }; link = nil } }
    /// a screensaver begins or ends; what the engine draws meanwhile is there afterwards
    func cover(_ on: Bool) { q.async { guard self.covered != on else { return }; self.covered = on; if !on { self.repaint() } } }
    /// a picture of the screensaver. Waits until it is on the deck, so there are never more of them than it can take
    func paint(_ ps: [[[UInt8]]]) { q.sync { guard let link, covered, !asleep else { return }; for p in ps where !link.write(p) { onWriteError?(); return } } }
    /// asked again and again, but only another page is news: its last known pictures at once
    func show(page p: Int) { q.async { if self.page != p { self.page = p; self.repaint() } } }
    /// everything once more, now and then: whatever made a deck lose its pictures, it has them back
    func again() { q.async { self.repaint() } }
    func lights(_ l: [UInt8], _ r: [UInt8]) { q.async { if self.light != [l, r] || self.strip != nil { self.light = [l, r]; self.strip = nil; self.sendLight() } } }
    /// several colors along each touch light, left to right
    func strips(_ s: [[[UInt8]]]) { q.async { if self.strip != s { self.strip = s; self.sendLight() } } }
    func brightness(_ v: Int?) { q.async { self.brightness = v; self.sendBrightness() } }
    /// Nobody waits for it: as a plain command it held up the keys of a real Neo for 5 seconds after every start. One at a time, the newest counts
    private func sendBrightness() {
        guard let v = brightness, let l = link, !dimming else { return }
        dimming = true; let t = Date()
        l.tell(Board.now.light(v)) { ok in self.q.async {
            guard self.link === l else { return }
            self.dimming = false; let ms = Int(-t.timeIntervalSinceNow * 1000)
            if !self.slow, !ok || ms > 500 { self.slow = true; log("the deck's brightness took \(ms) ms\(ok ? "" : ", refused")") }
            self.onStuck?(!ok)
            if self.brightness != v { self.sendBrightness() }
        } }
    }
    /// mac: the whole Mac sleeps, not only the deck
    func sleep(mac: Bool = false) {
        q.sync {
            guard let link else { return }
            let b = Board.now, k = Painter.plain(0, 0, 0)                   // black pictures, not the plain command for a color: see sendLight
            for i in b.slots { _ = link.write(b.packets(i, k)) }
            if b.touch { for i in 0..<2 { _ = link.write(Painter.stripPackets(b.keys + i, [[0, 0, 0]])) } }
            if mac { mayNap() }
            asleep = true; covered = false
        }
    }
    func wake() { q.async { self.asleep = false; self.sendBrightness(); self.repaint(); self.stayAwake() } }
    /// a short red key; the engine only asks for it while its helper is down
    func alert(page p: Int, slot: Int) {
        q.async {
            guard p == self.page, slot < Board.now.keys else { return }
            self.send(Board.now.packets(slot, Painter.plain(255, 69, 58)))
            self.q.asyncAfter(deadline: .now() + 0.5) { if p == self.page, let ps = self.shown[p]?[slot] { self.send(ps) } }
        }
    }

    // ---------- conversion ----------
    static func decode(_ uri: String) -> CGImage? {
        guard let comma = uri.firstIndex(of: ",") else { return nil }
        let body = String(uri[uri.index(after: comma)...])
        guard let d = Data(base64Encoded: body), let s = CGImageSourceCreateWithData(d as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(s, 0, nil)
    }
    /// context in which everything comes out turned by 180 degrees, as the Neo wants it
    private static func canvas(_ w: Int, _ h: Int, _ upright: Bool = false) -> CGContext {
        let cg = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                           bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        cg.setFillColor(CGColor(gray: 0, alpha: 1)); cg.fill(CGRect(x: 0, y: 0, width: w, height: h))
        cg.interpolationQuality = .high
        if !upright { cg.translateBy(x: CGFloat(w), y: CGFloat(h)); cg.rotate(by: .pi) }
        return cg
    }
    static func plain(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGImage {
        let c = Glass.context(8, 8); c.setFillColor(CGColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 8, height: 8)); return c.makeImage()!
    }
    /// in the size the deck wants and turned the way it wants
    static func turned(_ im: CGImage, _ w: Int, _ h: Int) -> CGImage {
        let side = Board.now.turn == 90, cg = side ? canvas(h, w, true) : canvas(w, h, Board.now.turn == 0)
        if side { cg.translateBy(x: CGFloat(h), y: 0); cg.rotate(by: .pi / 2) }
        cg.draw(im, in: CGRect(x: 0, y: 0, width: w, height: h))
        return cg.makeImage()!
    }
    static func keyPicture(_ im: CGImage, upright: Bool = false) -> CGImage {
        let s = Board.now.px
        if Board.now.turn != 180 { return turned(im, s, s) }
        let cg = canvas(s, s, upright)
        cg.draw(im, in: CGRect(x: 0, y: 0, width: s, height: s))
        return cg.makeImage()!
    }
    /// 232×50 from the engine, centred in the visible part of the 248×58 Infobar (measured: 1 px hidden on the left, 7 on the right).
    /// Its outermost pixels are stretched to the edge, so the wallpaper goes all the way.
    static func barPicture(_ im: CGImage, upright: Bool = false, scale: Int = 1) -> CGImage {
        if abs(Double(im.width) / Double(im.height) - 248.0 / 58) < 0.02 {       // full size: nothing to adapt
            let cg = canvas(248, 58, upright); cg.draw(im, in: CGRect(x: 0, y: 0, width: 248, height: 58)); return cg.makeImage()!
        }
        let W: CGFloat = 248, H: CGFloat = 58, w: CGFloat = 232, h: CGFloat = 50, x: CGFloat = 5, y: CGFloat = 4
        let cg = canvas(248 * scale, 58 * scale, upright)
        if scale != 1 { cg.scaleBy(x: CGFloat(scale), y: CGFloat(scale)) }
        let iw = im.width, ih = im.height, sx = max(1, iw / 232), sy = max(1, ih / 50)
        func part(_ sxy: CGRect, _ to: CGRect) { if let c = im.cropping(to: sxy) { cg.draw(c, in: to) } }
        cg.interpolationQuality = .none
        // source rects count from the top, target rects from the bottom
        part(CGRect(x: 0, y: 0, width: iw, height: sy), CGRect(x: x, y: y + h, width: w, height: H - y - h))
        part(CGRect(x: 0, y: ih - sy, width: iw, height: sy), CGRect(x: x, y: 0, width: w, height: y))
        part(CGRect(x: 0, y: 0, width: sx, height: ih), CGRect(x: 0, y: y, width: x, height: h))
        part(CGRect(x: iw - sx, y: 0, width: sx, height: ih), CGRect(x: x + w, y: y, width: W - x - w, height: h))
        for (cx, tx, tw) in [(0, CGFloat(0), x), (iw - sx, x + w, W - x - w)] {
            part(CGRect(x: cx, y: 0, width: sx, height: sy), CGRect(x: tx, y: y + h, width: tw, height: H - y - h))
            part(CGRect(x: cx, y: ih - sy, width: sx, height: sy), CGRect(x: tx, y: 0, width: tw, height: y))
        }
        cg.interpolationQuality = .high
        cg.draw(im, in: CGRect(x: x, y: y, width: w, height: h))
        return cg.makeImage()!
    }
    /// below quality 1 ImageIO stores colour at half resolution, which smears red and orange shapes; keys are small enough for the full version
    static func jpeg(_ im: CGImage, _ quality: Double = 0.95) -> [UInt8] {
        let d = NSMutableData()
        let dst = CGImageDestinationCreateWithData(d, "public.jpeg" as CFString, 1, nil)!
        CGImageDestinationAddImage(dst, im, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        CGImageDestinationFinalize(dst)
        return [UInt8](d as Data)
    }
}
