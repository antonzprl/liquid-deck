// Wallpapers: the built-in ones (drawn by Scenery), your own photos, and sets that follow the sun. Each is a folder:
// bg/ the slices for the keys, tile/ and pill-cN.png calculated glass for Macs where the live glass does not work.
import AppKit

/// four wallpapers that take turns with the sun
struct SunSet: Codable, Equatable, Identifiable { var id, name, dawn, day, dusk, night: String
    static let phases = [("dawn", "Dawn", "sunrise.fill"), ("day", "Day", "sun.max.fill"), ("dusk", "Dusk", "sunset.fill"), ("night", "Night", "moon.stars.fill")]
    subscript(_ p: String) -> String {
        get { p == "dawn" ? dawn : p == "day" ? day : p == "dusk" ? dusk : night }
        set { switch p { case "dawn": dawn = newValue; case "day": day = newValue; case "dusk": dusk = newValue; default: night = newValue } }
    }
}

enum Walls {
    static let builtIn: [(String, String)] = [("std-violet", "Violet"), ("std-graphite", "Graphite"), ("std-dawn", "Dawn"), ("std-day", "Day"), ("std-dusk", "Dusk"), ("std-night", "Night"), ("std-sunset", "Neon Sunset"), ("live-sky", "Living Sky"), ("live-sunset", "Living Sunset")]
    static let standardSun = SunSet(id: "sun-std", name: "Follows the Sun", dawn: "std-dawn", day: "std-day", dusk: "std-dusk", night: "std-night")
    /// from the layout: your own sets, and where the sun is watched from (latitude, longitude)
    static var suns: [SunSet] = [], place: [Double]?
    static var standard: String { ENV["NEO_WALLS"] ?? Bundle.main.resourcePath! + "/walls" }
    static var photos: String { BASE + "/walls" }

