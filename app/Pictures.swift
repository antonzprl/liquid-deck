// Your own pictures on keys, also the ones from Elgato profiles and plugins. Each gets a glass version:
// the solid background is taken away and only the symbol stays, so the glass shows around it.
import AppKit
import CryptoKit

enum Pictures {
    static var dir: String { BASE + "/images" }
    static let side = 288                                     // twice the key, enough for every model

    /// a copy in the data folder, so the picture stays when the original moves; the path of the copy
    static func add(_ url: URL, in folder: String? = nil) -> String? { NSImage(contentsOf: url).flatMap { add($0, in: folder) } }
    static func add(data: Data, in folder: String? = nil) -> String? { NSImage(data: data).flatMap { add($0, in: folder) } }
    /// "data:image/png;base64,...", "data:image/svg+xml;charset=utf8,<svg ...>" or a file
    static func add(uri: String, folder: String? = nil, in to: String? = nil) -> String? {
        if uri.hasPrefix("data:"), let comma = uri.firstIndex(of: ",") {
            let head = uri[..<comma], body = String(uri[uri.index(after: comma)...])
            if head.hasSuffix(";base64") { return Data(base64Encoded: body, options: .ignoreUnknownCharacters).flatMap { add(data: $0, in: to) } }
            return add(data: Data((body.removingPercentEncoding ?? body).utf8), in: to)
        }
        if uri.trimmingCharacters(in: .whitespaces).hasPrefix("<svg") || uri.trimmingCharacters(in: .whitespaces).hasPrefix("<?xml") { return add(data: Data(uri.utf8), in: to) }
        if let folder { return file(uri, in: folder).flatMap { add(URL(fileURLWithPath: $0), in: to) } }
        return nil
    }
    /// Elgato names pictures without their ending and has sharper ones with @2x
    static func file(_ name: String, in folder: String) -> String? {
        let base = name.hasPrefix("/") ? name : folder + "/" + name
        let ext = (base as NSString).pathExtension.lowercased()
        let tries = ["png", "svg", "gif", "jpg", "jpeg"].contains(ext) ? [(base as NSString).deletingPathExtension + "@2x." + ext, base]
            : ["@2x.png", ".png", ".svg", "@2x.gif", ".gif", ".jpg", ""].map { base + $0 }
        let root = URL(fileURLWithPath: folder).standardizedFileURL.path
        return tries.first { p in URL(fileURLWithPath: p).standardizedFileURL.path.hasPrefix(root + "/") && FileManager.default.fileExists(atPath: p) && !isFolder(p) }
    }
    private static func isFolder(_ p: String) -> Bool { var d: ObjCBool = false; return FileManager.default.fileExists(atPath: p, isDirectory: &d) && d.boolValue }

    static func add(_ im: NSImage, in folder: String? = nil) -> String? {
        let dir = folder ?? dir
        guard im.size.width > 0, im.size.height > 0 else { return nil }
        let c = Glass.context(side, side)
        let s = min(Double(side) / im.size.width, Double(side) / im.size.height), w = im.size.width * s, h = im.size.height * s
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        im.draw(in: NSRect(x: (Double(side) - w) / 2, y: (Double(side) - h) / 2, width: w, height: h))
        NSGraphicsContext.restoreGraphicsState()
        guard let cg = c.makeImage(), let png = png(cg) else { return nil }
        let name = SHA256.hash(data: png).prefix(10).map { String(format: "%02x", $0) }.joined() + ".png"
        let out = dir + "/" + name
        if !FileManager.default.fileExists(atPath: out) {
            try? FileManager.default.createDirectory(atPath: dir + "/glass", withIntermediateDirectories: true)
            try? png.write(to: URL(fileURLWithPath: out), options: .atomic)
            if let g = glass(made: cg) { Glass.save(g, dir + "/glass/" + name) }
        }
        return out
    }
    /// the glass version of one of our pictures; nil for photos and other pictures without one background
    static func glass(_ path: String) -> String? {
        guard isOwn(path) else { return nil }
        let g = (path as NSString).deletingLastPathComponent + "/glass/" + (path as NSString).lastPathComponent
        return FileManager.default.fileExists(atPath: g) ? g : nil
    }
    static func isOwn(_ path: String) -> Bool { path.hasPrefix(dir + "/") || path.hasPrefix(BASE + "/plugin-images/") }

    private static func png(_ im: CGImage) -> Data? {
        let d = NSMutableData()
        guard let dst = CGImageDestinationCreateWithData(d, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dst, im, nil)
        return CGImageDestinationFinalize(dst) ? d as Data : nil
    }

    /// keeps what differs from the background along the edge; already see-through pictures stay as they are.
    /// Cut to what is visible and centred, so it sits in the key like a symbol does.
    static func glass(made im: CGImage) -> CGImage? {
        let n = side, c = Glass.context(n, n)
        c.clear(CGRect(x: 0, y: 0, width: n, height: n)); c.draw(im, in: CGRect(x: 0, y: 0, width: n, height: n))
        guard let raw = c.data else { return nil }
        let px = raw.bindMemory(to: UInt8.self, capacity: n * n * 4)
        var clear = 0
        for i in 0..<n * n where px[i * 4 + 3] < 128 { clear += 1 }
        if clear < n * n / 25 {                                 // solid: what is the background?
            var ring: [(Double, Double, Double)] = []
            for i in 0..<n { for j in [0, 1, 2, n - 3, n - 2, n - 1] { for (x, y) in [(i, j), (j, i)] { let o = (y * n + x) * 4; ring.append((Double(px[o]), Double(px[o + 1]), Double(px[o + 2]))) } } }
            let r = ring.map(\.0).sorted()[ring.count / 2], g = ring.map(\.1).sorted()[ring.count / 2], b = ring.map(\.2).sorted()[ring.count / 2]
            let off = ring.filter { abs($0.0 - r) + abs($0.1 - g) + abs($0.2 - b) > 45 }.count
            if off > ring.count / 6 { return nil }              // a photo: no one background to take away
            for i in 0..<n * n {
                let o = i * 4, a0 = Double(px[o + 3]) / 255
                guard a0 > 0 else { continue }
                let pr = Double(px[o]) / a0, pg = Double(px[o + 1]) / a0, pb = Double(px[o + 2]) / a0
                let d = ((pr - r) * (pr - r) + (pg - g) * (pg - g) + (pb - b) * (pb - b)).squareRoot()
                let a = max(0, min(1, (d - 22) / 70))
                if a <= 0 { px[o] = 0; px[o + 1] = 0; px[o + 2] = 0; px[o + 3] = 0; continue }
                // the colour in front, without the background mixed into its soft edge
                func fg(_ v: Double, _ bg: Double) -> UInt8 { UInt8(max(0, min(255, bg + (v - bg) / a)) * a * a0) }
                px[o] = fg(pr, r); px[o + 1] = fg(pg, g); px[o + 2] = fg(pb, b); px[o + 3] = UInt8(a * a0 * 255)
            }
        }
        // what is visible
        var x0 = n, y0 = n, x1 = -1, y1 = -1
        for y in 0..<n { for x in 0..<n where px[(y * n + x) * 4 + 3] > 24 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } }
        guard x1 >= x0, (x1 - x0) * (y1 - y0) > 16, let cut = c.makeImage()?.cropping(to: CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1)) else { return nil }
        let w = Double(cut.width), h = Double(cut.height), s = 200 / max(w, h), out = Glass.context(200, 200)
        out.draw(cut, in: CGRect(x: (200 - w * s) / 2, y: (200 - h * s) / 2, width: w * s, height: h * s))
        return out.makeImage()
    }
}
