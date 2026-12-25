// Screensavers: what the deck shows while nobody is there. A picture of the whole deck is calculated by the graphics chip
// and cut into keys like a wallpaper (Walls.pieces). App.rest decides when, Painter.cover brings it onto the deck.
import CoreVideo
import Metal
import SwiftUI

final class Saver {
    static let shared: Saver? = Saver()        // nil: no graphics chip that can
    /// id, name, symbol
    static let all: [(String, String, String)] = [("clock", "Clock", "clock.fill"), ("drops", "Drops", "drop.fill"), ("silk", "Silk", "wind"),
        ("blossoms", "Blossoms", "camera.macro"), ("neon", "Neon City", "building.2.fill"), ("pixels", "Pixels", "squareshape.split.3x3"), ("clockwork", "Clockwork", "gearshape.2.fill")]
    static let k = 2.0 / 3                          // 2 pixels per key unit
    static let fps = 20.0

    /// a sign as a height map: how far each point is from its outline, inside positive. So glass can have any shape, and one can melt into another
    private struct Shape { let w: Int, h: Int, texture: MTLTexture }
    private struct Look { var size = SIMD2<Float>(0, 0), kind: Float = 0, t: Float = 0, melt: Float = 1, wide: Float = 0, rise: Float = 1, fit = SIMD2<Float>(1, 1)
        var bend: Float = 1, frost: Float = 0, light: Float = 1, prism: Float = 1, edge: Float = 1, dim: Float = 0, count: Float = 9, big: Float = 1, folds: Float = 7, thick: Float = 1
        var bright: Float = 1, tint = SIMD4<Float>.zero
    }
    private let device: MTLDevice, queue: MTLCommandQueue, pipe: MTLRenderPipelineState
    private let painted: Painted                    // Blossoms, Neon City, Pixels and Clockwork
    /// your own picture or video, and the last frame of it for as long as the graphics chip needs it
    private var own: (kind: String, still: MTLTexture?, film: Film?)?, shown: CVMetalTexture?, cache: CVMetalTextureCache?
    private var wall: (key: String, at: Date, texture: MTLTexture)?, signs: (key: String, old: Shape, new: Shape, since: Double)?, ink: (key: String, texture: MTLTexture)?, target: MTLTexture?, between: MTLTexture?          // between: before it becomes large pixels

    private init?() {
        do {
            guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue() else { return nil }
            let lib = try d.makeLibrary(source: Saver.shader, options: nil), p = MTLRenderPipelineDescriptor()
            p.vertexFunction = lib.makeFunction(name: "corner"); p.fragmentFunction = lib.makeFunction(name: "scene"); p.colorAttachments[0].pixelFormat = .bgra8Unorm
            device = d; queue = q; painted = Painted(d); pipe = try d.makeRenderPipelineState(descriptor: p)
        } catch { log("screensaver: \(error)"); return nil }
    }

