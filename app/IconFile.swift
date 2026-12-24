// Reads and writes the files of Apple's Icon Composer: a folder NAME.icon with icon.json and the pictures of the layers.
import AppKit

enum IconFile {
    struct Failed: Error { let text: String }

    // ---------- reading ----------
    static func read(_ u: URL) throws -> Icon {
        guard let d = FileManager.default.contents(atPath: u.path + "/icon.json"), let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { throw Failed(text: "This is not an icon from Icon Composer.") }
        var i = Icon(); i.name = u.deletingPathExtension().lastPathComponent
        i.back = value(j, "fill") as? String == "system-dark" ? IconRender.night : fill(value(j, "fill")) ?? IconRender.day; if i.back.kind == "own" { i.back = IconRender.day }
        i.dark = value(j, "fill", "dark").flatMap { $0 is String ? nil : fill($0) }
        for g in j["groups"] as? [[String: Any]] ?? [] {
            var p = IconPart([]); p.name = g["name"] as? String ?? ""
            for l in g["layers"] as? [[String: Any]] ?? [] {
                guard let file = value(l, "image-name") as? String, let x = layer(l, file, u) else { continue }
                p.layers.append(x)
            }
            if p.layers.isEmpty { continue }
            p.folder = p.layers.count > 1; if p.folder, p.name.isEmpty { p.name = "Group" }
            p.hidden = value(g, "hidden") as? Bool ?? false; p.light = value(g, "specular") as? Bool ?? true
            p.opacity = number(value(g, "opacity")) ?? 1; p.blend = blend(value(g, "blend-mode")); p.blur = number(value(g, "blur-material")) ?? 0
            let t = value(g, "translucency") as? [String: Any]; p.clear = t?["enabled"] as? Bool ?? true ? number(t?["value"]) ?? 0.5 : 0
            if let s = value(g, "shadow") as? [String: Any] { p.shadow = ["none": "none", "layer-color": "color"][s["kind"] as? String ?? ""] ?? "neutral"; p.depth = number(s["opacity"]) ?? 0.5 }
            (p.x, p.y, p.scale) = place(value(g, "position"))
            i.parts.append(p)
        }
        return i
    }
    private static func layer(_ l: [String: Any], _ file: String, _ u: URL) -> IconLayer? {
        // only a file inside the icon's own folder
        let at = u.appendingPathComponent("Assets").appendingPathComponent((file as NSString).lastPathComponent), ext = at.pathExtension.lowercased()
        guard ["svg", "png", "jpg", "jpeg", "heic", "pdf", "webp"].contains(ext), let d = FileManager.default.contents(atPath: at.path), let kept = Icons.keep(d, ext) else { log("icon import: can't read the picture of a layer (\(["svg", "png", "jpg", "jpeg", "heic", "pdf", "webp"].contains(ext) ? ext : "another kind"))"); return nil }
        var x = IconLayer("picture", kept, l["name"] as? String ?? at.deletingPathExtension().lastPathComponent)
        x.fill = fill(value(l, "fill")) ?? Fill("own"); x.dark = value(l, "fill", "dark").flatMap { fill($0) }
        x.glass = value(l, "glass") as? Bool ?? true; x.opacity = number(value(l, "opacity")) ?? 1; x.hidden = value(l, "hidden") as? Bool ?? false; x.blend = blend(value(l, "blend-mode"))
        (x.x, x.y, x.scale) = place(value(l, "position"))
        return x
    }
    /// a setting, or the one for an appearance
    private static func value(_ d: [String: Any], _ k: String, _ look: String? = nil) -> Any? {
        let all = d[k + "-specializations"] as? [[String: Any]] ?? []
        if let look { return all.first { $0["appearance"] as? String == look && ($0["idiom"] == nil || $0["idiom"] as? String == "square") }?["value"] }
        return d[k] ?? all.first { $0["appearance"] as? String == "light" }?["value"] ?? all.first { $0["appearance"] == nil && ($0["idiom"] == nil || $0["idiom"] as? String == "square") }?["value"] ?? all.first { $0["appearance"] == nil }?["value"]
    }
    private static func number(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }
    private static func blend(_ v: Any?) -> String { (v as? String).flatMap { IconRender.blends.contains($0) ? $0 : nil } ?? "normal" }
    private static func place(_ v: Any?) -> (Double, Double, Double) {
        let p = v as? [String: Any], t = p?["translation-in-points"] as? [Any] ?? []
        return (number(t.first) ?? 0, number(t.dropFirst().first) ?? 0, number(p?["scale"]) ?? 1)
    }
    private static func fill(_ v: Any?) -> Fill? {
        if v is String { return Fill("own") }
        guard let d = v as? [String: Any] else { return nil }
        if let s = d["solid"] as? String, let c = color(s) { return Fill("color", c) }
        if let s = d["automatic-gradient"] as? String, let c = color(s) { return Fill("soft", c) }
        if let g = d["linear-gradient"] as? [String], let a = g.first.flatMap(color), let b = g.last.flatMap(color) {
            var f = Fill("gradient", a, b)
            func p(_ k: String) -> [Double]? { ((d["orientation"] as? [String: Any])?[k] as? [String: Any]).flatMap { q in number(q["x"]).flatMap { x in number(q["y"]).map { [x, $0] } } } }
            f.from = p("start") ?? [0.5, 0]; f.to = p("stop") ?? [0.5, 1]
            return f
        }
        return nil
    }
    /// "display-p3:0.2,0.4,1,1" and its relatives
    static func color(_ s: String) -> String? {
        let p = s.split(separator: ":"), v = p.last?.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) } ?? []
        guard p.count == 2, v.count >= 2 else { return nil }
        let space = p[0].lowercased()
        let c: [Double]
        if space.contains("gray") { c = [v[0], v[0], v[0], v[1]] } else {
            guard v.count >= 3 else { return nil }
            c = [v[0], v[1], v[2], v.count > 3 ? v[3] : 1]
            if space.contains("p3"), let n = NSColor(displayP3Red: c[0], green: c[1], blue: c[2], alpha: 1).usingColorSpace(.sRGB) { return code([n.redComponent, n.greenComponent, n.blueComponent], c[3]) }
        }
        return code(Array(c.prefix(3)), c[3])
    }
    private static func code(_ c: [Double], _ a: Double) -> String { IconRender.hex(c) + (a < 0.998 ? String(format: "%02x", Int((max(0, a) * 255).rounded())) : "") }

    /// for the log, which can end up in a public report: never what a file is called
    static func why(_ e: Error) -> String { e is Failed ? "not an icon this version can read" : "\((e as NSError).domain) \((e as NSError).code)" }
    static func compare(_ a: [String]) -> Int32 {
        for k in stride(from: 0, to: a.count - 3, by: 4) {
            do {
                var i = try read(URL(fileURLWithPath: a[k])); i.style = a[k + 1]; if i.worn == .tinted { i.tint = "#0081b5" }
                guard let im = IconRender.shared.picture(i, Int(a[k + 2]) ?? 1024) else { return 1 }
                Glass.save(im, a[k + 3]); print("ICON \((a[k + 3] as NSString).lastPathComponent) \(Int(IconRender.shared.time * 1000)) ms")
            } catch { print("\(a[k]): \((error as? Failed)?.text ?? error.localizedDescription)"); return 1 }
        }
        return 0
    }

    // ---------- writing ----------
    static func write(_ i: Icon, _ u: URL) throws {
        let fm = FileManager.default, tmp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".icon"); defer { try? fm.removeItem(at: tmp) }
        try fm.createDirectory(at: tmp.appendingPathComponent("Assets"), withIntermediateDirectories: true)
        var used = Set<String>()
        let groups: [[String: Any]] = try i.parts.map { p in
            let layers: [[String: Any]] = try p.layers.map { l in
                let title = l.name.isEmpty ? l.kind.capitalized : l.name, plain = title.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) && $0.isASCII ? String($0) : "-" }.joined().split(separator: "-").joined(separator: "-").lowercased()
                let ext = l.kind == "picture" ? (l.content as NSString).pathExtension : "png"
                var name = (plain.isEmpty ? "layer" : plain), n = 2; while !used.insert(name).inserted { name = (plain.isEmpty ? "layer" : plain) + "-\(n)"; n += 1 }
                let to = tmp.appendingPathComponent("Assets/\(name).\(ext)")
                var at: [Any] = [l.x, l.y], scale = l.scale
                if l.kind == "picture" { try fm.copyItem(atPath: Icons.dir + "/art/" + l.content, toPath: to.path) }
                else {      // a picture of the whole canvas with the layer in its size, so it stays sharp
                    guard let im = canvas(l) else { throw Failed(text: "The layer “\(title)” could not be drawn.") }
                    Glass.save(im, to.path); at = [l.x, l.y]; scale = 1
                }
                var o: [String: Any] = ["name": title, "image-name": "\(name).\(ext)", "glass": l.glass, "position": ["scale": scale, "translation-in-points": at]]
                put(&o, "fill", l.fill, l.dark)
                if l.opacity < 1 { o["opacity"] = l.opacity }; if l.hidden { o["hidden"] = true }; if l.blend != "normal" { o["blend-mode"] = l.blend }
                return o
            }
            var o: [String: Any] = ["name": p.folder ? p.name : p.layers.first?.name ?? "", "layers": layers, "specular": p.light, "translucency": ["enabled": p.clear > 0, "value": p.clear > 0 ? p.clear : 0.5] as [String: Any],
                                    "shadow": ["kind": p.shadow == "color" ? "layer-color" : p.shadow, "opacity": p.depth] as [String: Any], "position": ["scale": p.scale, "translation-in-points": [p.x, p.y]] as [String: Any]]
            if p.blur > 0 { o["blur-material"] = p.blur }; if p.opacity < 1 { o["opacity"] = p.opacity }; if p.hidden { o["hidden"] = true }; if p.blend != "normal" { o["blend-mode"] = p.blend }
            return o
        }
        var j: [String: Any] = ["groups": groups, "supported-platforms": ["squares": "shared"]]
        put(&j, "fill", i.back, i.dark)
        try JSONSerialization.data(withJSONObject: j, options: [.prettyPrinted, .sortedKeys]).write(to: tmp.appendingPathComponent("icon.json"))
        if fm.fileExists(atPath: u.path) { _ = try fm.replaceItemAt(u, withItemAt: tmp) } else { try fm.moveItem(at: tmp, to: u) }
    }
    private static func put(_ o: inout [String: Any], _ k: String, _ f: Fill, _ dark: Fill?) {
        if let dark { o[k + "-specializations"] = [["value": json(f)], ["appearance": "dark", "value": json(dark)]] as [[String: Any]] } else { o[k] = json(f) }
    }
    private static func json(_ f: Fill) -> Any {
        func c(_ h: String) -> String { "srgb:" + (IconRender.rgb(h) + [IconRender.alpha(h)]).map { String(format: "%.5f", $0) }.joined(separator: ",") }
        switch f.kind {
        case "own": return "automatic"
        case "soft": return ["automatic-gradient": c(f.a)]
        case "gradient": return ["linear-gradient": [c(f.a), c(f.b)], "orientation": ["start": ["x": f.from[0], "y": f.from[1]], "stop": ["x": f.to[0], "y": f.to[1]]]] as [String: Any]
        default: return ["solid": c(f.a)]
        }
    }
    private static func canvas(_ l: IconLayer) -> CGImage? {
        let b = IconArt.box(l), s = l.scale, g = Glass.context(1024, 1024); g.clear(CGRect(x: 0, y: 0, width: 1024, height: 1024))
        guard let im = IconArt.piece(l, max(b.width, b.height) * s)?.image else { return nil }
        g.draw(im, in: CGRect(x: 512 + b.minX * s, y: 512 - b.maxY * s, width: b.width * s, height: b.height * s))
        return g.makeImage()
    }
}
