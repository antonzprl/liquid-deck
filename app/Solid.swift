// The deck as a solid body, in millimetres: x right, y up, z out of the face, 0,0 = middle of the face, z 0 = its edge.
// The same shape as in docs/render/neo.py, measured on photos of a real Neo: change both together. There it stands on its stand,
// here it floats, so the stand is folded in: a plate flat on the back.
import AppKit
import simd

struct Corner { var at: SIMD3<Float>, normal: SIMD3<Float> }
struct Mesh {
    var points: [Corner] = [], faces: [UInt32] = []
    static func + (a: Mesh, b: Mesh) -> Mesh { Mesh(points: a.points + b.points, faces: a.faces + b.faces.map { $0 + UInt32(a.points.count) }) }
}

/// measures of one model
struct Solid {
    let size: SIMD2<Double>, round: Double          // the outline and its corners
    let keys: [SIMD2<Double>], bar: SIMD4<Double>?  // middles of the clear keys; middle and size of the Infobar
    let lamps: [SIMD2<Double>]
    static let face = -2.2, top = -0.3, cap = 17.2, travel = 1.1
    static let back = -24.9, stand = SIMD4(0, -0.5, 90, 58)          // the flat back; middle and size of the folded stand (Shader.swift has them too)

    static let mm = 126.0 / 20                      // key units per millimetre
    init(_ b: Board) {
        let f = b.face, mid = CGPoint(x: f.width / 2, y: f.height / 2), k = Solid.mm
        func spot(_ x: CGFloat, _ y: CGFloat) -> SIMD2<Double> { SIMD2((b.pad.x + x - mid.x) / k, (mid.y - b.pad.y - y) / k) }
        size = SIMD2(f.width / k, f.height / k); round = b.corner / k
        keys = (0..<b.keys).map { let r = b.place($0); return spot(r.midX, r.midY) }
        bar = b.infobar ? { let r = b.place(b.bar), c = spot(r.midX, r.midY); return SIMD4(c.x, c.y, 36.6, 8.6) }() : nil
        lamps = b.touch ? [spot(51, 291), spot(429, 291)] : []
    }

    // ---------- outlines ----------
    /// rounded rectangle, counterclockwise, n points at equal distances. e > 2: continuous corners like Apple's; bow bends the sides outwards
    static func ring(_ w: Double, _ h: Double, _ r: Double, e: Double, bow: Double = 0, n: Int) -> [SIMD2<Double>] {
        var p: [SIMD2<Double>] = []
        for (k, s) in [(1.0, 1.0), (-1, 1), (-1, -1), (1, -1)].enumerated() {
            for i in 0...60 {
                let t = .pi / 2 * Double(i) / 60; var c = pow(max(0, cos(t)), 2 / e), d = pow(sin(t), 2 / e)
                if k % 2 == 1 { swap(&c, &d) }
                p.append(SIMD2(s.0 * (w / 2 - r + r * c), s.1 * (h / 2 - r + r * d)))
            }
        }
        var q: [SIMD2<Double>] = []                 // points along the sides too, for the bow
        for i in p.indices {
            q.append(p[i])
            if i % 61 == 60 { let z = p[(i + 1) % p.count]; for j in 1..<12 { q.append(p[i] + (z - p[i]) * Double(j) / 12) } }
        }
        if bow != 0 { q = q.map { SIMD2($0.x + bow * $0.x / (w / 2) * (1 - pow(2 * $0.y / h, 2)), $0.y + bow * $0.y / (h / 2) * (1 - pow(2 * $0.x / w, 2))) } }
        var d = [0.0]; for i in q.indices { d.append(d[i] + simd_distance(q[i], q[(i + 1) % q.count])) }
        var i = 0
        return (0..<n).map { k in
            let t = d.last! * Double(k) / Double(n); while d[i + 1] <= t { i += 1 }
            return q[i] + (q[(i + 1) % q.count] - q[i]) * ((t - d[i]) / (d[i + 1] - d[i]))
        }
    }
    /// rings of the same length above each other, from the middle of the top outwards and down
    static func loft(_ rings: [[SIMD3<Double>]]) -> Mesh {
        let n = rings[0].count; var m = Mesh()
        for i in rings.indices { for j in 0..<n {
            let a = rings[max(0, i - 1)][j], b = rings[min(rings.count - 1, i + 1)][j], c = rings[i][(j + n - 1) % n], d = rings[i][(j + 1) % n]
            let v = simd_cross(b - a, d - c), l = simd_length(v)
            m.points.append(Corner(at: SIMD3<Float>(rings[i][j]), normal: SIMD3<Float>(l > 1e-9 ? v / l : SIMD3(0, 0, 1))))
        } }
        for i in 0..<rings.count - 1 { for j in 0..<n {
            let a = UInt32(i * n + j), b = UInt32(i * n + (j + 1) % n), c = a + UInt32(n), d = b + UInt32(n)
            m.faces += [a, c, d, a, d, b]
        } }
        return m
    }