    /// drawn by Scenery: the still ones and the ones that move (whose folder holds a still picture of them)
    static func isBuiltIn(_ w: String) -> Bool { builtIn.contains { $0.0 == w } }
    /// the wallpaper that moves right now, if this one does (also inside a sun set)
    static func moving(_ w: String) -> String? { let n = sun(w)?[phase()] ?? w; return Scenery.moves(n) || clip(n) != nil ? n : nil }
    static func sun(_ w: String) -> SunSet? { w == standardSun.id ? standardSun : suns.first { $0.id == w } }
    /// the folder of a wallpaper right now
    static func folder(_ w: String) -> String {
        var w = sun(w)?[phase()] ?? w
        if !isBuiltIn(w) && (w.hasPrefix("std-") || w.hasPrefix("live-") || !exists(photos + "/" + w)) { w = "std-violet" }
        return Board.now === Board.neo ? (isBuiltIn(w) ? standard : photos) + "/" + w : cut(w, Board.now)
    }
    /// set when the live glass does not work: then every wallpaper needs its calculated glass
    static var calculated = false
    private static var ready = Set<String>()
    /// the wallpaper for a model other than the Neo, cut on the first use
    private static func cut(_ w: String, _ b: Board) -> String {
        let std = isBuiltIn(w), dir = b.cuts + "/" + (std ? "v\(Scenery.version)-" : "") + w, fm = FileManager.default
        if ready.contains(dir) { return dir }
        if !fm.fileExists(atPath: dir + (calculated ? "/tile/done" : "/bg/done")) {
            guard let im = std ? Scenery.picture(w, b) : Glass.load("\(photos)/\(w)/full.jpg") else { return std ? dir : cut("std-violet", b) }
            let t = Date(); _ = make(im, dir, b, light: std ? nil : clip(w)?.light, glass: calculated); log("wallpaper \(w) cut for \(b.name) in \(Int(-t.timeIntervalSinceNow * 1000)) ms")
            if b.dials > 0 { try? fm.removeItem(atPath: "\(BASE)/walls-\(b.id)") }          // the old cuts, made by the app itself
        }
        ready.insert(dir)
        return dir
    }
    static func slices(_ w: String) -> String { folder(w) + "/bg" }
    private static func exists(_ dir: String) -> Bool { FileManager.default.fileExists(atPath: dir + "/tile/done") }
    /// photos added before 2.4 exist only cut for the Neo, so other models can't use them
    static func fits(_ w: String) -> Bool { Board.now === Board.neo || !w.hasPrefix("photo-") || FileManager.default.fileExists(atPath: "\(photos)/\(w)/full.jpg") }
    static func fits(_ s: SunSet) -> Bool { SunSet.phases.allSatisfy { fits(s[$0.0]) } }
    static func myPhotos() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: photos)) ?? []).filter { $0.hasPrefix("photo-") && exists(photos + "/" + $0) && fits($0) }.sorted()
    }
    static func name(_ w: String) -> String {
        sun(w)?.name ?? builtIn.first { $0.0 == w }?.1 ?? (try? String(contentsOfFile: "\(photos)/\(w)/name.txt", encoding: .utf8)) ?? "Photo"
    }

    // ---------- the sun ----------
    /// the place macOS lists for your time zone: no permission needed, right to about half an hour
    static let zone: (Double, Double) = {
        let id = TimeZone.current.identifier, t = (try? String(contentsOfFile: "/usr/share/zoneinfo/zone.tab", encoding: .utf8)) ?? ""
        for l in t.split(separator: "\n") where !l.hasPrefix("#") {
            let c = l.split(separator: "\t"); guard c.count > 2, c[2] == id else { continue }
            let s = String(c[1]); guard let i = s.dropFirst().firstIndex(where: { "+-".contains($0) }) else { continue }
            func deg(_ x: Substring, _ n: Int) -> Double { let d = x.dropFirst(); return (x.hasPrefix("-") ? -1 : 1) * ((Double(d.prefix(n)) ?? 0) + (Double(d.dropFirst(n).prefix(2)) ?? 0) / 60) }
            return (deg(s[..<i], 2), deg(s[i...], 3))
        }
        return (40, Double(TimeZone.current.secondsFromGMT()) / 240)
    }()
    static func phase(_ d: Date = Date()) -> String {
        let (lat, lon) = place.flatMap { $0.count == 2 ? ($0[0], $0[1]) : nil } ?? zone
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d), rad = Double.pi / 180
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
        let base = utc.date(from: c)!, g = 2 * Double.pi / 365 * Double(utc.ordinality(of: .day, in: .year, for: base)! - 1)
        let eqt = 229.18 * (0.000075 + 0.001868 * cos(g) - 0.032077 * sin(g) - 0.014615 * cos(2 * g) - 0.040849 * sin(2 * g))
        let decl = 0.006918 - 0.399912 * cos(g) + 0.070257 * sin(g) - 0.006758 * cos(2 * g) + 0.000907 * sin(2 * g) - 0.002697 * cos(3 * g) + 0.00148 * sin(3 * g)
        let h = cos(90.833 * rad) / (cos(lat * rad) * cos(decl)) - tan(lat * rad) * tan(decl)
        if h >= 1 { return "night" }; if h <= -1 { return "day" }                     // polar night and midnight sun
        let ha = acos(h) / rad, m = d.timeIntervalSince(base) / 60, rise = 720 - 4 * (lon + ha) - eqt, set = 720 - 4 * (lon - ha) - eqt
        for o in [0.0, 1440, -1440] {       // far from Greenwich, the UTC day is not yours
            let a = rise + o, b = set + o
            if m >= a - 40 && m < a + 75 { return "dawn" }; if m >= a + 75 && m < b - 75 { return "day" }; if m >= b - 75 && m < b + 40 { return "dusk" }
        }
        return "night"
    }
    /// where the sun stands: degrees above the horizon, whether it still rises, and how far it is from sunrise (0) to sunset (1)
    static func sunNow(_ d: Date = Date()) -> (height: Double, morning: Bool, across: Double) {
        let (lat, lon) = place.flatMap { $0.count == 2 ? ($0[0], $0[1]) : nil } ?? zone, rad = Double.pi / 180
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
        let base = utc.startOfDay(for: d), m = d.timeIntervalSince(base) / 60
        let g = 2 * Double.pi / 365 * (Double(utc.ordinality(of: .day, in: .year, for: base)! - 1) + (m / 60 - 12) / 24)
        let eqt = 229.18 * (0.000075 + 0.001868 * cos(g) - 0.032077 * sin(g) - 0.014615 * cos(2 * g) - 0.040849 * sin(2 * g))
        let decl = 0.006918 - 0.399912 * cos(g) + 0.070257 * sin(g) - 0.006758 * cos(2 * g) + 0.000907 * sin(2 * g) - 0.002697 * cos(3 * g) + 0.00148 * sin(3 * g)
        let solar = (m + eqt + 4 * lon).truncatingRemainder(dividingBy: 1440), t = solar < 0 ? solar + 1440 : solar, ha = t / 4 - 180     // degrees, 0 at noon
        let height = asin(sin(lat * rad) * sin(decl) + cos(lat * rad) * cos(decl) * cos(ha * rad)) / rad
        let h = cos(90.833 * rad) / (cos(lat * rad) * cos(decl)) - tan(lat * rad) * tan(decl), half = acos(max(-1, min(1, h))) / rad
        return (height, ha < 0, half > 0 ? max(0, min(1, (ha + half) / (2 * half))) : 0.5)
    }
    /// all slices side by side, for previews and the window's background
    private static var cache: [String: NSImage] = [:]
    static func preview(_ w: String) -> NSImage? {
        let dir = slices(w)
        if let i = cache[dir] { return i }
        let b = Board.now, s = b.cols > 4 ? 192 : 288
        let g = Glass.context(b.cols * s, b.rows * s)
        for c in 0..<b.cols { for r in 0..<b.rows { guard let im = Glass.load("\(dir)/c\(c)r\(r).png") else { return nil }; g.draw(im, in: CGRect(x: c * s, y: (b.rows - 1 - r) * s, width: s, height: s)) } }
        let i = NSImage(cgImage: g.makeImage()!, size: NSSize(width: b.cols * s / 2, height: b.rows * s / 2))
        cache[dir] = i
        return i
    }

    /// the whole picture, small, for choosing one. The slices put together have edges where the space between the keys is missing
    private static var small: [String: NSImage] = [:]
    static func whole(_ w: String) -> NSImage? {
        let id = sun(w)?[phase()] ?? w, b = Board.now, sunset = id.hasSuffix("-sunset") && isBuiltIn(id), key = "\(b.id)/\(sunset ? "sunset" : id)"
        if let i = small[key] { return i }
        // both sunsets begin with the same picture. In full size it would take a tenth of a second each, while the window waits
        guard let im = sunset ? Scenery.mover("live-sunset").frame(b, k: 0.4, at: 0, LivingSky.now()) : isBuiltIn(id) ? Scenery.picture(id, b) : Glass.load("\(photos)/\(id)/full.jpg") else { return preview(w) }
        let (W, H) = size(b), h = 288.0 * Double(H) / Double(W), s = max(288 / Double(im.width), h / Double(im.height)), all = CGRect(x: 0, y: 0, width: 288, height: h)
        let g = Glass.context(288, Int(h)); g.interpolationQuality = .high
        g.draw(im, in: CGRect(x: (288 - Double(im.width) * s) / 2, y: (h - Double(im.height) * s) / 2, width: Double(im.width) * s, height: Double(im.height) * s))
        let dark = dim(id, im); if dark > 0 { g.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: dark)); g.fill(all) }
        let i = NSImage(cgImage: g.makeImage()!, size: NSSize(width: 144, height: h / 2)); small[key] = i
        return i
    }

    // ---------- lights that match ----------
    private static var palettes: [String: [[[Double]]]] = [:]
    /// the strongest colors of the left and the right half, as pure light
    static func palette(_ w: String) -> [[[Double]]] {
        let dir = slices(w)
        if let p = palettes[dir] { return p }
        guard let im = preview(w)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return [[[1, 1, 1]], [[1, 1, 1]]] }
        let g = Glass.context(64, 32); g.draw(im, in: CGRect(x: 0, y: 0, width: 64, height: 32))
        let px = g.data!.bindMemory(to: UInt8.self, capacity: 64 * 32 * 4), row = g.bytesPerRow
        let p = (0..<2).map { side -> [[Double]] in
            var bins = [Double](repeating: 0, count: 36), all = 0.0
            for y in 0..<32 { for x in side * 32..<side * 32 + 32 {
                let o = y * row + x * 4, c = NSColor(srgbRed: CGFloat(px[o]) / 255, green: CGFloat(px[o + 1]) / 255, blue: CGFloat(px[o + 2]) / 255, alpha: 1)
                let s = Double(c.saturationComponent * c.brightnessComponent); all += s
                bins[Int(c.hueComponent * 35.99)] += s
            } }
            if all < 1024 * 0.02 { return [[1, 0.9, 0.78], [0.8, 0.9, 1]] }                 // a grey picture: warm and cool white
            let soft = (0..<36).map { bins[$0] + 0.5 * (bins[($0 + 1) % 36] + bins[($0 + 35) % 36]) }
            var hues: [Int] = []
            for i in (0..<36).sorted(by: { soft[$0] > soft[$1] }) where soft[i] > all * 0.05 && hues.count < 4 { if hues.allSatisfy({ let d = abs($0 - i); return min(d, 36 - d) >= 3 }) { hues.append(i) } }
            if hues.count == 1 { hues += [(hues[0] + 34) % 36, (hues[0] + 2) % 36] }        // one color only: its neighbours
            return hues.sorted().map { h in let c = NSColor(colorSpace: .sRGB, hue: (CGFloat(h) + 0.5) / 36, saturation: 0.82, brightness: 1, alpha: 1); return [c.redComponent, c.greenComponent, c.blueComponent].map(Double.init) }
        }
        palettes[dir] = p
        return p
    }
    /// what lies behind each touch light, as if it were clear glass: colors from left to right, the same as the window shows there
    private static var behinds: [String: [[[Double]]]] = [:]
    static func behind(_ w: String) -> [[[Double]]] {
        let dir = slices(w), b = Board.now
        let live = Motion.shared.piece(w, "touch0") != nil
        if !live, let c = behinds[dir] { return c }
        let n = 8
        let sides = [0, b.cols - 1].enumerated().map { side, col -> [[Double]] in
            // cut by make() since 2.12.2; older cuts only have the key above it, whose bottom is the closest picture
            var im = Motion.shared.piece(w, "touch\(side)") ?? Glass.load("\(dir)/touch\(side).png")
            if im == nil, let k = Glass.load("\(dir)/c\(col)r\(b.rows - 1).png") { im = k.cropping(to: CGRect(x: 0, y: k.height * 3 / 4, width: k.width, height: k.height / 4)) }
            guard let im else { return [[Double]](repeating: [1, 1, 1], count: n) }
            // the light is about two thirds of the touch point's width, in its middle
            let g = Glass.context(n + 4, 1); g.interpolationQuality = .high
            g.draw(im, in: CGRect(x: 0, y: 0, width: n + 4, height: 1))
            let px = g.data!.bindMemory(to: UInt8.self, capacity: (n + 4) * 4)
            return (2..<n + 2).map { x in (0..<3).map { Double(px[x * 4 + $0]) / 255 } }
        }
        let c = lifted(sides)
        if !live { behinds[dir] = c }
        return c
    }
    /// the colors along both touch lights, from the pieces behind them
    static func glow(_ pieces: [CGImage], _ n: Int = 8) -> [[[Double]]] {
        lifted(pieces.map { im in
            let g = Glass.context(n + 4, 1); g.interpolationQuality = .high; g.draw(im, in: CGRect(x: 0, y: 0, width: n + 4, height: 1))
            let px = g.data!.bindMemory(to: UInt8.self, capacity: (n + 4) * 4); return (2..<n + 2).map { x in (0..<3).map { Double(px[x * 4 + $0]) / 255 } }
        })
    }
    private static func lifted(_ sides: [[[Double]]]) -> [[[Double]]] {
        // LEDs don't show dark colors: lift both sides together, so they keep their tones and stay in step with each other
        let top = sides.joined().map { $0.max()! }.max() ?? 1, lift = top > 0.01 ? min(3, max(1, 0.85 / top)) : 1
        return sides.map { $0.map { $0.map { min(1, $0 * lift) } } }
    }

    /// two keys with the strip behind the gap, for the volume in the window
    private static var columns: [String: CGImage] = [:]
    static func tall(_ w: String, _ i: Int) -> CGImage? {
        let dir = slices(w), id = "\(dir)-\(i)", c = Board.now.col(i), r = Board.now.row(i)
        if let i = columns[id] { return i }
        guard let a = Glass.load("\(dir)/c\(c)r\(r).png"), let b = Glass.load("\(dir)/c\(c)r\(r + 1).png") else { return nil }
        let i = column(a, Glass.load("\(dir)/c\(c)gap\(nth(r / 2)).png"), b)
        columns[id] = i
        return i
    }

    /// in file names: nothing for the first pair of rows, b1, b2 ... for the next ones
    private static func nth(_ n: Int) -> String { n == 0 ? "" : "b\(n)" }
    static func column(_ top: CGImage, _ gap: CGImage?, _ bottom: CGImage) -> CGImage {
        let g = Glass.context(576, 1352)
        g.draw(top, in: CGRect(x: 0, y: 776, width: 576, height: 576)); g.draw(bottom, in: CGRect(x: 0, y: 0, width: 576, height: 576))
        if let gap { g.draw(gap, in: CGRect(x: 0, y: 576, width: 576, height: 200)) }
        else {      // the strip behind the gap is not known: fade the mirrored neighbours into each other, only a hint of it is ever seen
            g.saveGState(); g.clip(to: CGRect(x: 0, y: 576, width: 576, height: 200))
            g.saveGState(); g.translateBy(x: 0, y: 1152); g.scaleBy(x: 1, y: -1); g.draw(bottom, in: CGRect(x: 0, y: 0, width: 576, height: 576)); g.restoreGState()
            for i in 0..<20 {
                g.saveGState(); g.clip(to: CGRect(x: 0, y: 576 + i * 10, width: 576, height: 10)); g.setAlpha((Double(i) + 0.5) / 20)
                g.translateBy(x: 0, y: 1552); g.scaleBy(x: 1, y: -1); g.draw(top, in: CGRect(x: 0, y: 0, width: 576, height: 576)); g.restoreGState()
            }
            g.restoreGState()
        }
        return g.makeImage()!
    }
    static func add(photo url: URL) -> String? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let im = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                                                    kCGImageSourceThumbnailMaxPixelSize: 3000] as CFDictionary) else { return nil }
        let id = "photo-\(Int(Date().timeIntervalSince1970 * 10))"
        guard make(im, photos + "/" + id, .neo) else { return nil }
        try? Data(Painter.jpeg(im, 0.92)).write(to: URL(fileURLWithPath: "\(photos)/\(id)/full.jpg"))          // other models cut it differently
        try? String(url.deletingPathExtension().lastPathComponent.prefix(24)).write(toFile: "\(photos)/\(id)/name.txt", atomically: true, encoding: .utf8)
        return id
    }
    /// the whole deck in pixels: keys 288, gaps 100, and 250 for the Infobar
    /// models with a touch strip: everything 3 times its key units, the strip included
    static func size(_ b: Board) -> (Int, Int) { b.dials > 0 ? (Int(b.width * 3), Int((b.strip.maxY - 9) * 3)) : (b.cols * 388 - 100, b.rows * 388 - 100 + (b.infobar ? 250 : 0)) }
    /// where each piece of a wallpaper lies in the whole deck (pixels as in `size`, from the top left), scaled by k:
    /// the keys, the gaps between pairs of rows, the Infobar or the touch strip, and what lies behind the touch lights
    static func pieces(_ b: Board, _ k: Double = 1) -> [(String, CGRect)] {
        let (W, H) = size(b), free = b.dials > 0, dy = free ? 378 : 388
        var r: [(String, CGRect)] = []
        for c in 0..<b.cols {
            let x = free ? Int(b.place(c).minX * 3) : c * 388
            for row in 0..<b.rows { r.append(("c\(c)r\(row)", CGRect(x: x, y: row * dy, width: 288, height: 288))) }
            for p in 0..<b.rows / 2 { r.append(("c\(c)gap\(nth(p))", CGRect(x: x, y: p * 2 * dy + 288, width: 288, height: dy - 288))) }
        }
        if b.infobar { r.append(("infobar", CGRect(x: (W - 696) / 2, y: H - 150, width: 696, height: 150))) }       // 232 x 50 at 1.5 times the size of the keys' pixels
        if free { let y = Int((b.strip.minY - 9) * 3); r.append(("strip", CGRect(x: Int(b.strip.minX * 3), y: y, width: Int(b.strip.width * 3), height: H - y))) }
        if b.touch { for (i, c) in [0, b.cols - 1].enumerated() { r.append(("touch\(i)", CGRect(x: c * 388, y: H - 150, width: 288, height: 150))) } }   // beside the Infobar, behind the touch lights
        return k == 1 ? r : r.map { ($0.0, CGRect(x: ($0.1.minX * k).rounded(), y: ($0.1.minY * k).rounded(), width: ($0.1.width * k).rounded(), height: ($0.1.height * k).rounded())) }
    }
    /// how light a picture is, 0 to 255, and how much black goes over it: white icons need a calm, rather dark picture
    static func light(_ im: CGImage) -> Double {
        let small = Glass.context(16, 16); small.draw(im, in: CGRect(x: 0, y: 0, width: 16, height: 16))
        let px = small.data!.bindMemory(to: UInt8.self, capacity: 1024)
        return (0..<256).reduce(0.0) { $0 + 0.2126 * Double(px[$1 * 4]) + 0.7152 * Double(px[$1 * 4 + 1]) + 0.0722 * Double(px[$1 * 4 + 2]) } / 256
    }
    static func dim(_ im: CGImage) -> Double { dim(light: light(im)) }
    static func dim(light l: Double) -> Double { l > 92 ? min(0.6, 1 - 92 / l) : 0 }
    /// cuts a picture into keys, filling the whole deck, and calculates their glass
    static func make(_ im: CGImage, _ dir: String, _ b: Board, light known: Double? = nil, glass calc: Bool = true) -> Bool {
        let (W, H) = size(b), s = max(Double(W) / Double(im.width), Double(H) / Double(im.height))
        let g = Glass.context(W, H); g.draw(im, in: CGRect(x: (Double(W) - Double(im.width) * s) / 2, y: (Double(H) - Double(im.height) * s) / 2, width: Double(im.width) * s, height: Double(im.height) * s))
        let light = known ?? Walls.light(im), dark = Walls.dim(light: light)
        if dark > 0 { g.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: dark)); g.fill(CGRect(x: 0, y: 0, width: W, height: H)) }
        let deck = g.makeImage()!
        let all = pieces(b)
        DispatchQueue.concurrentPerform(iterations: all.count) { n in autoreleasepool { Glass.save(deck.cropping(to: all[n].1)!, "\(dir)/bg/\(all[n].0).png") } }
        let ok = FileManager.default.createFile(atPath: dir + "/bg/done", contents: Data("ok".utf8))
        return calc ? glass(dir, dark: light < 40, b) : ok
    }
    /// the calculated glass for a folder that has its slices
    static func glass(_ dir: String, dark: Bool, _ b: Board = .neo) -> Bool {
        let hair = dark ? 0.45 : 0.62
        let bar = b.infobar ? Glass.load(dir + "/bg/infobar.png") : nil
        guard bar != nil || !b.infobar, (0..<b.keys).allSatisfy({ FileManager.default.fileExists(atPath: "\(dir)/bg/c\(b.col($0))r\(b.row($0)).png") }) else { return false }
        DispatchQueue.concurrentPerform(iterations: b.cols) { c in autoreleasepool {
            let k = (0..<b.rows).compactMap { Glass.load("\(dir)/bg/c\(c)r\($0).png") }
            guard k.count == b.rows else { return }
            for r in 0..<b.rows {
                Glass.save(Glass.tile(k[r], hair: hair), "\(dir)/tile/c\(c)r\(r).png"); Glass.save(Glass.tile(k[r], white: 0.08, hair: hair), "\(dir)/tile/lit/c\(c)r\(r).png")
            }
            for p in 0..<b.rows / 2 { Glass.save(Glass.pill(column(k[2 * p], Glass.load("\(dir)/bg/c\(c)gap\(nth(p)).png"), k[2 * p + 1]), hair: hair), "\(dir)/pill-c\(c)\(nth(p)).png") }
        } }
        if let bar { Glass.save(Glass.bar(bar, hair: hair), "\(dir)/tile/infobar.png") }
        return FileManager.default.createFile(atPath: dir + "/tile/done", contents: Data("ok".utf8))
    }
    /// an app's icon as a picture the engine can draw
    static func icon(ofApp path: String) -> String? { Apps.shared.file(path) }
}
