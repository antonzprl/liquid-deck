// The decks as solid bodies, in millimetres: x right, y up, z out of the face, 0,0 = middle of the face, z 0 = its edge.
// The same shapes as in docs/render/neo.py, measured on photos of real ones: change both together. There they stand on their stands,
// here they float: the Neo's stand is folded in, a plate flat on the back, the others are without theirs. Nobody photographs a back, so
// the backs of the others are a guess.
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
    let keys: [SIMD2<Double>], bar: SIMD4<Double>?  // middles of the clear keys; middle and size of the Infobar's or the touch strip's display
    let pane: SIMD3<Double>                         // the opening or the glass around that display: size and corners
    let film: SIMD4<Double>                         // the size of its picture, how far the picture's middle lies to the right of the opening's, and the display's corners
    let lamps, dials: [SIMD2<Double>]
    let pit: SIMD4<Double>?, pitRound: Double       // the trough the dials stand in: middle and size
    let neo: Bool
    // z: the face, the top of a key, the bottom of the slab, the flat back, where its rubber begins, the floor of the slot for the cable, the seam around the side
    let face, top, slab, back, sole, slotFloor, seam: Double
    let cap, capRound, hole, flatHole, holeRound: Double         // a clear key and its hole. From straight in front the hole is drawn a little wider
    let stand, slot, house: SIMD4<Double>           // middle and size of the folded stand or the rubber, of the slot, and of the smaller box behind the slab
    static let travel = 1.1, dial = 7.4, dialTop = 12.6, pitDeep = -5.9

    let mm: Double                                  // key units per millimetre
    init(_ b: Board) {
        let f = b.face, mid = CGPoint(x: f.width / 2, y: f.height / 2), k = b.mm, neo = b === Board.neo
        func spot(_ x: CGFloat, _ y: CGFloat) -> SIMD2<Double> { SIMD2((b.pad.x + x - mid.x) / k, (mid.y - b.pad.y - y) / k) }
        mm = k; self.neo = neo
        size = SIMD2(f.width / k, f.height / k); round = b.corner / k
        keys = (0..<b.keys).map { let r = b.place($0); return spot(r.midX, r.midY) }
        dials = (0..<b.dials).map { let p = b.knob($0); return spot(p.x - b.pad.x, p.y - b.pad.y) }
        lamps = b.touch ? [spot(51, 291), spot(429, 291)] : []
        let r = b.place(b.bar), c = spot(r.midX, r.midY)
        if b.dials > 0 {
            let w = r.width / k, h = r.height / k, wide = b.cols > 4
            bar = SIMD4(c.x, c.y, w - 0.3, h - 0.3); film = SIMD4(w, h, 0, 0.7); pane = SIMD3(wide ? 175.9 : 120, wide ? 27.2 : 24.7, 3.2)
            pit = SIMD4(0, dials[0].y, wide ? 181.5 : 120.8, 34); pitRound = 7
        } else { bar = b.infobar ? SIMD4(c.x, c.y, 36.6, 8.6) : nil; film = SIMD4(37.79, 8.838, 0.457, 1.6); pane = SIMD3(36.8, 8.8, 1.7); pit = nil; pitRound = 0 }
        if neo {
            face = -2.2; top = -0.3; slab = -15.5; back = -24.9; sole = -28.55; slotFloor = -14.5; seam = -4.62
            cap = 17.2; capRound = 4.6; hole = 17.8; flatHole = 18.24; holeRound = 4.9
            stand = SIMD4(0, -0.5, 90, 58); slot = SIMD4(0, 20, 7, 34); house = SIMD4(0, 0, 0, 0)
        } else {
            let plus = b.dials > 0, big = b.cols == 4            // only on the + the keys have more room
            face = 0; top = plus ? 1.5 : b.mini ? 1.5 : b.cols == 5 ? 0.9 : 1.3
            slab = plus ? -14 : b.mini ? -10.5 : -13; back = plus ? -29 : b.mini ? -20 : b.cols == 5 ? -23.5 : -30; sole = back - 0.05; slotFloor = back + 8; seam = plus ? -9.6 : -3
            cap = big ? 18.6 : 16.4; capRound = big ? 3.9 : 3.4; hole = cap + 0.8; flatHole = cap + 1.2; holeRound = capRound + 0.35
            let i = plus ? 17.0 : b.mini ? 8 : 12, w = size.x - 2 * i, h = size.y - 2 * i; house = SIMD4(w, h, 5, 0)
            stand = SIMD4(0, -h * 0.17, w * 0.62, h * 0.36); slot = SIMD4(0, h * 0.27, 13, 7)
        }
    }

    // ---------- outlines ----------
    /// rounded rectangle, counterclockwise, n points at equal distances, fine: steps in each corner. e > 2: continuous corners like Apple's; bow bends the sides outwards
    static func ring(_ w: Double, _ h: Double, _ r: Double, e: Double, bow: Double = 0, n: Int, fine m: Int = 60) -> [SIMD2<Double>] {
        var p: [SIMD2<Double>] = []
        for (k, s) in [(1.0, 1.0), (-1, 1), (-1, -1), (1, -1)].enumerated() {
            for i in 0...m {
                let t = .pi / 2 * Double(i) / Double(m); var c = pow(max(0, cos(t)), 2 / e), d = pow(sin(t), 2 / e)
                if k % 2 == 1 { swap(&c, &d) }
                p.append(SIMD2(s.0 * (w / 2 - r + r * c), s.1 * (h / 2 - r + r * d)))
            }
        }
        var q: [SIMD2<Double>] = []                 // points along the sides too, for the bow
        for i in p.indices {
            q.append(p[i])
            if i % (m + 1) == m { let z = p[(i + 1) % p.count]; for j in 1..<12 { q.append(p[i] + (z - p[i]) * Double(j) / 12) } }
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

    /// a closed line seen from a point inside it: where the rays at these angles meet it
    private static func cast(_ line: [SIMD2<Double>], from c: SIMD2<Double>, _ angles: [Double]) -> [SIMD2<Double>] {
        let a = line.map { q -> (Double, SIMD2<Double>) in let t = atan2(q.y - c.y, q.x - c.x); return (t < 0 ? t + 2 * .pi : t, q) }.sorted { $0.0 < $1.0 }, n = a.count
        var i = 0
        return angles.map { t in
            while i < n && a[i].0 <= t { i += 1 }
            let p = a[(i + n - 1) % n].1, q = a[i % n].1, d = SIMD2(cos(t), sin(t)), e = q - p, x = d.x * e.y - d.y * e.x
            return abs(x) < 1e-12 ? p : c + d * (((p.x - c.x) * e.y - (p.y - c.y) * e.x) / x)
        }
    }

    // ---------- parts ----------
    /// everything that does not move
    var body: Mesh { neo ? shell + plate : flat + plate }
    /// a crisp edge, from there a shallow dish that gets flat towards the keys; vertical sides and a deep round back
    private var shell: Mesh {
        let w = size.x - 1.2, h = size.y - 1.2, n = 420
        var prof: [(Double, Double)] = (0...26).reversed().map { let t = Double($0) / 26; return (1 + 12.5 * t, -0.02 + face * (1 - pow(1 - t, 2.1))) }
        prof += [(0.86, -0.02), (0.68, -0.05), (0.5, -0.1), (0.36, -0.18), (0.24, -0.28), (0.14, -0.42), (0.07, -0.58), (0.02, -0.78), (0, -1), (0, -2.6), (0, -5), (0.1, -7), (0.4, -10), (0.8, -13), (1.3, -15.5)]
        prof += (1...16).map { let a = Double($0) * .pi / 32; return (1.3 + 8.7 * (1 - cos(a)), -15.5 - 9 * sin(a)) } + [(14, back)]
        func ring(_ i: Double) -> [SIMD2<Double>] { Solid.ring(w - 2 * i, h - 2 * i, max(2, round - i * 0.8), e: 2.3, bow: 0.6 * max(0, 1 - i / 18), n: n) }
        let inner = ring(13.5)
        let middle = [0.0, 0.5].map { t in inner.map { SIMD3($0.x * t, $0.y * t, face - 0.02) } }
        return Solid.loft(middle + prof.map { i, z in ring(i).map { SIMD3($0.x, $0.y, z) } } + Solid.close(ring(14), back))
    }
    /// all the others: a flat face with a crisp edge, straight sides, and a smaller box behind the slab. The rings go around the trough if there is one, so its floor,
    /// the face, the sides and the back are one skin
    private var flat: Mesh { Solid.loft(rings) }
    private var rings: [[SIMD3<Double>]] {
        let c = pit.map { SIMD2($0.x, $0.y) } ?? SIMD2(0, 0), step = (size.x - house.x) / 2, r = 2.5
        func edge(_ i: Double) -> [SIMD2<Double>] { Solid.ring(size.x - 2 * i, size.y - 2 * i, i < step - 1 ? max(1.5, round - i * 0.8) : max(1.5, house.z - (i - step) * 0.8), e: 2.2, n: 1600, fine: 300) }
        func dip(_ i: Double) -> [SIMD2<Double>] { Solid.ring(pit!.z - 2 * i, pit!.w - 2 * i, max(2, pitRound - i * 0.45), e: 2.1, n: 1600, fine: 300).map { $0 + c } }
        // the rays: close together where the outline or the trough has a corner, but never so close that rounding shows in the light on it
        var angles: [Double] = []
        for (t, l) in (edge(0) + (pit == nil ? [] : dip(0))).map({ q -> (Double, Double) in let v = q - c, t = atan2(v.y, v.x); return (t < 0 ? t + 2 * .pi : t, simd_length(v)) }).sorted(by: { $0.0 < $1.0 }) where t - (angles.last ?? -1) > 0.45 / l { angles.append(t) }
        var rings: [[SIMD3<Double>]] = []
        func add(_ line: [SIMD2<Double>], _ z: Double) { rings.append(Solid.cast(line, from: c, angles).map { SIMD3($0.x, $0.y, z) }) }
        let start = pit == nil ? edge(4) : dip(12), low = pit == nil ? face : Solid.pitDeep
        for t in [0.0, 0.5] { add(start.map { c + ($0 - c) * max(t, 1e-4) }, low) }
        if pit != nil {          // a bowl: nearly flat inside, steep at its rim, which is a little round
            for (i, z) in [(12.0, -5.9), (9.6, -5.75), (7.6, -5.4), (6, -4.95), (4.8, -4.45), (3.8, -3.9), (3, -3.35), (2.3, -2.75), (1.7, -2.1), (1.2, -1.45), (0.82, -0.88), (0.54, -0.46), (0.3, -0.18), (0.12, -0.05), (0, -0.01), (-0.2, 0), (-0.4, 0)] { add(dip(i), z) }
        } else { add(start, 0) }
        for (i, z) in [(1.6, 0.0), (1.2, 0), (0.9, -0.01), (0.66, -0.04), (0.46, -0.1), (0.3, -0.19), (0.17, -0.31), (0.08, -0.46), (0.02, -0.66), (0, -0.9), (0, -1.3), (0, slab / 2), (0, slab + 2.4)] { add(edge(i), z) }
        for a in 1...8 { let t = Double(a) * .pi / 16; add(edge(2.4 * (1 - cos(t))), slab + 2.4 - 2.4 * sin(t)) }
        for (i, z) in [(2.9, slab), (step - 1.4, slab - 0.05), (step - 0.7, slab - 0.15), (step - 0.2, slab - 0.5), (step, slab - 1.1), (step + 0.1, slab - 2), (step + 1, back + r + 1), (step + 1.1, back + r)] { add(edge(i), z) }
        for a in 1...8 { let t = Double(a) * .pi / 16; add(edge(step + 1.1 + r * (1 - cos(t))), back + r - r * sin(t)) }
        let end = edge(step + r + 1.8); add(end, back); for t in [0.5, 1e-4] { add(end.map { c + ($0 - c) * t }, back) }
        return rings
    }
    /// the last rings of a body that ends flat, towards its middle
    private static func close(_ r: [SIMD2<Double>], _ z: Double) -> [[SIMD3<Double>]] { [0.5, 0.001].map { t in r.map { SIMD3($0.x * t, $0.y * t, z) } } }
    /// the folded stand: a flat plate with a rubber sole that looks away from the case. The others only have the rubber
    private var plate: Mesh {
        let s = stand, n = 240, round = neo ? 9.0 : 4
        func ring(_ i: Double) -> [SIMD2<Double>] { Solid.ring(s.z - 2 * i, s.w - 2 * i, round - i, e: 2.25, n: n) }
        func part(_ prof: [(Double, Double)]) -> Mesh {
            var m = Solid.loft(prof.map { i, z in ring(i).map { SIMD3($0.x, $0.y, z) } } + Solid.close(ring(prof.last!.0 + 1), prof.last!.1))
            for i in m.points.indices { m.points[i].at += SIMD3(Float(s.x), Float(s.y), Float(back)) }
            return m
        }
        if !neo { return part([(0, 0.1), (0, -0.7), (0.06, -0.85), (0.2, -0.97), (0.5, -1)]) }
        return part([(1, 0), (0.4, -0.15), (0.1, -0.5), (0, -0.9), (0, -3.2), (0.05, -3.4), (0.15, -3.55), (0.35, -3.7)]) + part([(0.5, -3.6), (0.5, -5.1), (0.55, -5.3), (0.7, -5.48), (0.95, -5.58), (1.3, -5.6)])
    }
    /// a clear block with a rounded, slightly raised rim
    var block: Mesh {
        let n = neo ? 240 : 160, rim = neo ? 0.95 : 0.6, dip = neo ? 0.22 : 0.4
        func at(_ i: Double) -> [SIMD2<Double>] { Solid.ring(cap - 2 * i, cap - 2 * i, max(0.6, capRound - i), e: 2.4, n: n) }
        let inner = at(rim)
        var r = (0..<22).map { i in let t = Double(i) / 22; return inner.map { SIMD3($0.x * t, $0.y * t, top - dip * (1 - pow(t, neo ? 4 : 3))) } }
        r += (0...14).map { i in let a = Double(i) * .pi / 28; return at(rim * (1 - sin(a))).map { SIMD3($0.x, $0.y, top - rim * (1 - cos(a))) } }
        r.append(at(0).map { SIMD3($0.x, $0.y, face - 1.4) })
        return Solid.loft(r)
    }
    /// a dial: a straight side, a slanted edge and a flat top. Its middle is 0, z like the deck's. (inset, z) from the top to the bottom
    static let knobShape: [(Double, Double)] = { let r = dial, h = dialTop; return [
        (r - 0.001, h - 0.12), (r * 0.5, h - 0.12), (0.95, h - 0.12), (0.85, h - 0.12), (0.78, h - 0.07), (0.7, h - 0.01), (0.62, h), (0.54, h - 0.03), (0.47, h - 0.09), (0.42, h - 0.16),
        (0.08, h - 0.72), (0.04, h - 0.8), (0.01, h - 0.9), (0, h - 1.05), (0, h - 1.4), (0, 0), (0, pitDeep - 0.4)] }()
    static let knob = loft(knobShape.map { i, z in (0..<180).map { let a = 2 * .pi * Double($0) / 180; return SIMD3((dial - i) * cos(a), (dial - i) * sin(a), z) } })
    /// points that touch the outside, to keep the whole deck in view while it turns
    var hull: [SIMD3<Float>] {
        let x = size.x / 2, y = size.y / 2, r = neo ? 17.0 : round, low: [(Double, Double)] = neo ? [(0, 0), (-15, 1), (-24, 8)] : [(0, 0), (slab, 1), (back, (size.x - house.x) / 2 + 2)]; var p: [SIMD3<Float>] = []
        for q in [(x, y - r), (x - r * 0.28, y - r * 0.28), (x - r, y)] { for s in [(1.0, 1.0), (-1, 1), (-1, -1), (1, -1)] { for (z, i) in low { p.append(SIMD3(Float(s.0 * (q.0 - i)), Float(s.1 * (q.1 - i)), Float(z))) } } }
        for d in [dials.first, dials.last].compactMap({ $0 }) { for a in 0..<8 { let t = Double(a) * .pi / 4; p.append(SIMD3(Float(d.x + Solid.dial * cos(t)), Float(d.y + Solid.dial * sin(t)), Float(Solid.dialTop))) } }
        return p
    }
    /// how far away the eye is in mm: a large deck is not looked at from as near as a small one
    var far: Double { max(400, 3.74 * max(size.x, size.y)) }
    /// everything docs/render/neo.py needs to build the same deck in Blender
    func json(_ b: Board) -> Data {
        func r(_ v: Double) -> Double { (v * 1e4).rounded() / 1e4 }
        func l(_ v: SIMD2<Double>) -> [Double] { [r(v.x), r(v.y)] }
        func f(_ v: SIMD4<Double>?) -> [Double] { v.map { [r($0.x), r($0.y), r($0.z), r($0.w)] } ?? [] }
        return try! JSONSerialization.data(withJSONObject: [
            "rings": neo ? [] : rings.map { $0.map { [r($0.x), r($0.y), r($0.z)] } }, "size": l(size), "keys": keys.map(l), "dials": dials.map(l), "bar": f(bar), "pane": [pane.x, pane.y, pane.z], "film": f(film), "house": f(house),
            "face": face, "top": top, "back": back, "cap": cap, "capRound": capRound, "hole": hole, "holeRound": holeRound, "dial": Solid.dial, "knob": Solid.knobShape.map { [r($0.0), r($0.1)] },
            "mm": mm, "wide": Double(b.width), "high": Double(b.height), "places": b.slots.map { let q = b.place($0); return [q.minX, q.minY, q.width, q.height].map { r(Double($0)) } }] as [String: Any])
    }
}