    // ---------- parts ----------
    /// the case and the stand on its back
    var body: Mesh { shell + Solid.plate }
    /// a crisp edge, from there a shallow dish that gets flat towards the keys; vertical sides and a deep round back
    private var shell: Mesh {
        let w = size.x - 1.2, h = size.y - 1.2, n = 420
        var prof: [(Double, Double)] = (0...26).reversed().map { let t = Double($0) / 26; return (1 + 12.5 * t, -0.02 + Solid.face * (1 - pow(1 - t, 2.1))) }
        prof += [(0.86, -0.02), (0.68, -0.05), (0.5, -0.1), (0.36, -0.18), (0.24, -0.28), (0.14, -0.42), (0.07, -0.58), (0.02, -0.78), (0, -1), (0, -2.6), (0, -5), (0.1, -7), (0.4, -10), (0.8, -13), (1.3, -15.5)]
        prof += (1...16).map { let a = Double($0) * .pi / 32; return (1.3 + 8.7 * (1 - cos(a)), -15.5 - 9 * sin(a)) } + [(14, Solid.back)]
        func ring(_ i: Double) -> [SIMD2<Double>] { Solid.ring(w - 2 * i, h - 2 * i, max(2, round - i * 0.8), e: 2.3, bow: 0.6 * max(0, 1 - i / 18), n: n) }
        let inner = ring(13.5)
        let middle = [0.0, 0.5].map { t in inner.map { SIMD3($0.x * t, $0.y * t, Solid.face - 0.02) } }
        return Solid.loft(middle + prof.map { i, z in ring(i).map { SIMD3($0.x, $0.y, z) } } + Solid.close(ring(14), Solid.back))
    }
    /// the last rings of a body that ends flat, towards its middle
    private static func close(_ r: [SIMD2<Double>], _ z: Double) -> [[SIMD3<Double>]] { [0.5, 0.001].map { t in r.map { SIMD3($0.x * t, $0.y * t, z) } } }
    /// the folded stand: a flat plate with a rubber sole that looks away from the case
    private static let plate: Mesh = {
        let s = stand, n = 240
        func ring(_ i: Double) -> [SIMD2<Double>] { Solid.ring(s.z - 2 * i, s.w - 2 * i, 9 - i, e: 2.25, n: n) }
        func part(_ prof: [(Double, Double)]) -> Mesh {
            var m = loft(prof.map { i, z in ring(i).map { SIMD3($0.x, $0.y, z) } } + close(ring(prof.last!.0 + 1), prof.last!.1))
            for i in m.points.indices { m.points[i].at += SIMD3(Float(s.x), Float(s.y), Float(back)) }
            return m
        }
        return part([(1, 0), (0.4, -0.15), (0.1, -0.5), (0, -0.9), (0, -3.2), (0.05, -3.4), (0.15, -3.55), (0.35, -3.7)]) + part([(0.5, -3.6), (0.5, -5.1), (0.55, -5.3), (0.7, -5.48), (0.95, -5.58), (1.3, -5.6)])
    }()
    /// a clear block with a rounded, slightly raised rim
    static let block: Mesh = {
        let n = 240
        func at(_ i: Double) -> [SIMD2<Double>] { ring(cap - 2 * i, cap - 2 * i, max(0.6, 4.6 - i), e: 2.4, n: n) }
        let inner = at(0.95)
        var r = (0..<22).map { i in let t = Double(i) / 22; return inner.map { SIMD3($0.x * t, $0.y * t, top - 0.22 * (1 - pow(t, 4))) } }
        r += (0...14).map { i in let a = Double(i) * .pi / 28; return at(0.95 * (1 - sin(a))).map { SIMD3($0.x, $0.y, top - 0.95 * (1 - cos(a))) } }
        r.append(at(0).map { SIMD3($0.x, $0.y, face - 1.4) })
        return loft(r)
    }()
}
