// Draws the solid deck with Metal: the case, the clear keys and what they do to the light. One drawing for everything:
// Try shows it turned in space with the displays in it, Edit gets a picture of it from the front that is clear where the displays are.
import AppKit
import Metal
import simd

/// how the deck is held. t: 0 straight from the front without perspective, 1 in space
struct Pose: Equatable {
    var yaw = -22.0, pitch = 24.0, t = 1.0
    static let home = Pose()
    static let far = 400.0                          // distance of the eye in mm
    var turn: simd_float3x3 {
        let a = Float(yaw * t * .pi / 180), b = Float(pitch * t * .pi / 180)
        let Y = simd_float3x3(rows: [SIMD3(cos(a), 0, sin(a)), SIMD3(0, 1, 0), SIMD3(-sin(a), 0, cos(a))]), X = simd_float3x3(rows: [SIMD3(1, 0, 0), SIMD3(0, cos(b), sin(b)), SIMD3(0, -sin(b), cos(b))])
        return X * Y
    }
    /// it turns around a point inside it
    static let pivot = SIMD3<Float>(0, 0, -8)
    /// outline of the deck in mm, so it can stay as large as the flat one and in the middle
    var box = SIMD2(107.0, 78.0)
    private func turned(_ p: SIMD3<Float>) -> SIMD2<Double> { let v = turn * (p - Pose.pivot), w = 1 - v.z * Float(t / Pose.far); return SIMD2(Double(v.x / w), Double(v.y / w)) }
    /// size and middle that make it fill the same place from every side
    var fit: (size: Double, middle: SIMD2<Double>) {
        let x = box.x / 2, y = box.y / 2, r = 17.0; var a = SIMD2(1e9, 1e9), b = -a
        for q in [(x, y - r), (x - r * 0.28, y - r * 0.28), (x - r, y)] { for s in [(1.0, 1.0), (-1, 1), (-1, -1), (1, -1)] { for (z, i) in [(0.0, 0.0), (-15, 1), (-24, 8)] {
            let v = turned(SIMD3(Float(s.0 * (q.0 - i)), Float(s.1 * (q.1 - i)), Float(z))); a = simd_min(a, v); b = simd_max(b, v)
        } } }
        let d = b - a; return (min(1, box.x / d.x, box.y / d.y) * (1 - 0.02 * t), (a + b) / 2)
    }
    /// a point of the deck -> mm in the window from its middle, y up
    func shown(_ p: SIMD3<Float>) -> SIMD2<Double> { let f = fit; return (turned(p) - f.middle) * f.size }
    /// back again, onto the plane at height z
    func flat(_ s: SIMD2<Double>, _ z: Double) -> SIMD2<Double> {
        let f = fit, e = Float(t / Pose.far), q = SIMD2<Float>(s / f.size + f.middle), R = turn.transpose          // the points a ray from the eye goes through: (q * w, z) with w = 1 - z e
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
        var lamps: [[SIMD4<Float>]] = [], glow = 0.0                             // colors along each touch light, and how far it shines
        var light = false                                                       // fewer calculations per pixel, for low power
        var clear = false                                                       // displays let the window below through instead
        var span = SIMD2<Double>(1, 1), middle = SIMD2<Double>(0, 0)             // mm the picture shows, and what is in its middle
    }
    private struct Uniforms {
        var clip = matrix_identity_float4x4, turn = matrix_identity_float4x4
        var eye = SIMD4<Float>(), shell = SIMD4<Float>(), shape = SIMD4<Float>(), bar = SIMD4<Float>(), count = SIMD4<Float>(), glow = SIMD4<Float>(), pivot = SIMD4<Float>()
        var lampAt = (SIMD4<Float>(), SIMD4<Float>())
    }
    let device: MTLDevice, queue: MTLCommandQueue
    private struct Pipes { let shell, block, shade: MTLRenderPipelineState }
    private var ready: [Bool: Pipes] = [:]                                       // light or not; the light ones are compiled when they are needed first
    private let depth, noDepth: MTLDepthStencilState, black: MTLTexture
    private var solids: [String: (Solid, MTLBuffer, MTLBuffer, Int)] = [:]
    private let caps: (MTLBuffer, MTLBuffer, Int)
    static let format = MTLPixelFormat.bgra8Unorm_srgb, samples = 4

