// Draws the solid deck with Metal: the case, the clear keys and what they do to the light. One drawing for everything:
// Try shows it turned in space with the displays in it, Edit gets a picture of it from the front that is clear where the displays are.
import AppKit
import Metal
import simd

/// how the deck is held. t: 0 straight from the front without perspective, 1 in space
struct Pose: Equatable {
    var yaw = -22.0, pitch = 24.0, t = 1.0
    static let home = Pose()
    var far = 400.0                                 // distance of the eye in mm
    var turn: simd_float3x3 {
        let a = Float(yaw * t * .pi / 180), b = Float(pitch * t * .pi / 180)
        let Y = simd_float3x3(rows: [SIMD3(cos(a), 0, sin(a)), SIMD3(0, 1, 0), SIMD3(-sin(a), 0, cos(a))]), X = simd_float3x3(rows: [SIMD3(1, 0, 0), SIMD3(0, cos(b), sin(b)), SIMD3(0, -sin(b), cos(b))])
        return X * Y
    }
    /// it turns around a point inside it
    static let pivot = SIMD3<Float>(0, 0, -8)
    /// outline of the deck in mm and the points that reach furthest out, so it can stay as large as the flat one and in the middle
    var box = SIMD2(107.0, 78.0), hull: [SIMD3<Float>] = []
    /// the same for this deck
    func of(_ s: Solid) -> Pose { var p = self; p.box = s.size; p.hull = s.hull; p.far = s.far; return p }
    private func turned(_ p: SIMD3<Float>) -> SIMD2<Double> { let v = turn * (p - Pose.pivot), w = 1 - v.z * Float(t / far); return SIMD2(Double(v.x / w), Double(v.y / w)) }
    /// size and middle that make it fill the same place from every side
    var fit: (size: Double, middle: SIMD2<Double>) {
        if hull.isEmpty { return (1, SIMD2(0, 0)) }
        var a = SIMD2(1e9, 1e9), b = -a; for p in hull { let v = turned(p); a = simd_min(a, v); b = simd_max(b, v) }
        let d = b - a; return (min(1, box.x / d.x, box.y / d.y) * (1 - 0.02 * t), (a + b) / 2)
    }
    /// a point of the deck -> mm in the window from its middle, y up
    func shown(_ p: SIMD3<Float>) -> SIMD2<Double> { let f = fit; return (turned(p) - f.middle) * f.size }
    /// back again, onto the plane at height z
    func flat(_ s: SIMD2<Double>, _ z: Double) -> SIMD2<Double> {
        let f = fit, e = Float(t / far), q = SIMD2<Float>(s / f.size + f.middle), R = turn.transpose          // the points a ray from the eye goes through: (q * w, z) with w = 1 - z e
        let A = R * SIMD3(q.x, q.y, 0) + Pose.pivot, D = R * SIMD3(-q.x * e, -q.y * e, 1), k = (Float(z) - A.z) / D.z, p = A + D * k
        return SIMD2(Double(p.x), Double(p.y))
    }
}

final class Render {
    static let shared = Render()
    static var finish = Finish.black
    enum Finish: String { case black, white }
    struct State {
        var pose = Pose(), finish = Finish.black, deep: [Double] = []            // deep: how far each key is down, 0 to 1
        var turned: [Double] = [], pushed: [Double] = []                         // the dials: degrees, and how far down
        var lamps: [[SIMD4<Float>]] = [], glow = 0.0                             // colors along each touch light, and how far it shines
        var light = false                                                       // fewer calculations per pixel, for low power
        var clear = false                                                       // displays let the window below through instead
        var span = SIMD2<Double>(1, 1), middle = SIMD2<Double>(0, 0)             // mm the picture shows, and what is in its middle
    }
    private struct Uniforms {
        var clip = matrix_identity_float4x4, turn = matrix_identity_float4x4
        var eye = SIMD4<Float>(), shell = SIMD4<Float>(), shape = SIMD4<Float>(), bar = SIMD4<Float>(), count = SIMD4<Float>(), glow = SIMD4<Float>(), pivot = SIMD4<Float>()
        var lampAt = (SIMD4<Float>(), SIMD4<Float>())
        // measures of the model, all halved where they are sizes
        var key = SIMD4<Float>(), well = SIMD4<Float>(), show = SIMD4<Float>(), grid = SIMD4<Float>(), pane = SIMD4<Float>(), film = SIMD4<Float>(), back = SIMD4<Float>(), stand = SIMD4<Float>(), slot = SIMD4<Float>(), house = SIMD4<Float>(), pit = SIMD4<Float>(), dial = SIMD4<Float>()
    }
    let device: MTLDevice, queue: MTLCommandQueue
    private struct Pipes { let shell, block, dial, shade: MTLRenderPipelineState }
    private var ready: [Bool: Pipes] = [:]                                       // light or not; the light ones are compiled when they are needed first
    private let depth, noDepth: MTLDepthStencilState, black: MTLTexture
    private typealias Part = (points: MTLBuffer, faces: MTLBuffer, count: Int)
    private var solids: [String: (Solid, body: Part, cap: Part)] = [:]
    private let knob: Part
    static let format = MTLPixelFormat.bgra8Unorm_srgb, samples = 4

