// The painted screensavers: Blossoms, Neon City, Pixels and Clockwork. Each is a shader for the whole deck, and Blossoms and
// Clockwork lay things on top of it: petals, flowers and gears, each a square with its own place (Thing), as cheap as it is small.
// Everything repeats exactly after `loop` seconds, so none of them ever jumps, and the numbers stay small after days.
import Metal
import simd

final class Painted {
    static let loop = 600.0
    static let kinds = ["blossoms", "neon", "pixels", "clockwork"]
    /// for the shader: t runs from 0 to loop. more: what the sliders say, different for each one
    private struct Look { var size = SIMD2<Float>(0, 0), t: Float = 0, rise: Float = 1, more = SIMD4<Float>.zero }
    /// at: middle, half of its side, blur. x, y, z: how it is turned in space, with its kind, a number of its own and how clear it is in w
    struct Thing { var at = SIMD4<Float>.zero, x = SIMD4<Float>(1, 0, 0, 0), y = SIMD4<Float>(0, 1, 0, 0), z = SIMD4<Float>(0, 0, 1, 1), color = SIMD4<Float>(1, 1, 1, 0), deep = SIMD4<Float>(1, 1, 1, 0) }
    private let device: MTLDevice
    private var pipes: [String: MTLRenderPipelineState] = [:], failed = Set<String>()
    private var works: (key: String, gears: [Gear])?
    init(_ d: MTLDevice) { device = d }

    /// compiled when it is first shown: most people only ever use one
    private func pipe(_ kind: String, _ part: String) -> MTLRenderPipelineState? {
        let name = kind + part
        if let p = pipes[name] { return p }
        if failed.contains(name) { return nil }
        do {
            let lib = try device.makeLibrary(source: Painted.common + (Painted.source[kind] ?? ""), options: nil), p = MTLRenderPipelineDescriptor()
            p.vertexFunction = lib.makeFunction(name: part.isEmpty ? "corner" : "square"); p.fragmentFunction = lib.makeFunction(name: part.isEmpty ? "back" : "thing")
            let c = p.colorAttachments[0]!; c.pixelFormat = .bgra8Unorm
            if !part.isEmpty { c.isBlendingEnabled = true; c.sourceRGBBlendFactor = .one; c.sourceAlphaBlendFactor = .one; c.destinationRGBBlendFactor = .oneMinusSourceAlpha; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha }
            pipes[name] = try device.makeRenderPipelineState(descriptor: p); return pipes[name]
        } catch { log("screensaver \(kind): \(error)"); failed.insert(name); return nil }
    }

    /// size in key units
    func draw(_ kind: String, _ e: MTLRenderCommandEncoder, _ b: Board, _ look: SaverLook, size: SIMD2<Float>, at time: Double, rise: Double, wall: MTLTexture) {
        guard let back = pipe(kind, "") else { return }
        let t = time.truncatingRemainder(dividingBy: Painted.loop); func v(_ id: String) -> Float { look.value(id, kind, b) }
        var l = Look(size: size, t: Float(t), rise: Float(rise)), things: [Thing] = []
        switch kind {
        case "blossoms": l.more = SIMD4(v("dim"), 0, 0, 0); things = blossoms(size, t, Float(rise), count: v("count"), big: v("big"), branch: look.branch ?? true, look.dyes(kind))
        case "neon": l.more = SIMD4(v("rain"), v("bright"), 0, 0)
        case "pixels": l.more = SIMD4(Painted.grid(size, v("big")), b.dials > 0 || b.infobar ? 0.69 : b.rows > 3 ? 0.765 : b.rows < 3 ? 0.86 : 0.69, 0, 0)          // whole units, so every pixel is sharp. And where the lake begins: the train must not go by in a gap between two rows
        default: l.more = SIMD4(v("patina"), 0, 0, 0); things = clockwork(size, t, Float(rise), big: v("big"), b)
        }
        let dyes = look.dyes(kind).map { SIMD4<Float>($0, 1) }
        e.setRenderPipelineState(back); e.setFragmentBytes(&l, length: MemoryLayout<Look>.stride, index: 0); e.setFragmentBytes(dyes, length: dyes.count * 16, index: 1); e.setFragmentTexture(wall, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        guard !things.isEmpty, let p = pipe(kind, "+"), let buffer = device.makeBuffer(bytes: things, length: things.count * MemoryLayout<Thing>.stride) else { return }
        e.setRenderPipelineState(p); e.setVertexBytes(&l, length: MemoryLayout<Look>.stride, index: 0); e.setVertexBuffer(buffer, offset: 0, index: 1); e.setFragmentBuffer(buffer, offset: 0, index: 2)
        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: things.count)
    }