    private init?() {
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue() else { return nil }
        device = d; queue = q
        let z = MTLDepthStencilDescriptor(); z.depthCompareFunction = .greater; z.isDepthWriteEnabled = true
        let o = MTLDepthStencilDescriptor()
        let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Render.format, width: 1, height: 1, mipmapped: false)
        guard let a = d.makeDepthStencilState(descriptor: z), let b = d.makeDepthStencilState(descriptor: o), let x = d.makeTexture(descriptor: t), let c = Render.load(Solid.block, d) else { return nil }
        x.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: [UInt8(0), 0, 0, 255], bytesPerRow: 4)
        depth = a; noDepth = b; black = x; caps = c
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
            ready[light] = Pipes(shell: try pipe("shellV", "shellF"), block: try pipe("blockV", "blockF"), shade: try pipe("shadeV", "shadeF"))
        } catch { log("3D: \(error)") }
        return ready[light]
    }
    private static func load(_ m: Mesh, _ d: MTLDevice) -> (MTLBuffer, MTLBuffer, Int)? {
        guard let a = d.makeBuffer(bytes: m.points, length: m.points.count * MemoryLayout<Corner>.stride), let b = d.makeBuffer(bytes: m.faces, length: m.faces.count * 4) else { return nil }
        return (a, b, m.faces.count)
    }
    private func solid(_ b: Board) -> (Solid, MTLBuffer, MTLBuffer, Int)? {
        if let s = solids[b.id] { return s }
        let s = Solid(b); guard let m = Render.load(s.body, device) else { return nil }
        solids[b.id] = (s, m.0, m.1, m.2); return solids[b.id]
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
        guard let look = pipes(s.light), let (o, points, faces, n) = solid(b), let p = pass(to), let e = c.makeRenderCommandEncoder(descriptor: p) else { return }
        var u = Uniforms(); let R = s.pose.turn, (k, home) = s.pose.fit, middle = s.middle / k + home, per = Float(s.pose.t / Pose.far)
        u.turn = simd_float4x4(SIMD4(R.columns.0, 0), SIMD4(R.columns.1, 0), SIMD4(R.columns.2, 0), SIMD4(0, 0, 0, 1))
        let sx = Float(2 * k / s.span.x), sy = Float(2 * k / s.span.y), mx = Float(-2 * k * middle.x / s.span.x), my = Float(-2 * k * middle.y / s.span.y)
        // view mm -> clip: x and y shrink with the distance, z only sorts (nearer is larger)
        u.clip = simd_float4x4(rows: [SIMD4(sx, 0, -mx * per, mx), SIMD4(0, sy, -my * per, my), SIMD4(0, 0, 1 / 600, 0.5), SIMD4(0, 0, -per, 1)])
        u.eye = SIMD4(per, s.clear ? 1 : 0, Float(s.pose.t), 0)
        u.shell = s.finish == .black ? SIMD4(0.0145, 0.0145, 0.0158, 0.40) : SIMD4(0.50, 0.50, 0.503, 0.42)
        u.shape = SIMD4(Float(o.size.x / 2), Float(o.size.y / 2), Float(o.round), Float(Solid.face))
        if let r = o.bar { u.bar = SIMD4<Float>(SIMD4(r.x, r.y, r.z / 2, r.w / 2)) }
        u.count = SIMD4(Float(o.keys.count), Float(o.lamps.count), Float(b.cols), 0); u.glow = SIMD4(Float(s.glow), 0, 0, 0); u.pivot = SIMD4(Pose.pivot, 0)
        if o.lamps.count > 1 { u.lampAt = (SIMD4(Float(o.lamps[0].x), Float(o.lamps[0].y), 0, 0), SIMD4(Float(o.lamps[1].x), Float(o.lamps[1].y), 0, 0)) }
        var keys = o.keys.enumerated().map { i, q in SIMD4(Float(q.x), Float(q.y), Float(-Solid.travel * (s.deep.indices.contains(i) ? s.deep[i] : 0)), 0) }
        if keys.isEmpty { keys = [SIMD4()] }
        var lamps = [SIMD4<Float>](repeating: SIMD4(0.03, 0.03, 0.032, 1), count: 16)
        for (i, l) in s.lamps.prefix(2).enumerated() where !l.isEmpty { for j in 0..<8 { let x = Float(j) / 7 * Float(l.count - 1), a = Int(x); lamps[i * 8 + j] = simd_mix(l[a], l[min(l.count - 1, a + 1)], SIMD4(repeating: x - Float(a))) } }
        for f in [e.setVertexBytes, e.setFragmentBytes] { f(&u, MemoryLayout<Uniforms>.stride, 1); f(keys, keys.count * 16, 2); f(lamps, 256, 3) }
        if !s.clear { e.setDepthStencilState(noDepth); e.setRenderPipelineState(look.shade); e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4) }
        e.setDepthStencilState(depth)
        e.setRenderPipelineState(look.shell); e.setVertexBuffer(points, offset: 0, index: 0); e.setFragmentTexture(pictures[b.bar] ?? black, index: 0)
        e.drawIndexedPrimitives(type: .triangle, indexCount: n, indexType: .uint32, indexBuffer: faces, indexBufferOffset: 0)
        e.setRenderPipelineState(look.block); e.setVertexBuffer(caps.0, offset: 0, index: 0)
        for i in o.keys.indices {
            e.setFragmentTexture(pictures[i] ?? black, index: 0); e.drawIndexedPrimitives(type: .triangle, indexCount: caps.2, indexType: .uint32, indexBuffer: caps.1, indexBufferOffset: 0, instanceCount: 1, baseVertex: 0, baseInstance: i)
        }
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
    /// how long the graphics chip works on one frame of Try, in ms, when it runs at full speed. Doesn't wait for it
    func time(_ size: CGSize, light: Bool, done: @escaping (Double) -> Void) {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Render.format, width: max(1, Int(size.width)), height: max(1, Int(size.height)), mipmapped: false); d.usage = .renderTarget; d.storageMode = .private
        let g = Glass.context(192, 192), b = Board.neo; g.drawLinearGradient(Scenery.gradient([CGColor(gray: 0.1, alpha: 1), CGColor(gray: 0.8, alpha: 1)]), start: .zero, end: CGPoint(x: 192, y: 192), options: [])
        guard let to = device.makeTexture(descriptor: d), let im = g.makeImage(), let show = texture(im) else { return done(0) }
        var s = State(); s.pose.box = Solid(b).size; s.light = light; s.span = Tilt.span(b); s.lamps = [[SIMD4(1, 1, 1, 1)], [SIMD4(1, 1, 1, 1)]]; s.glow = 0.7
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
        guard let r = shared, let im = r.picture(b, s, width: 4320) else { return nil }          // twice as large, then made smaller: calmer edges
        let g = CGContext(data: nil, width: im.width / 2, height: im.height / 2, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        g?.interpolationQuality = .high; g?.draw(im, in: CGRect(x: 0, y: 0, width: im.width / 2, height: im.height / 2)); return g?.makeImage()
    }
}