    private init?() {
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue() else { return nil }
        device = d; queue = q
        let z = MTLDepthStencilDescriptor(); z.depthCompareFunction = .greater; z.isDepthWriteEnabled = true
        let o = MTLDepthStencilDescriptor()
        let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Render.format, width: 1, height: 1, mipmapped: false)
        guard let a = d.makeDepthStencilState(descriptor: z), let b = d.makeDepthStencilState(descriptor: o), let x = d.makeTexture(descriptor: t), let c = Render.load(Solid.knob, d) else { return nil }
        x.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: [UInt8(0), 0, 0, 255], bytesPerRow: 4)
        depth = a; noDepth = b; black = x; knob = c
        if pipes(false) == nil { return nil }
    }
    /// light: a clear key is calculated once per pixel instead of four times, and light bounces less often inside it
    private func pipes(_ light: Bool) -> Pipes? {
        if let p = ready[light] { return p }
        do {
            let o = MTLCompileOptions(); if light { o.preprocessorMacros = ["LIGHT": 1 as NSNumber] }
            let lib = try device.makeLibrary(source: Render.shader, options: o)
            func pipe(_ v: String, _ f: String) throws -> MTLRenderPipelineState {
                let p = MTLRenderPipelineDescriptor(); p.vertexFunction = lib.makeFunction(name: v); p.fragmentFunction = lib.makeFunction(name: f); p.rasterSampleCount = Render.samples; p.depthAttachmentPixelFormat = .depth32Float
                let c = p.colorAttachments[0]!; c.pixelFormat = Render.format; c.isBlendingEnabled = true; c.sourceRGBBlendFactor = .one; c.sourceAlphaBlendFactor = .one; c.destinationRGBBlendFactor = .oneMinusSourceAlpha; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
                return try device.makeRenderPipelineState(descriptor: p)
            }
            ready[light] = Pipes(shell: try pipe("shellV", "shellF"), block: try pipe("blockV", "blockF"), dial: try pipe("dialV", "dialF"), shade: try pipe("shadeV", "shadeF"))
        } catch { log("3D: \(error)") }
        return ready[light]
    }
    private static func load(_ m: Mesh, _ d: MTLDevice) -> Part? {
        guard let a = d.makeBuffer(bytes: m.points, length: m.points.count * MemoryLayout<Corner>.stride), let b = d.makeBuffer(bytes: m.faces, length: m.faces.count * 4) else { return nil }
        return (a, b, m.faces.count)
    }
    private func solid(_ b: Board) -> (Solid, body: Part, cap: Part)? {
        if let s = solids[b.id] { return s }
        let s = Solid(b); guard let m = Render.load(s.body, device), let c = Render.load(s.block, device) else { return nil }
        solids[b.id] = (s, m, c); return solids[b.id]
    }
    /// picture of a display for the shader, smaller sizes included so it stays calm while it turns
    func texture(_ im: CGImage) -> MTLTexture? {
        let w = im.width, h = im.height, d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Render.format, width: w, height: h, mipmapped: true); d.usage = .shaderRead
        guard let t = device.makeTexture(descriptor: d), let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), let c = queue.makeCommandBuffer(), let e = c.makeBlitCommandEncoder() else { return nil }
        g.draw(im, in: CGRect(x: 0, y: 0, width: w, height: h)); t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: g.data!, bytesPerRow: w * 4)
        e.generateMipmaps(for: t); e.endEncoding(); c.commit(); return t
    }

    private var targets: (MTLTexture, MTLTexture)?
    private func pass(_ to: MTLTexture) -> MTLRenderPassDescriptor? {
        if targets == nil || targets!.0.width != to.width || targets!.0.height != to.height {
            func make(_ f: MTLPixelFormat) -> MTLTexture? { let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: to.width, height: to.height, mipmapped: false); d.textureType = .type2DMultisample; d.sampleCount = Render.samples; d.usage = .renderTarget; d.storageMode = device.supportsFamily(.apple1) ? .memoryless : .private; return device.makeTexture(descriptor: d) }
            guard let a = make(Render.format), let b = make(.depth32Float) else { return nil }; targets = (a, b)
        }
        let p = MTLRenderPassDescriptor(), c = p.colorAttachments[0]!
        c.texture = targets!.0; c.resolveTexture = to; c.loadAction = .clear; c.storeAction = .multisampleResolve; c.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        p.depthAttachment.texture = targets!.1; p.depthAttachment.loadAction = .clear; p.depthAttachment.clearDepth = 0; p.depthAttachment.storeAction = .dontCare
        return p
    }
    /// draws one deck. pictures: slot -> display
    func draw(_ b: Board, _ s: State, _ pictures: [Int: MTLTexture], to: MTLTexture, _ c: MTLCommandBuffer) {
        guard let look = pipes(s.light), let (o, body, cap) = solid(b), let p = pass(to), let e = c.makeRenderCommandEncoder(descriptor: p) else { return }
        var u = Uniforms(); let R = s.pose.turn, (k, home) = s.pose.fit, middle = s.middle / k + home, per = Float(s.pose.t / s.pose.far)
        u.turn = simd_float4x4(SIMD4(R.columns.0, 0), SIMD4(R.columns.1, 0), SIMD4(R.columns.2, 0), SIMD4(0, 0, 0, 1))
        let sx = Float(2 * k / s.span.x), sy = Float(2 * k / s.span.y), mx = Float(-2 * k * middle.x / s.span.x), my = Float(-2 * k * middle.y / s.span.y)
        // view mm -> clip: x and y shrink with the distance, z only sorts (nearer is larger)
        u.clip = simd_float4x4(rows: [SIMD4(sx, 0, -mx * per, mx), SIMD4(0, sy, -my * per, my), SIMD4(0, 0, 1 / 600, 0.5), SIMD4(0, 0, -per, 1)])
        u.eye = SIMD4(per, s.clear ? 1 : 0, Float(s.pose.t), 0)
        u.shell = s.finish == .black ? SIMD4(0.0145, 0.0145, 0.0158, 0.40) : SIMD4(0.50, 0.50, 0.503, 0.42)
        u.shape = SIMD4(Float(o.size.x / 2), Float(o.size.y / 2), Float(o.round), Float(o.face))
        if let r = o.bar { u.bar = SIMD4<Float>(SIMD4(r.x, r.y, r.z / 2, r.w / 2)) }
        u.count = SIMD4(Float(o.keys.count), Float(o.lamps.count), Float(b.cols), Float(o.dials.count)); u.glow = SIMD4(Float(s.glow), Float(o.pitRound), o.neo ? 9 : 4, 0); u.pivot = SIMD4(Pose.pivot, 0)
        if o.lamps.count > 1 { u.lampAt = (SIMD4(Float(o.lamps[0].x), Float(o.lamps[0].y), 0, 0), SIMD4(Float(o.lamps[1].x), Float(o.lamps[1].y), 0, 0)) }
        func f4(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> SIMD4<Float> { SIMD4(Float(a), Float(b), Float(c), Float(d)) }
        func half(_ v: SIMD4<Double>) -> SIMD4<Float> { f4(v.x, v.y, v.z / 2, v.w / 2) }
        let side = 96 / o.mm                                                    // of a key's picture. Its display shows nearly all of it straight from the front, a little less in space, where the hole hides its edge
        u.key = f4(o.cap / 2, o.capRound, o.holeRound, o.top - o.face); u.well = f4(o.hole / 2, o.flatHole / 2, side, (o.flatHole - o.cap) / 2 - 0.07)
        u.show = f4(side * 7 / (96 / 6.3), side * 7.47 / (96 / 6.3), side * 1.9 / (96 / 6.3), side * 2.75 / (96 / 6.3))
        u.grid = f4(o.keys[0].x, o.keys[0].y, Double(b.dx) / o.mm, 126 / o.mm); u.pane = f4(o.pane.x / 2, o.pane.y / 2, o.pane.z, o.neo ? 1 : 0); u.film = SIMD4<Float>(o.film)
        u.back = f4(o.back, o.sole, o.slotFloor, o.seam); u.stand = half(o.stand); u.slot = half(o.slot); u.house = f4(o.house.x / 2, o.house.y / 2, o.house.z, o.slab); if let p = o.pit { u.pit = half(p) }
        if let a = o.dials.first, let z = o.dials.last { u.dial = f4(a.x, a.y, (z.x - a.x) / Double(max(1, o.dials.count - 1)), Solid.dial) }
        var dials = o.dials.enumerated().map { i, q in SIMD4(Float(q.x), Float(q.y), Float(-1.2 * (s.pushed.indices.contains(i) ? s.pushed[i] : 0)), Float((s.turned.indices.contains(i) ? s.turned[i] : 0) * .pi / 180)) }
        if dials.isEmpty { dials = [SIMD4()] }
        var keys = o.keys.enumerated().map { i, q in SIMD4(Float(q.x), Float(q.y), Float(-Solid.travel * (s.deep.indices.contains(i) ? s.deep[i] : 0)), 0) }
        if keys.isEmpty { keys = [SIMD4()] }
        var lamps = [SIMD4<Float>](repeating: SIMD4(0.03, 0.03, 0.032, 1), count: 16)
        for (i, l) in s.lamps.prefix(2).enumerated() where !l.isEmpty { for j in 0..<8 { let x = Float(j) / 7 * Float(l.count - 1), a = Int(x); lamps[i * 8 + j] = simd_mix(l[a], l[min(l.count - 1, a + 1)], SIMD4(repeating: x - Float(a))) } }
        for f in [e.setVertexBytes, e.setFragmentBytes] { f(&u, MemoryLayout<Uniforms>.stride, 1); f(keys, keys.count * 16, 2); f(lamps, 256, 3); f(dials, dials.count * 16, 4) }
        if !s.clear { e.setDepthStencilState(noDepth); e.setRenderPipelineState(look.shade); e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4) }
        e.setDepthStencilState(depth)
        func part(_ p: Part, _ i: Int = 0) { e.setVertexBuffer(p.points, offset: 0, index: 0); e.drawIndexedPrimitives(type: .triangle, indexCount: p.count, indexType: .uint32, indexBuffer: p.faces, indexBufferOffset: 0, instanceCount: 1, baseVertex: 0, baseInstance: i) }
        e.setRenderPipelineState(look.shell); e.setFragmentTexture(pictures[b.bar] ?? black, index: 0); part(body)
        e.setRenderPipelineState(look.block); for i in o.keys.indices { e.setFragmentTexture(pictures[i] ?? black, index: 0); part(cap, i) }
        if !o.dials.isEmpty { e.setRenderPipelineState(look.dial); for i in o.dials.indices { part(knob, i) } }
        e.endEncoding()
    }
    /// the same as a picture
    func picture(_ b: Board, _ s: State, _ pictures: [Int: CGImage] = [:], width: Int) -> CGImage? {
        let h = Int((Double(width) * s.span.y / s.span.x).rounded()), d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Render.format, width: width, height: h, mipmapped: false); d.usage = [.renderTarget, .shaderRead]
        guard let t = device.makeTexture(descriptor: d), let c = queue.makeCommandBuffer() else { return nil }
        draw(b, s, pictures.compactMapValues { texture($0) }, to: t, c)
        if t.storageMode == .managed, let e = c.makeBlitCommandEncoder() { e.synchronize(resource: t); e.endEncoding() }          // Intel: the picture is still on the graphics card
        c.commit(); c.waitUntilCompleted(); targets = nil
        guard let g = CGContext(data: nil, width: width, height: h, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        t.getBytes(g.data!, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, h), mipmapLevel: 0); return g.makeImage()
    }
    /// how long the graphics chip works on one frame of Try with this deck, in ms, when it runs at full speed. Doesn't wait for it
    func time(_ size: CGSize, light: Bool, done: @escaping (Double) -> Void) {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Render.format, width: max(1, Int(size.width)), height: max(1, Int(size.height)), mipmapped: false); d.usage = .renderTarget; d.storageMode = .private
        let g = Glass.context(192, 192), b = Board.now; g.drawLinearGradient(Scenery.gradient([CGColor(gray: 0.1, alpha: 1), CGColor(gray: 0.8, alpha: 1)]), start: .zero, end: CGPoint(x: 192, y: 192), options: [])
        guard let to = device.makeTexture(descriptor: d), let im = g.makeImage(), let show = texture(im) else { return done(0) }
        var s = State(); s.pose = s.pose.of(Solid(b)); s.light = light; s.span = Tilt.span(b); s.lamps = [[SIMD4(1, 1, 1, 1)], [SIMD4(1, 1, 1, 1)]]; s.glow = 0.7
        // An idle chip runs slowly and needs a moment to speed up: draw without a break for a quarter of a second and count only the second half.
        // Three pictures are on their way at once and overlap, so what counts is how long the chip was busy, not how long each one took.
        var all: [(from: Double, to: Double)] = [], out = 0; let began = CACurrentMediaTime(), faces = Dictionary(uniqueKeysWithValues: b.slots.map { ($0, show) })
        func next() {
            guard let c = queue.makeCommandBuffer() else { if out == 0 { done(0) }; return }
            out += 1; draw(b, s, faces, to: to, c)
            c.addCompletedHandler { x in let t = (x.gpuStartTime, x.gpuEndTime); DispatchQueue.main.async {
                out -= 1; all.append(t)
                if all.count < 8 || CACurrentMediaTime() - began < 0.25 { next() } else if out == 0 { done(Render.busy(all) * 1000) }
            } }
            c.commit()
        }
        for _ in 0..<3 { next() }
    }
    /// seconds the chip was busy per picture, in the second half of them
    static func busy(_ all: [(from: Double, to: Double)]) -> Double {
        let a = all.sorted { $0.to < $1.to }, h = a.count / 2; guard h > 0 else { return 0 }
        var last = a[h - 1].to, sum = 0.0
        for x in a[h...] { sum += max(0, x.to - max(x.from, last)); last = max(last, x.to) }
        return sum / Double(a.count - h)
    }
    /// the case for Edit, straight from the front: lies on top of the live glass
    static func front(_ b: Board, _ f: Finish = .black) -> CGImage? {
        var s = State(); s.pose.t = 0; s.clear = true; s.finish = f; let z = Solid(b).size; s.span = z; s.pose.box = z
        let wide = min(4320, Int((13_600_000 * z.x / z.y).squareRoot()) / 2 * 2)              // the tall ones are not as wide, so none needs more memory than the Neo
        guard let r = shared, let im = r.picture(b, s, width: wide) else { return nil }          // twice as large, then made smaller: calmer edges
        let g = CGContext(data: nil, width: im.width / 2, height: im.height / 2, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        g?.interpolationQuality = .high; g?.draw(im, in: CGRect(x: 0, y: 0, width: im.width / 2, height: im.height / 2)); return g?.makeImage()
    }
    /// pictures of the solid decks alone, for drafts: from the front, in space and from behind
    static func drafts(_ dir: String, _ all: [Board], _ held: [Double]) -> Int32 {
        guard let r = shared else { print("no graphics chip"); return 1 }
        for b in all {
            let o = Solid(b), sky = Scenery.gradient([CGColor(srgbRed: 0.10, green: 0.16, blue: 0.42, alpha: 1), CGColor(srgbRed: 0.75, green: 0.36, blue: 0.62, alpha: 1), CGColor(srgbRed: 0.98, green: 0.66, blue: 0.42, alpha: 1)])
            try? o.json(b).write(to: URL(fileURLWithPath: "\(dir)/\(b.id).json"))          // for docs/render/neo.py
            var faces: [Int: CGImage] = [:]
            for i in b.slots {
                let q = b.place(i), g = Glass.context(Int(q.width * 2), Int(q.height * 2)); g.scaleBy(x: 2, y: 2); g.translateBy(x: -q.minX, y: q.maxY - b.height)
                g.drawLinearGradient(sky, start: CGPoint(x: 0, y: b.height), end: CGPoint(x: b.width, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
                g.setFillColor(CGColor(gray: 1, alpha: 0.32)); g.addPath(outline(CGRect(x: q.minX + 9, y: b.height - q.maxY + 9, width: q.width - 18, height: q.height - 18), 0.52)); g.fillPath(); faces[i] = g.makeImage()
            }
            let looks = held.count == 2 ? [("held", Pose(yaw: held[0], pitch: held[1]))] : [("front", Pose(t: 0)), ("space", Pose.home), ("side", Pose(yaw: 40, pitch: 40)), ("behind", Pose(yaw: 150, pitch: 20))]
            for (n, p) in looks {
                var s = State(); s.pose = p.of(o); s.span = o.size * 1.25; s.lamps = [[SIMD4(1, 0.5, 0.3, 1)], [SIMD4(0.5, 0.6, 1, 1)]]; s.glow = 0.7
                guard let im = r.picture(b, s, faces, width: 1600) else { print("no picture"); return 1 }
                let g = Glass.context(im.width, im.height), all = CGRect(x: 0, y: 0, width: im.width, height: im.height)
                g.drawLinearGradient(Scenery.gradient([CGColor(gray: 0.24, alpha: 1), CGColor(gray: 0.13, alpha: 1)]), start: CGPoint(x: 0, y: im.height), end: .zero, options: []); g.draw(im, in: all)
                Glass.save(g.makeImage()!, "\(dir)/\(b.id)-\(n).png")
            }
        }
        return 0
    }
}