    /// how large a pixel is in key units: whole ones, so every pixel is sharp
    static func grid(_ size: SIMD2<Float>, _ big: Float = 1) -> Float { max(1, (4 * (size.y / 308).squareRoot() * big).rounded()) }
    /// petals in front of another one
    func petals(_ e: MTLRenderCommandEncoder, size: SIMD2<Float>, at time: Double, rise: Double) {
        let t = time.truncatingRemainder(dividingBy: Painted.loop), dyes = SaverLook().dyes("blossoms"), things = blossoms(size, t, Float(rise), count: 0.8, big: 1, branch: false, dyes)
        var l = Look(size: size, t: Float(t), rise: Float(rise))
        guard !things.isEmpty, let p = pipe("blossoms", "+"), let buffer = device.makeBuffer(bytes: things, length: things.count * MemoryLayout<Thing>.stride) else { return }
        e.setRenderPipelineState(p); e.setVertexBytes(&l, length: MemoryLayout<Look>.stride, index: 0); e.setVertexBuffer(buffer, offset: 0, index: 1)
        e.setFragmentBytes(&l, length: MemoryLayout<Look>.stride, index: 0); e.setFragmentBytes(dyes.map { SIMD4<Float>($0, 1) }, length: dyes.count * 16, index: 1); e.setFragmentBuffer(buffer, offset: 0, index: 2)
        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: things.count)
    }
    /// a finished picture in large pixels. flat: with fewer colors. The one that is made of pixels already only needs the petals to fit in
    func mosaic(_ e: MTLRenderCommandEncoder, size: SIMD2<Float>, rise: Double, of picture: MTLTexture, grid: Float, flat: Bool) {
        guard let p = pipe("mosaic", "") else { return }
        var l = Look(size: size, rise: Float(rise), more: SIMD4(grid, flat ? 1 : 0, 0, 0))
        e.setRenderPipelineState(p); e.setFragmentBytes(&l, length: MemoryLayout<Look>.stride, index: 0); e.setFragmentTexture(picture, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    // ---------- numbers ----------
    /// the same numbers every time
    private struct Dice { var n: UInt64
        mutating func next() -> Float { n = n &* 6364136223846793005 &+ 1442695040888963407; return Float(n >> 40) / Float(1 << 24) }
        mutating func next(_ a: Float, _ b: Float) -> Float { a + (b - a) * next() }
    }
    /// an angle that has turned `n` whole times when the loop ends
    private static func turn(_ n: Double, _ t: Double) -> Float { Float((n * t / loop).truncatingRemainder(dividingBy: 1) * 2 * .pi) }
    /// turned around y, then x, then z
    private static func pose(_ x: Float, _ y: Float, _ z: Float) -> simd_float3x3 {
        let a = simd_quatf(angle: z, axis: SIMD3(0, 0, 1)) * simd_quatf(angle: x, axis: SIMD3(1, 0, 0)) * simd_quatf(angle: y, axis: SIMD3(0, 1, 0)); return simd_float3x3(a)
    }
    private static func put(_ p: SIMD2<Float>, _ r: Float, _ m: simd_float3x3, kind: Float, seed: Float = 0, clear: Float = 1, blur: Float = 0, _ color: SIMD3<Float>, _ deep: SIMD3<Float>, _ extra: Float = 0) -> Thing {
        Thing(at: SIMD4(p.x, p.y, r, blur), x: SIMD4(m.columns.0, kind), y: SIMD4(m.columns.1, seed), z: SIMD4(m.columns.2, clear), color: SIMD4(color, extra), deep: SIMD4(deep, 0))
    }

    // ---------- Blossoms ----------
    private func blossoms(_ size: SIMD2<Float>, _ t: Double, _ rise: Float, count: Float, big: Float, branch: Bool, _ dyes: [SIMD3<Float>]) -> [Thing] {
        let k = pow(size.y / 308, 0.45), n = Int((Float(size.x * size.y) / 149_000).squareRoot() * 66 * count)
        var near: [(Float, Thing)] = [], dice = Dice(n: 5)
        for i in 0..<n {
            // near ones are few, big and out of focus
            let u = dice.next(), z = i % 11 == 3 ? 1.25 + 0.5 * u : u * u * 0.6 + 0.4 * u, phase = Double(dice.next()), seed = dice.next(), lean = dice.next(), hue = dice.next()
            let r = (z > 1 ? 24 + 26 * (z - 1.25) * 2 : 5.5 + 8.5 * z) * k * big, edge = r * 1.6
            let falls = Double(Int(Painted.loop / Double((size.y + 2 * edge) / ((15 + 26 * z) * k)))), way = t / Painted.loop * falls + phase, nth = Int(way) % Int(falls), part = Float(way - way.rounded(.down))
            var own = Dice(n: UInt64(i * 7919 + nth * 104_729 + 17)); _ = own.next(); let start = own.next()
            let sway = Double(Int(38 + 50 * lean)), drift = size.y * (0.35 + 0.3 * z)
            let s = sin(Painted.turn(sway, t) + seed * 6.3), x = -drift - edge + start * (size.x + drift + 2 * edge) + drift * part + s * (9 + 12 * z) * k
            let y = -edge + part * (size.y + 2 * edge) - abs(s) * 7 * k          // it rises a little at each end of its swing
            let c = cos(Painted.turn(sway, t) + seed * 6.3)
            let m = z > 1 ? Painted.pose(0.5 * c + 0.3, 0.5 * s, Painted.turn(Double(Int(6 + 9 * lean)), t) + seed * 6.3)
                : Painted.pose(Painted.turn(Double(Int(45 + 60 * hue)) * (lean > 0.5 ? 1 : -1), t) + seed * 6.3, 0.9 * s, Painted.turn(Double(Int(9 + 22 * lean)), t) + hue * 6.3)
            let tip = dyes[0] + (dyes[1] - dyes[0]) * hue, far = max(0, 0.45 - z) * 0.9
            let seen = min(1, max(0, rise * 2.2 - seed * 1.2))
            near.append((z, Painted.put(SIMD2(x, y), r, m, kind: 0, seed: seed, clear: seen * (z > 1 ? 0.62 : 1 - far * 0.5), blur: z > 1 ? 0.16 + 0.1 * (z - 1.25) : far * 0.35, tip, dyes[2], far)))
        }
        near.sort { $0.0 < $1.0 }
        guard branch else { return near.map(\.1) }
        let cut = near.firstIndex { $0.0 > 0.5 } ?? near.count
        return near[..<cut].map(\.1) + bough(size, t, rise, k, dyes) + near[cut...].map(\.1)
    }
    /// the branch: it comes in at the top right, moves in the wind and is full of flowers
    private func bough(_ size: SIMD2<Float>, _ t: Double, _ rise: Float, _ k: Float, _ dyes: [SIMD3<Float>]) -> [Thing] {
        var wood: [Thing] = [], flowers: [Thing] = [], d = Dice(n: 29); let z = k * 1.15, root = SIMD2(size.x + 18 * z, 6 * z), wide = size.x * 0.74
        /// the wind bends it more the further out it is
        func blown(_ p: SIMD2<Float>) -> SIMD2<Float> {
            let f = simd_length(p - root) / wide, a = (sin(Painted.turn(52, t)) + 0.5 * sin(Painted.turn(83, t) + 1)) * 5 * k * f * f
            return p + SIMD2(a * 0.35, a) - SIMD2(0, (1 - rise) * 90 * k)
        }
        func flower(_ p: SIMD2<Float>, _ r: Float) {
            let q = blown(p), a = d.next(-0.75, 0.75), b = d.next(-0.75, 0.75), turn = d.next() * 6.3, shade = d.next(), nod = 0.1 * sin(Painted.turn(70, t) + turn)
            let m = Painted.pose(a + nod, b, turn), tip = dyes[0] + (dyes[1] - dyes[0]) * shade
            for i in 0..<5 {
                let w = Painted.pose(0, 0, Float(i) * 2 * .pi / 5 + d.next(-0.06, 0.06)), p = m * w * Painted.pose(0.42 + d.next(-0.14, 0.14), 0, 0), mid = p * SIMD3(0, 0.56 * r, 0)
                flowers.append(Painted.put(q + SIMD2(mid.x, mid.y), r * 0.60, p, kind: 0, seed: d.next(), clear: rise, tip, dyes[2]))
            }
            flowers.append(Painted.put(q, r * 0.5, m, kind: 1, seed: turn, clear: rise, dyes[3], dyes[2]))
        }
        func bud(_ p: SIMD2<Float>, _ r: Float) { flowers.append(Painted.put(blown(p), r, Painted.pose(0, 0, d.next(-0.8, 0.8)), kind: 3, clear: rise, dyes[1], dyes[2])) }
        func stick(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ ra: Float, _ rb: Float) {
            let p = blown(a), q = blown(b), v = q - p, l = max(0.01, simd_length(v)), x = v / l
            wood.append(Painted.put((p + q) / 2, l / 2 + max(ra, rb) + 2, simd_float3x3(SIMD3(x, 0), SIMD3(-x.y, x.x, 0), SIMD3(ra, rb, l / 2)), kind: 2, seed: d.next(), clear: min(1, rise * 2), dyes[4], dyes[4] * 0.4))
        }
        /// a branch that bends and gets thinner, with twigs, flowers and buds on it
        func grow(_ a: SIMD2<Float>, _ angle: Float, _ length: Float, _ r: Float, _ depth: Int) {
            var p = a, dir = angle; let n = depth == 0 ? 13 : 5
            for i in 0..<n {
                let f = Float(i) / Float(n), step = length / Float(n), q = p + SIMD2(cos(dir), sin(dir)) * step, r0 = r * (1 - 0.82 * f), r1 = r * (1 - 0.82 * (f + 1 / Float(n)))
                stick(p, q, r0, r1)
                if depth < 2, i > 0, i % 2 == (depth == 0 ? 1 : 0) { grow(q, dir + (i % 4 == 1 ? 1 : -1) * d.next(0.45, 0.95), length * (depth == 0 ? d.next(0.16, 0.30) : 0.5), r1 * 0.62, depth + 1) }
                if depth > 0 || i > 2 {
                    for _ in 0..<(depth == 0 ? 2 : 1) where d.next() < 0.85 { flower(q + SIMD2(d.next(-15, 15), d.next(-10, 14)) * z, d.next(10.5, 17) * z) }
                    if d.next() < 0.5 { let e = q + SIMD2(d.next(-10, 10), d.next(10, 20)) * z; stick(q, e, 0.7 * z, 0.5 * z); bud(e, d.next(3.4, 5) * z) }
                }
                p = q; dir += d.next(-0.24, 0.20) + (depth == 0 ? 0.012 : 0.05)
            }
        }
        grow(root, .pi - 0.10, wide, 8.5 * z, 0)
        return wood + flowers
    }

    // ---------- Clockwork ----------
    /// one wheel. turns: how often it goes round in a loop, with its direction; phase: where its first tooth stands at the beginning
    struct Gear { let at: SIMD2<Float>, teeth: Int, module: Float, layer: Int, turns: Double, phase: Double, metal: Int, seed: Float; let on: Bool        // on: sits on the wheel below, on the same axle
        var r: Float { module * Float(teeth) / 2 }
    }
    /// Trains of wheels in three layers that fill the deck. Two that touch have teeth of one size, turn against each other as fast as their teeth allow,
    /// and a tooth of one meets a gap of the other. The front layer begins on the axle of a wheel in the middle one
    static func train(_ size: SIMD2<Float>, _ big: Float) -> [Gear] {
        var all: [Gear] = [], d = Dice(n: 77); let k = pow(size.y / 308, 0.55) * big
        func fits(_ p: SIMD2<Float>, _ r: Float, _ m: Float, _ layer: Int, _ but: Int) -> Bool {
            let out: Float = 0.55 * r
            guard p.x > -out, p.y > -out, p.x < size.x + out, p.y < size.y + out else { return false }
            return all.enumerated().allSatisfy { i, g in i == but || g.layer != layer || simd_distance(g.at, p) > g.r + r + 2.35 * m }
        }
        /// round the wheels that are there, the big ones first
        func fill(_ layer: Int, _ m: Float, _ teeth: Double, _ sizes: [Int], _ tries: Int) {
            for z in sizes where teeth.truncatingRemainder(dividingBy: Double(z)) == 0 { for _ in 0..<tries {
                let mates = all.indices.filter { all[$0].layer == layer }, i = mates[Int(d.next() * Float(mates.count)) % mates.count], g = all[i], a = Double(d.next()) * 2 * .pi, r = m * Float(z) / 2
                let p = g.at + SIMD2(Float(cos(a)), Float(sin(a))) * (g.r + r)
                guard fits(p, r, m, layer, i) else { continue }
                let phase = a + .pi - (.pi - Double(g.teeth) * (a - g.phase)) / Double(z)             // at the point where they meet: my tooth, your gap
                all.append(Gear(at: p, teeth: z, module: m, layer: layer, turns: -(g.turns > 0 ? 1 : -1) * teeth / Double(z), phase: phase, metal: Int(d.next() * 3), seed: d.next(), on: false))
            } }
        }
        let m0 = 5.0 * k, m1 = 5.6 * k, m2 = 4.2 * k
        all.append(Gear(at: size * SIMD2(0.62, 0.55), teeth: 30, module: m2, layer: 0, turns: 20, phase: 0, metal: 2, seed: 0.5, on: false))       // deep down and dark, seen through the others
        fill(0, m2, 600, [40, 30, 24, 20, 15, 12], 420)
        all.append(Gear(at: size * SIMD2(0.30, 0.42), teeth: 40, module: m0, layer: 1, turns: 15, phase: 0, metal: 1, seed: 0.3, on: false))
        fill(1, m0, 600, [60, 50, 40, 30, 24, 20, 15, 12], 420)
        // the front one: pinions on some of these axles, as far apart as they can be
        let base = all.filter { $0.layer == 1 && $0.at.x > 0 && $0.at.x < size.x && $0.at.y > 0 && $0.at.y < size.y && (24...40).contains($0.teeth) }.sorted { abs($0.at.y / size.y - 0.55) < abs($1.at.y / size.y - 0.55) }
        for g in base where fits(g.at, 0.62 * g.r + 26 * k, m1, 2, -1) {
            let z = g.teeth == 24 ? 12 : g.teeth == 30 ? 15 : 20
            all.append(Gear(at: g.at, teeth: z, module: m1, layer: 2, turns: g.turns, phase: g.phase + 0.4, metal: 3, seed: d.next(), on: true))
            let from = all.count, mine = abs(g.turns) * Double(z)
            for s in [40, 30, 24, 20, 15, 12] where mine.truncatingRemainder(dividingBy: Double(s)) == 0 { for _ in 0..<40 where all.count < from + 4 {
                let i = from - 1 + Int(d.next() * Float(all.count - from + 1)) % (all.count - from + 1), h = all[i], a = Double(d.next()) * 2 * .pi, r = m1 * Float(s) / 2, p = h.at + SIMD2(Float(cos(a)), Float(sin(a))) * (h.r + r)
                guard fits(p, r, m1, 2, i) else { continue }
                all.append(Gear(at: p, teeth: s, module: m1, layer: 2, turns: -(h.turns > 0 ? 1 : -1) * mine / Double(s), phase: a + .pi - (.pi - Double(h.teeth) * (a - h.phase)) / Double(s), metal: Int(d.next() * 5), seed: d.next(), on: false))
            } }
        }
        return all
    }
    /// for the tests: how many pairs touch, and how far off the worst one ever is, as a part of a tooth. 0 is a tooth right in a gap
    static func mesh(_ size: SIMD2<Float>, _ big: Float) -> (pairs: Int, worst: Double) {
        let g = train(size, big); var n = 0, worst = 0.0
        for i in g.indices { for j in g.indices where j > i && g[i].layer == g[j].layer && abs(simd_distance(g[i].at, g[j].at) - g[i].r - g[j].r) < 0.05 {
            n += 1; let v = g[j].at - g[i].at, a = Double(atan2(v.y, v.x))
            for t in [0.0, 0.123, 0.5, 0.77] {
                func way(_ g: Gear, _ a: Double) -> Double { Double(g.teeth) * (a - g.phase - g.turns * t * 2 * .pi) / (2 * .pi) }
                let sum = way(g[i], a) + way(g[j], a + .pi) - 0.5; worst = max(worst, abs(sum - sum.rounded()))
            }
        } }
        return (n, worst)
    }
    private func clockwork(_ size: SIMD2<Float>, _ t: Double, _ rise: Float, big: Float, _ b: Board) -> [Thing] {
        let key = "\(b.id) \(size) \(big)"
        if works?.key != key { works = (key, Painted.train(size, big)) }
        var r: [Thing] = []
        for layer in 0...2 {
            let part = works!.gears.filter { $0.layer == layer }
            for shadow in [true, false] { for (i, g) in part.enumerated() {
                let a = Float((g.phase + g.turns * t / Painted.loop * 2 * .pi).truncatingRemainder(dividingBy: 2 * .pi)), up = min(1, max(0, rise * 2.4 - (Float(layer) * 0.3 + Float(i % 7) * 0.13)))
                let m = simd_float3x3(SIMD3(cos(a), sin(a), Float(g.teeth)), SIMD3(g.module, Float(layer), 0), SIMD3(Float(g.metal), g.on ? 1 : 0, 0))
                r.append(Painted.put(g.at, g.r + g.module * 1.2 + (shadow ? 16 : 1), m, kind: shadow ? 1 : 0, seed: g.seed, clear: up, .one, .one))
            } }
        }
        return r
    }
}