    // ---------- a frame ----------
    /// a wallpaper as it is right now: a sun set changes with the sun, a moving one is drawn for this minute. On the main thread
    struct Scene {
        let id, dir: String, moves: Bool
        init(_ w: String) { id = Walls.moving(w) ?? Walls.sun(w)?[Walls.phase()] ?? w; dir = Walls.folder(w) + "/bg/"; moves = Scenery.moves(id) }
    }
    /// the whole deck at one moment, in the size of its wallpaper times k. rise: 0 only the wallpaper, 1 everything there. Only on q
    func frame(_ kind: String, _ b: Board, _ scene: Scene, at t: Double, rise: Double = 1, melts: Bool = false, still: Bool = false, now: Date = Date()) -> CGImage? {
        let (W, H) = Walls.size(b), w = Int(Double(W) * Saver.k), h = Int(Double(H) * Saver.k)
        if target?.width != w || target?.height != h {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false); d.usage = .renderTarget
            #if arch(arm64)
            d.storageMode = .shared
            #else
            d.storageMode = .managed
            #endif
            target = device.makeTexture(descriptor: d)
        }
        let key = "\(b.id) \(scene.dir)"
        if wall?.key != key || Scenery.followsSun(scene.id) && now.timeIntervalSince(wall!.at) > 60 { if let im = Saver.whole(scene, b, now), let x = texture(im, mips: true) { wall = (key, now, x) } }
        let time = Saver.time(now), sign = "\(b.id) \(time)"
        if kind == "clock", signs?.key != sign { if let s = shape(Saver.digits(time, b), b) { signs = (sign, signs?.key.hasPrefix(b.id + " ") == true ? signs!.new : s, s, t) } }
        let date = kind == "clock" && looks[kind]?.date != false ? Saver.date(now) : "", text = "\(b.id) \(date)"
        if ink?.key != text, let im = Saver.words(date, b, w, h), let x = texture(im) { ink = (text, x) }
        var mine: MTLTexture?
        if OwnSavers.folder(kind) != nil { mine = media(kind, at: t, still: still); if mine == nil { return nil } }
        guard let to = target, let wall, let ink, let c = queue.makeCommandBuffer() else { return nil }
        let size = SIMD2(Float(W) / 3, Float(H) / 3), worn = looks[kind] ?? SaverLook(), can = SaverLook.mixes(kind), petals = can.petals && worn.petals == true, flat = can.mosaic && worn.mosaic == true, large = flat || petals && kind == "pixels"
        if large, between?.width != w || between?.height != h {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false); d.usage = [.renderTarget, .shaderRead]; d.storageMode = .private
            between = device.makeTexture(descriptor: d)
        }
        /// what is combined with it
        func mix(_ e: MTLRenderCommandEncoder) -> CGImage? {
            if petals { painted.petals(e, size: size, at: t, rise: rise) }
            guard large, let between else { return finish(c, e, to) }
            e.endEncoding(); let last = MTLRenderPassDescriptor(); last.colorAttachments[0].texture = to; last.colorAttachments[0].loadAction = .dontCare; last.colorAttachments[0].storeAction = .store
            guard let e = c.makeRenderCommandEncoder(descriptor: last) else { return nil }
            painted.mosaic(e, size: size, rise: rise, of: between, grid: Painted.grid(size, kind == "pixels" ? worn.value("big", kind, b) : 0.5), flat: flat); return finish(c, e, to)
        }
        let pass = MTLRenderPassDescriptor(); pass.colorAttachments[0].texture = large ? between ?? to : to; pass.colorAttachments[0].loadAction = .dontCare; pass.colorAttachments[0].storeAction = .store
        guard let e = c.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        if Painted.kinds.contains(kind) { painted.draw(kind, e, b, looks[kind] ?? SaverLook(), size: SIMD2(Float(W) / 3, Float(H) / 3), at: t, rise: rise, wall: wall.texture); return mix(e) }
        var l = Look(size: SIMD2(Float(W) / 3, Float(H) / 3), kind: Float(["clock", "drops", "silk"].firstIndex(of: kind) ?? 3), t: Float(t))
        l.melt = melts ? Float(min(1, max(0, (t - (signs?.since ?? 0)) / 1.6))) : 1; l.wide = Float(b.cols); l.rise = Float(rise)
        e.setRenderPipelineState(pipe)
        if let m = mine { let a = Float(m.width) / Float(m.height), b = Float(W) / Float(H); l.fit = a > b ? SIMD2(b / a, 1) : SIMD2(1, a / b) }       // fills the deck, what is too much is cut off
        let s = looks[kind] ?? SaverLook(); func v(_ id: String) -> Float { s.value(id, kind, b) }
        l.light = v("light")
        if kind == "silk" { l.folds = v("folds").rounded(); l.bright = v("bright") }
        else if mine == nil { l.bend = v("bend"); l.frost = v("frost"); l.prism = v("prism"); l.edge = v("edge"); l.dim = v("dim"); l.tint = s.dyed }
        if kind == "drops" { l.count = v("count").rounded(); l.big = v("big") } else if kind == "clock" { l.thick = v("thick") }
        e.setFragmentBytes(&l, length: MemoryLayout<Look>.stride, index: 0)
        let dye = s.dyes.map { SIMD4<Float>($0, 1) }; e.setFragmentBytes(dye, length: dye.count * 16, index: 1)
        e.setFragmentTexture(wall.texture, index: 0); e.setFragmentTexture(mine ?? (signs?.old ?? nil)?.texture ?? wall.texture, index: 1); e.setFragmentTexture((signs?.new ?? nil)?.texture ?? wall.texture, index: 2); e.setFragmentTexture(ink.texture, index: 3)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        return mix(e)
    }
    private(set) var cost = 0.0                     // ms the graphics chip was busy with the last frame
    private func finish(_ c: MTLCommandBuffer, _ e: MTLRenderCommandEncoder, _ to: MTLTexture) -> CGImage? {
        let w = to.width, h = to.height; e.endEncoding()
        if to.storageMode == .managed, let s = c.makeBlitCommandEncoder() { s.synchronize(resource: to); s.endEncoding() }
        c.commit(); c.waitUntilCompleted(); cost = (c.gpuEndTime - c.gpuStartTime) * 1000
        guard let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: Glass.srgb, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        to.getBytes(g.data!, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        return g.makeImage()
    }
    private func media(_ kind: String, at t: Double, still: Bool) -> MTLTexture? {
        if own?.kind != kind { own = (kind, OwnSavers.folder(kind).flatMap { Glass.load($0 + "/still.jpg") }.flatMap { texture($0, mips: true) }, OwnSavers.video(kind).flatMap { Film($0) }) }
        if still { return own?.still }
        guard let b = own?.film?.frame(at: t) else { return own?.still }
        if cache == nil { CVMetalTextureCacheCreate(nil, nil, device, nil, &cache) }
        guard let cache, CVMetalTextureCacheCreateTextureFromImage(nil, cache, b, nil, .bgra8Unorm, CVPixelBufferGetWidth(b), CVPixelBufferGetHeight(b), 0, &shown) == kCVReturnSuccess else { return own?.still }
        return shown.flatMap(CVMetalTextureGetTexture)
    }
    private func texture(_ im: CGImage, mips: Bool = false) -> MTLTexture? {
        let w = im.width, h = im.height
        guard let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: Glass.srgb, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        g.draw(im, in: CGRect(x: 0, y: 0, width: w, height: h))
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: mips)
        guard let t = device.makeTexture(descriptor: d) else { return nil }
        t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: g.data!, bytesPerRow: w * 4)
        if mips, let c = queue.makeCommandBuffer(), let e = c.makeBlitCommandEncoder() { e.generateMipmaps(for: t); e.endEncoding(); c.commit(); c.waitUntilCompleted() }
        return t
    }

    // ---------- what is in it ----------
    /// The wallpaper in one piece. Only cut ones are on disk: each piece also fills the gap around it, which only shows bent through the glass
    private static func whole(_ s: Scene, _ b: Board, _ now: Date) -> CGImage? {
        if s.moves, Walls.isBuiltIn(s.id) { return Scenery.mover(s.id).frame(b, k: k, at: 0, LivingSky.now(now)) }
        let (W, H) = Walls.size(b), g = Glass.context(Int(Double(W) * k), Int(Double(H) * k)), all = CGRect(x: 0, y: 0, width: g.width, height: g.height)
        g.interpolationQuality = .high
        if Walls.isBuiltIn(s.id), let im = Scenery.picture(s.id, b) {
            g.draw(im, in: all); let c = Walls.dim(im); if c > 0 { g.setFillColor(CGColor(gray: 0, alpha: c)); g.fill(all) }
            return g.makeImage()
        }
        if let im = Glass.load("\(Walls.photos)/\(s.id)/full.jpg") {
            let z = max(CGFloat(g.width) / CGFloat(im.width), CGFloat(g.height) / CGFloat(im.height)), w = CGFloat(im.width) * z, h = CGFloat(im.height) * z
            g.draw(im, in: CGRect(x: (CGFloat(g.width) - w) / 2, y: (CGFloat(g.height) - h) / 2, width: w, height: h)); let c = Walls.dim(s.id, im); if c > 0 { g.setFillColor(CGColor(gray: 0, alpha: c)); g.fill(all) }
            return g.makeImage()
        }
        let parts = Walls.pieces(b, k).compactMap { n, r in Glass.load(s.dir + n + ".png").map { ($0, CGRect(x: r.minX, y: CGFloat(g.height) - r.maxY, width: r.width, height: r.height)) } }
        for (im, r) in parts { g.draw(im, in: r.insetBy(dx: -34, dy: -34)) }
        for (im, r) in parts { g.draw(im, in: r) }
        return g.makeImage()
    }
    /// four digits; with a 12-hour clock the first one may be missing
    static func time(_ d: Date) -> String {
        if let n = ENV["NEO_CLOCK"]?.filter({ $0.isNumber }) { return String(repeating: Connections.h12 ? " " : "0", count: max(0, 4 - n.count)) + n }
        let c = Calendar.current.dateComponents([.hour, .minute], from: d), h = c.hour!
        return Connections.h12 ? String(format: "%2d%02d", h % 12 == 0 ? 12 : h % 12, c.minute!) : String(format: "%02d%02d", h, c.minute!)
    }
    /// as the Infobar writes it
    static func date(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: Connections.monthFirst ? "en_US" : "en_GB"); f.dateFormat = Connections.monthFirst ? "EEEE, MMMM d" : "EEEE d MMMM"; return f.string(from: d)
    }
    /// The digits, each on its own columns; an odd number of columns leaves the middle one for the colon. In key units, from the bottom left.
    /// They are laid out as if the keys were only 8 units apart and then pulled over the real gaps: the waist of an 8 must not be lost in one
    static func digits(_ s: String, _ b: Board) -> CGPath {
        let top = CGFloat(Walls.size(b).1) / 3, x0 = b.dials > 0 ? b.place(0).minX : 0, dx = b.dials > 0 ? b.dx : CGFloat(388) / 3, dy = b.dials > 0 ? CGFloat(126) : CGFloat(388) / 3, near: CGFloat = 104
        let n = b.cols / 4, odd = b.cols % 2 == 1, tallest = CGFloat(b.rows) * near - 8, all = CGMutablePath()
        var last = CGPoint.zero
        /// from the laid out place to the real one, along one axis
        func pull(_ v: CGFloat, _ step: CGFloat) -> CGFloat { let i = (v / near).rounded(.down), r = v - i * near; return i * step + (r <= 96 ? r : 96 + (r - 96) * (step - 96) / 8) }
        func put(_ c: Character, _ x: CGFloat, _ width: CGFloat) {
            guard c != " " else { return }
            let tall = min(tallest - 8, (width - 6) * 2.5), f = NSFont.systemFont(ofSize: tall / 0.705, weight: .bold, width: .compressed) as CTFont
            var g: [CGGlyph] = [0], u = Array(String(c).utf16); CTFontGetGlyphsForCharacters(f, &u, &g, 1)
            guard let p = CTFontCreatePathForGlyph(f, g[0], nil) else { return }
            let q = p.boundingBoxOfPath, sx = c == ":" ? 1 : min(1.12, (width - 6) / max(q.width, tall * 0.3)), sy = c == ":" ? 1 : tall / q.height
            var m = CGAffineTransform(translationX: x + width / 2 - q.midX * sx, y: tallest / 2 + q.midY * sy).scaledBy(x: sx, y: -sy)       // from the top left
            let flat = p.copy(using: &m)!.flattened(threshold: 0.2)
            func at(_ p: CGPoint) -> CGPoint { CGPoint(x: x0 + pull(p.x, dx), y: top - pull(p.y, dy)) }
            flat.applyWithBlock { e in
                switch e.pointee.type {
                case .moveToPoint: all.move(to: at(e.pointee.points[0]))
                case .addLineToPoint: let to = e.pointee.points[0], from = last; for k in 1...12 { let r = CGFloat(k) / 12; all.addLine(to: at(CGPoint(x: from.x + (to.x - from.x) * r, y: from.y + (to.y - from.y) * r))) }
                default: all.closeSubpath()
                }
                if e.pointee.type != .closeSubpath { last = e.pointee.points[0] }
            }
        }
        for (i, c) in s.enumerated() {
            if n > 0 { put(c, CGFloat(i * n + (odd && i > 1 ? 1 : 0)) * near, CGFloat(n) * near - 8) }
            else { let cell = (CGFloat(b.cols) * near - 8) / 4; put(c, cell * CGFloat(i), cell) }
        }
        if n > 0, odd { put(":", CGFloat(2 * n) * near, 96) }
        return all
    }
    /// how far every point is from the outline, 1 pixel per key unit, up to 64 units
    private func shape(_ p: CGPath, _ b: Board) -> Shape? {
        let (W, H) = Walls.size(b), w = W / 3, h = H / 3, k = 4, g = CGContext(data: nil, width: w * k, height: h * k, bitsPerComponent: 8, bytesPerRow: w * k, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        g.scaleBy(x: CGFloat(k), y: CGFloat(k)); g.setFillColor(gray: 1, alpha: 1); g.addPath(p); g.fillPath()
        let px = g.data!.bindMemory(to: UInt8.self, capacity: w * h * k * k), far: Float = 1e9
        /// Felzenszwalb: squared distances along one line
        func line(_ f: inout [Float], _ n: Int, _ v: inout [Int], _ z: inout [Float], _ d: inout [Float]) {
            var j = 0; v[0] = 0; z[0] = -far; z[1] = far
            for q in 1..<n {
                func cut() -> Float { let a = v[j]; return ((f[q] + Float(q * q)) - (f[a] + Float(a * a))) / Float(2 * (q - a)) }
                var s = cut(); while s <= z[j] { j -= 1; s = cut() }
                j += 1; v[j] = q; z[j] = s; z[j + 1] = far
            }
            j = 0; for q in 0..<n { while z[j + 1] < Float(q) { j += 1 }; let a = q - v[j]; d[q] = Float(a * a) + f[v[j]] }
            for q in 0..<n { f[q] = d[q] }
        }
        func distances(_ inside: Bool) -> [Float] {
            let w = w * k, h = h * k, m = max(w, h) + 1
            var a = (0..<w * h).map { (px[$0] > 127) == inside ? Float(0) : Float(1e8) }, v = [Int](repeating: 0, count: m), z = [Float](repeating: 0, count: m + 1), d = z, f = z
            for x in 0..<w { for y in 0..<h { f[y] = a[y * w + x] }; line(&f, h, &v, &z, &d); for y in 0..<h { a[y * w + x] = f[y] } }
            for y in 0..<h { for x in 0..<w { f[x] = a[y * w + x] }; line(&f, w, &v, &z, &d); for x in 0..<w { a[y * w + x] = f[x] } }
            return a
        }
        // corners like poured glass: measured from the shape without its outermost 5 units, whose surroundings are round everywhere
        let n = w * k * h * k, inn = distances(false), round = Float(5 * k); for i in 0..<n { px[i] = inn[i] > round * round ? 255 : 0 }
        let core = distances(false), out = distances(true)
        var v = [UInt16](repeating: 0, count: n)
        for i in 0..<n { let d = (core[i].squareRoot() - out[i].squareRoot() + round) / Float(k); v[i] = UInt16(max(0, min(1, d / 128 + 0.5)) * 65535) }
        let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r16Unorm, width: w * k, height: h * k, mipmapped: false)
        guard let x = device.makeTexture(descriptor: t) else { return nil }
        x.replace(region: MTLRegionMake2D(0, 0, w * k, h * k), mipmapLevel: 0, withBytes: v, bytesPerRow: w * k * 2)
        return Shape(w: w, h: h, texture: x)
    }
    /// the date, on the Infobar or the touch strip
    static func words(_ s: String, _ b: Board, _ w: Int, _ h: Int) -> CGImage? {
        let g = Glass.context(w, h)
        if !s.isEmpty, let r = Walls.pieces(b, k).first(where: { $0.0 == "infobar" || $0.0 == "strip" })?.1 {
            let box = CGRect(x: r.minX, y: CGFloat(h) - r.maxY, width: r.width, height: r.height)
            var z = b.dials > 0 ? 76.0 : 40.0, l: CTLine, q: CGRect
            repeat { l = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: z, weight: .semibold), .foregroundColor: NSColor.white])); q = CTLineGetBoundsWithOptions(l, [.useOpticalBounds]); z -= 2 } while q.width > box.width - 40 && z > 12
            g.setShadow(offset: CGSize(width: 0, height: -2), blur: 10, color: CGColor(gray: 0, alpha: 0.45))
            g.textPosition = CGPoint(x: box.midX - q.width / 2, y: box.midY - (z + 2) * 0.352); CTLineDraw(l, g)
        }
        return g.makeImage()
    }

    // ---------- on the deck ----------
    private let q = DispatchQueue(label: "saver", qos: .userInitiated)
    private(set) var running: String?                            // on the main thread
    private var timer: DispatchSourceTimer?, busy: NSObjectProtocol?
    private(set) var frames = 0, times: [Double] = [], sent = 0
    /// for the window: the displays in the size of `Board.face`, clear in between. Only drawn while a SaverFace is there
    private(set) var face: CGImage?
    let views = NSHashTable<NSView>.weakObjects()
    var mirrors: Int { views.allObjects.filter { $0.window?.isVisible == true }.count }
    private var looks: [String: SaverLook] = [:]                // on q: how each one is adjusted
    /// at once, also while it runs
    func wear(_ kind: String, _ l: SaverLook) { q.async { self.looks[kind] = l; self.drawn = "" } }
    private var watched = false, drawn = ""                     // on q: whether anyone sees the window, and what the still picture shows
    /// the window came or went. In low power the next picture may be a minute away, so there is one right now
    func look() { let w = mirrors > 0; q.async { if w, !self.watched { self.drawn = "" }; self.watched = w } }
    static let changed = Notification.Name("saver frame")

    /// Begins. lamps: how bright the touch lights are if they follow the picture, and whether each has only one color; nil: they stay as they are.
    /// glow: the colors of the lights, for the window.
    /// scene: asked once a minute on the main thread, the sun may have moved on
    func start(_ kind: String, _ painter: Painter, lamps: (power: Double, flat: Bool)?, glow: @escaping ([[[Double]]]) -> Void = { _ in }, scene: @escaping () -> Scene) {
        stop(); running = kind; frames = 0; times = []; sent = 0; painter.cover(true); wear(kind, Prefs.shared.look(kind))
        look()
        // without this macOS lets a program without a window draw only now and then. The Mac may still go to sleep
        busy = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "screensaver")
        let b = Board.now, began = Date(), t0 = FAKE == nil ? Double.random(in: 0...900) : 10
        var now = scene(), asked = Date(), last: [Int: [[UInt8]]] = [:], n = 0, turn = 0, flow = t0, before = 0.0       // flow: the time in it, which can run faster or slower
        let photo = OwnSavers.folder(kind) != nil && OwnSavers.video(kind) == nil
        let x = DispatchSource.makeTimerSource(queue: q); timer = x
        x.setEventHandler { [weak self, weak x, weak painter] in
            guard let self, let painter, let x, !x.isCancelled else { return }
            // low power: a still picture, new when the clock or the sun moves on. Your own picture is still anyway, once it is there
            let low = Power.low, t = Date().timeIntervalSince(began), still = low || photo, mark = still ? photo ? "own" : Saver.time(Date()) + now.dir : ""
            if still, mark == self.drawn, n > 0, low || t > 2 { return }
            turn += 1; flow += (t - before) * Double(self.looks[kind]?.value("speed", kind, b) ?? 1); before = t
            if kind == "clock", self.looks[kind]?.petals != true, !low, t > 2, turn % 4 != 0, t0 + t - (self.signs?.since ?? 0) > 1.8 { return }       // only the light on its glass moves, slowly
            self.drawn = mark; n += 1
            if Date().timeIntervalSince(asked) > 60 { asked = Date(); DispatchQueue.main.async { let s = scene(); self.q.async { now = s } } }
            autoreleasepool {
                let c = Date(), e = low ? 1 : min(1, t / 1.8)
                guard let im = self.frame(kind, b, now, at: low ? t0 : flow, rise: e * e * (3 - 2 * e), melts: !low, still: still) else { return }
                var parts: [String: CGImage] = [:]; for (name, r) in Walls.pieces(b, Saver.k) { parts[name] = name == "infobar" ? Saver.bar(im, r) : im.cropping(to: r) }
                let slots = Array(b.slots); var new = [[[UInt8]]](repeating: [], count: slots.count)
                new.withUnsafeMutableBufferPointer { p in let p = UncheckedBox(p); DispatchQueue.concurrentPerform(iterations: slots.count) { i in
                    if let c = parts[GlassRoom.piece(slots[i])] { p.v[i] = b.packets(slots[i], c, quality: 0.9) }
                } }
                var out = slots.indices.filter { !new[$0].isEmpty && last[slots[$0]] != new[$0] }.map { i in last[slots[i]] = new[i]; return new[i] }      // only keys that changed
                if b.touch, let lamps, low || n % 4 == 1, let l = parts["touch0"], let r = parts["touch1"] {
                    let g = Walls.glow([l, r], lamps.flat ? 1 : 8); DispatchQueue.main.async { if self.running == kind { glow(g) } }
                    for (i, s) in g.enumerated() { out.append(Painter.stripPackets(b.keys + i, s.map { Deck.led($0, lamps.power) })) }
                }
                painter.paint(out)
                let f = self.watched ? Saver.window(parts, b) : nil, ms = -c.timeIntervalSinceNow * 1000, many = out.count
                DispatchQueue.main.async {
                    guard self.running == kind else { return }
                    self.look()
                    self.frames += 1; self.sent += many; self.times.append(ms); if self.times.count > 300 { self.times.removeFirst(100) }
                    if let f { self.face = f; NotificationCenter.default.post(name: Saver.changed, object: nil) }
                }
            }
        }
        x.schedule(deadline: .now(), repeating: 1 / Saver.fps, leeway: .milliseconds(4)); x.resume()
    }
    func stop() {
        guard running != nil else { return }
        running = nil; timer?.cancel(); timer = nil; face = nil
        if let b = busy { ProcessInfo.processInfo.endActivity(b); busy = nil }
        q.async { [self] in target = nil; between = nil; wall = nil; signs = nil; ink = nil; own = nil; shown = nil }           // the next one may be hours away
    }
    /// a small picture for the settings
    func thumb(_ kind: String, _ scene: Scene, _ done: @escaping (CGImage) -> Void) {
        if OwnSavers.folder(kind) != nil { DispatchQueue.global(qos: .userInitiated).async { if let im = OwnSavers.thumb(kind) { DispatchQueue.main.async { done(im) } } }; return }
        let b = Board.now; wear(kind, Prefs.shared.look(kind))
        q.async { [self] in
            guard let im = frame(kind, b, scene, at: 12) else { return }
            let w = CGFloat(im.width), h = min(CGFloat(im.height), w / 1.6), v = min(w, h * 1.6)
            guard let c = im.cropping(to: CGRect(x: (w - v) / 2, y: 0, width: v, height: h)) else { return }
            let g = Glass.context(480, 300); g.interpolationQuality = .high; g.draw(c, in: CGRect(x: 0, y: 0, width: 480, height: 300)); let r = g.makeImage()!
            DispatchQueue.main.async { done(r) }
        }
    }
    /// The Infobar's display (248 x 58) is a bit bigger than its piece of a wallpaper (232 x 50), whose edges are stretched for it.
    /// Here is a whole picture to take it from; only the lowest 4 lines, below it, are mirrored
    private static func bar(_ im: CGImage, _ r: CGRect) -> CGImage? {
        let z = r.width / 232, g = Glass.context(496, 116), from = CGRect(x: r.minX - 5 * z, y: r.minY - 4 * z, width: 248 * z, height: 54 * z)
        guard let c = im.cropping(to: from), let low = im.cropping(to: CGRect(x: from.minX, y: from.maxY - 4 * z, width: from.width, height: 4 * z)) else { return nil }
        g.interpolationQuality = .high; g.draw(c, in: CGRect(x: 0, y: 8, width: 496, height: 108))
        g.translateBy(x: 0, y: 8); g.scaleBy(x: 1, y: -1); g.draw(low, in: CGRect(x: 0, y: 0, width: 496, height: 8)); return g.makeImage()
    }
    /// the displays as they lie in the window's deck
    private static func window(_ parts: [String: CGImage], _ b: Board) -> CGImage? {
        let k: CGFloat = 1.5, g = Glass.context(Int(b.face.width * k), Int(b.face.height * k)), H = b.face.height
        for i in b.slots {
            guard let c = parts[GlassRoom.piece(i)] else { continue }
            let art = Board.cased, r = i < b.keys ? Studio.rect(i).insetBy(dx: art ? -5 : 0, dy: art ? -5 : 0) : b.dials > 0 ? Studio.rect(i) : Studio.barShown.0
            let to = CGRect(x: r.minX * k, y: (H - r.maxY) * k, width: r.width * k, height: r.height * k), z = (art ? 0 : i == b.bar ? 10 : 14) * k
            g.saveGState(); g.addPath(CGPath(roundedRect: to, cornerWidth: z, cornerHeight: z, transform: nil)); g.clip(); g.draw(c, in: to); g.restoreGState()
        }
        return g.makeImage()
    }

    // ---------- pictures for drafts and tests ----------
    /// as it looks on the deck: only the displays, black in between
    static func deck(_ im: CGImage, _ b: Board) -> CGImage {
        let m = 24, g = Glass.context(im.width + 2 * m, im.height + 2 * m); g.setFillColor(CGColor(gray: 0, alpha: 1)); g.fill(CGRect(x: 0, y: 0, width: g.width, height: g.height))
        for (n, r) in Walls.pieces(b, k) where !n.contains("gap") {
            guard let c = im.cropping(to: r) else { continue }
            let q = CGRect(x: r.minX + CGFloat(m), y: CGFloat(im.height + m) - r.maxY, width: r.width, height: r.height)
            g.saveGState(); g.addPath(CGPath(roundedRect: q, cornerWidth: n == "strip" ? 20 : 26, cornerHeight: n == "strip" ? 20 : 26, transform: nil)); g.clip(); g.draw(c, in: q); g.restoreGState()
        }
        return g.makeImage()!
    }

    static func drafts(_ dir: String, _ b: Board, _ wall: String, _ look: String?, _ only: String? = nil) -> Int32 {
        Board.now = b
        guard let s = Saver() else { print("no graphics chip"); return 1 }
        if let look { guard let l = try? JSONDecoder().decode(SaverLook.self, from: Data(look.utf8)) else { print("not a look: \(look)"); return 1 }; for k in all { s.looks[k.0] = l } }
        for (id, _, _) in all where only == nil || only == id {
            for (n, t) in [("1", 12.0), ("2", 60.0)] {
                let t0 = Date(); guard let im = s.frame(id, b, Scene(wall), at: t) else { print("no picture of \(id)"); return 1 }
                print(String(format: "%@ %.1f ms", id, -t0.timeIntervalSinceNow * 1000)); Glass.save(deck(im, b), "\(dir)/\(b.id)-\(id)\(n).png")
            }
            if id == "clockwork" { let (W, H) = Walls.size(b); for z in [0.6, 1, 1.6] { let m = Painted.mesh(SIMD2(Float(W) / 3, Float(H) / 3), Float(z)); print(String(format: "MESH %@ pairs=%d worst=%.3f", b.id, m.pairs, m.worst)) } }
            // without a break, or the chip runs slowly; and whether it goes on from its end to its beginning as if nothing were
            var c: [Double] = []; for i in 0..<60 { autoreleasepool { _ = s.frame(id, b, Scene(wall), at: 20 + Double(i) / 20); c.append(s.cost) } }
            func shot(_ t: Double) -> [UInt8] { s.frame(id, b, Scene(wall), at: t).map { Array($0.dataProvider!.data! as Data) } ?? [] }
            func apart(_ a: [UInt8], _ b: [UInt8]) -> Double { a.count == b.count ? stride(from: 0, to: a.count, by: 37).reduce(0.0) { $0 + abs(Double(a[$1]) - Double(b[$1])) } / Double(max(1, a.count / 37)) : 255 }
            print(String(format: "CHIP %@ %@ %.2f ms", b.id, id, c.sorted()[30]))
            if Painted.kinds.contains(id), look != nil || only != nil || b === Board.neo { let L = Painted.loop; var step = 0.0; for i in 0..<8 { let t = 40 + Double(i) / 20; step = max(step, apart(shot(t), shot(t + 0.05))) }; print(String(format: "LOOP %@ step=%.3f over=%.3f", id, step, apart(shot(L - 0.025), shot(L + 0.025)))) }
        }
        return 0
    }

    // ---------- the shader ----------
    static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Look { float2 size; float kind, t, melt, wide, rise; float2 fit; float bend, frost, light, prism, edge, dim, count, big, folds, thick, bright; float4 tint; };
    struct Point { float4 at [[position]]; float2 uv; };
    vertex Point corner(uint i [[vertex_id]]) { float2 p = float2((i << 1) & 2, i & 2); return { float4(p * float2(2, -2) + float2(-1, 1), 0, 1), p }; }
    constexpr sampler soft(filter::linear, mip_filter::linear, address::mirrored_repeat);

    float melt(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return max(a, b) + h * h * k * 0.25; }       // two drops flow together

    /// how deep a point lies inside the glass, in key units; outside negative
    float depth(float2 p, constant Look& u, texture2d<float> a, texture2d<float> b) {
        if (u.kind < 0.5) {
            float x = (a.sample(soft, p / u.size).r - 0.5) * 128, y = (b.sample(soft, p / u.size).r - 0.5) * 128;
            float m = smoothstep(0.0, 1.0, u.melt);
            return mix(x, y, m) + 5 * sin(m * M_PI_F) - 26 * (1 - u.rise) + 12 * (u.thick - 1);        // while it melts it swells a little; at first it pours out of its middle
        }
        float d = -1e4, r0 = (u.size.y < 300 ? 40 : 46) * u.big;
        for (int i = 0; i < int(u.count); i++) {
            float f = float(i), r = r0 * (0.55 + 0.75 * fract(f * 0.618 + 0.2)), s = 0.045 + 0.05 * fract(f * 0.377), e = f * 2.4;
            float2 c = u.size * float2(0.5 + 0.5 * sin(u.t * s + e) * (0.9 + 0.12 * sin(u.t * 0.031 + e)), 0.5 + 0.54 * sin(u.t * s * 1.31 + e * 1.7 + 0.6 * sin(u.t * 0.05 + f)));
            float2 q = p - c; q *= 1 + 0.05 * float2(sin(u.t * 0.7 + e), -sin(u.t * 0.7 + e));                  // they wobble
            d = melt(d, r - length(q), 46);
        }
        return d - 70 * (1 - u.rise);
    }
    float3 picture(texture2d<float> w, float2 p, constant Look& u, float blur) {
        return w.sample(soft, p / u.size, level(blur)).rgb;                 // it stays where it is behind the buttons: only they go, and glass comes
    }
    /// the same through frosted glass: from many places around the point
    float3 frosted(texture2d<float> w, float2 p, constant Look& u, float blur) {
        if (u.frost < 0.005) return picture(w, p, u, blur);
        float3 c = 0; float r = 26 * u.frost, near = blur + 2.6 * u.frost;
        for (int i = 0; i < 12; i++) { float a = 2.39996 * i, z = r * sqrt((i + 0.5) / 12); c += picture(w, p + z * float2(cos(a), sin(a)), u, near); }
        return c / 12;
    }
    float3 glass(float2 p, constant Look& u, texture2d<float> w, texture2d<float> a, texture2d<float> b) {
        bool drops = u.kind > 0.5;
        float d = depth(p, u, a, b), e = 0.75, rim = (drops ? 34 : 13) * u.edge;
        float3 back = picture(w, p, u, 0);
        back *= mix(1.0, 1 - u.dim, u.rise);                                       // the digits need a calm picture behind them
        float shade = smoothstep(-26.0, 6.0, depth(p - float2(0, 9), u, a, b));
        back *= 1 - 0.42 * shade;
        e = drops ? 2.0 : 1.5; float2 g = float2(depth(p + float2(e, 0), u, a, b) - depth(p - float2(e, 0), u, a, b), depth(p + float2(0, e), u, a, b) - depth(p - float2(0, e), u, a, b)) / (2 * e);
        float x = clamp(d / rim, 0.0, 1.0), slope = (1 - x) / sqrt(max(0.04, 1 - (1 - x) * (1 - x)));                         // a round edge, flat inside
        float bend = min(slope, 3.2) * (drops ? 26 : 17) * u.bend;
        float3 c;
        for (int i = 0; i < 3; i++) c[i] = frosted(w, p + g * bend * (1 + 0.16 * u.prism * (i - 1)), u, drops ? 0.6 : 1.6)[i];           // the colors split at the edge
        float2 n = g * min(slope, 3.0), l = normalize(float2(-0.6 + 0.35 * sin(u.t * 0.21), -1));
        float up = dot(normalize(g + 1e-5), -l), edge = exp(-max(d, 0.0) / (drops ? 2.4 : 1.7));
        c = mix(c * 1.18, float3(1), (drops ? 0.06 : 0.27) + 0.24 * u.frost);
        c = mix(c, u.tint.rgb * (0.28 + 0.95 * dot(c, float3(0.30, 0.59, 0.11))), u.tint.a);
        c += u.light * edge * (0.85 * pow(max(up, 0.0), 2.0) + 0.42 * pow(max(-up, 0.0), 3.0) + 0.10);
        c += u.light * (drops ? 0.26 : 0.10) * pow(max(0.0, dot(normalize(float3(-n, 1.3)), normalize(float3(l * float2(1, 1), 1.1)))), drops ? 26.0 : 14.0);
        return mix(back, c, smoothstep(-0.55, 0.55, d));
    }
    float3 dye(float h, constant float4* c) {                             // through its five colors and back
        float x = fract(h) * 5; int i = int(x); return mix(c[i].rgb, c[(i + 1) % 5].rgb, smoothstep(0.0, 1.0, x - i));
    }
    float3 silk(float2 p, constant Look& u, constant float4* dyes) {
        float2 q = p / 484; float t = u.t * 0.08, tall = u.size.y / 484, y = q.y / tall;
        float3 c = mix(dyes[5].rgb, dyes[6].rgb, y); float gap = 7 / u.folds;                              // fewer lie further apart and are wider
        for (int i = 0; i < int(u.folds); i++) {
            float f = float(i), a = f * 1.7, k1 = 1.9 + 0.31 * f, k2 = 4.6 - 0.35 * f, s1 = t * (1.1 + 0.19 * f), s2 = t * 1.6;
            float m = -0.06 + 0.15 * f * gap + 0.17 * sin(q.x * k1 + s1 + a) + 0.07 * sin(q.x * k2 - s2 + a * 2.3);
            float tilt = 0.17 * k1 * cos(q.x * k1 + s1 + a) + 0.07 * k2 * cos(q.x * k2 - s2 + a * 2.3);                       // how steep the cloth lies here
            float wide = (0.34 + 0.13 * sin(q.x * 2.3 - t * 1.2 + a * 1.3)) * pow(gap, 0.75), d = (y - m) / wide;                                 // 0 at the fold, 1 where it ends
            float3 col = mix(dye(0.02 + 0.125 * f + 0.05 * sin(t * 0.5 + q.x), dyes), dye(0.16 + 0.125 * f + 0.06 * sin(t * 0.4), dyes), saturate(d));
            float light = 0.62 + 0.30 * sin(d * 5.2 + tilt * 1.6 + a) + 0.16 * tilt;                                         // soft waves in it catch the light
            float body = smoothstep(0.0, 0.02, d) * pow(saturate(1 - d), 1.2);
            c = mix(c, col * max(light, 0.12), body * 0.86);
            c *= 1 - 0.35 * smoothstep(-0.16, 0.0, d) * step(d, 0.0);                                                         // its shadow on the one behind
            c += u.light * mix(col, float3(1), 0.45) * 0.50 * exp(-abs(d - 0.012) * 70) * (0.55 + 0.45 * sin(q.x * 4 + a + t * 2));     // the lit fold
        }
        return 1 - exp(-c * 1.5 * u.bright);
    }
    fragment float4 scene(Point i [[stage_in]], constant Look& u [[buffer(0)]], constant float4* dyes [[buffer(1)]], texture2d<float> w [[texture(0)]], texture2d<float> a [[texture(1)]], texture2d<float> b [[texture(2)]], texture2d<float> ink [[texture(3)]]) {
        float2 p = i.uv * u.size; float3 c = u.kind > 2.5 ? mix(picture(w, p, u, 0), a.sample(soft, (i.uv - 0.5) * u.fit + 0.5).rgb, u.rise) : u.kind > 1.5 ? mix(picture(w, p, u, 0), silk(p, u, dyes), u.rise) : glass(p, u, w, a, b);
        float4 t = ink.sample(soft, i.uv) * u.rise; c = c * (1 - t.a) + t.rgb;
        c += (fract(sin(dot(i.at.xy, float2(12.9898, 78.233))) * 43758.5453) - 0.5) / 255;                                      // no bands in soft gradients
        return float4(saturate(c), 1);
    }
    """
}

/// lets several threads fill one array, each its own place
private struct UncheckedBox<T>: @unchecked Sendable { var v: UnsafeMutableBufferPointer<T>; init(_ v: UnsafeMutableBufferPointer<T>) { self.v = v } }

/// the screensaver on the deck in the window, above the keys and below the case
struct SaverFace: NSViewRepresentable {
    final class V: NSView {
        override init(frame: NSRect) {
            super.init(frame: frame); wantsLayer = true; layer!.contentsGravity = .resize
            Saver.shared?.views.add(self); NotificationCenter.default.addObserver(self, selector: #selector(show), name: Saver.changed, object: nil)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func viewDidMoveToWindow() { Saver.shared?.look() }
        @objc func show() { CATransaction.begin(); CATransaction.setDisableActions(true); layer!.contents = Saver.shared?.face; CATransaction.commit() }
    }
    func makeNSView(context: Context) -> V { let v = V(frame: .zero); v.show(); return v }
    func updateNSView(_ v: V, context: Context) {}
}
