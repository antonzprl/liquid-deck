// Your own icons: layers of glass on a background, like in Apple's Icon Composer. This file has what an icon is made of
// and the list of all of them; IconRender draws them, IconEditor changes them, IconFile reads and writes Icon Composer's files.
import AppKit
import CryptoKit
import SwiftUI

private extension KeyedDecodingContainer {
    /// files of older and newer versions: what is missing or unreadable gets its usual value
    func get<T: Decodable>(_ k: Key, _ usual: T) -> T { (try? decodeIfPresent(T.self, forKey: k)) ?? usual }
}

/// how something is colored. Colors are "#rrggbb" or "#rrggbbaa"
struct Fill: Codable, Equatable {
    var kind = "color"                                        // own: the colors it has, color, soft: one color that gets lighter towards the top, gradient
    var a = "#ffffff", b = "#8e8e93"
    var from = [0.5, 0.0], to = [0.5, 1.0]                    // a gradient goes from here to there, as shares of what it fills
    init(_ kind: String = "color", _ a: String = "#ffffff", _ b: String = "#8e8e93") { self.kind = kind; self.a = a; self.b = b }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self), n = Fill()
        kind = c.get(.kind, n.kind); a = c.get(.a, n.a); b = c.get(.b, n.b); from = c.get(.from, n.from); to = c.get(.to, n.to)
        if from.count != 2 || to.count != 2 { from = n.from; to = n.to }
    }
    /// clockwise, 0 = from top to bottom
    var angle: Double {
        get { let v = (atan2(from[0] - to[0], to[1] - from[1]) * 180 / .pi).rounded(); return v == -180 ? 180 : v }
        set { let r = newValue * .pi / 180, x = -sin(r) / 2, y = cos(r) / 2, k = 1 / max(abs(sin(r)), abs(cos(r))); from = [0.5 - x * k, 0.5 - y * k]; to = [0.5 + x * k, 0.5 + y * k] }
    }
}
/// one picture in an icon. Lengths are points on a canvas of 1024, x and y how far its middle is from the middle of the icon
struct IconLayer: Codable, Equatable, Identifiable {
    var id = Icon.new(), name = "", kind = "symbol", content = "star.fill"        // kind: symbol, text, emoji, shape, picture, app
    var fill = Fill(), dark: Fill?                            // dark: another one for the Dark style
    var weight: String?                                       // text
    var opacity = 1.0, glass = true, blend = "normal", hidden = false, x = 0.0, y = 0.0, scale = 1.0
    init(_ kind: String, _ content: String, _ name: String, _ fill: Fill = Fill()) { self.kind = kind; self.content = content; self.name = name; self.fill = fill }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self); self.init("symbol", "star.fill", "")
        id = c.get(.id, id); name = c.get(.name, ""); kind = c.get(.kind, kind); content = c.get(.content, content); fill = c.get(.fill, fill); dark = c.get(.dark, nil); weight = c.get(.weight, nil)
        opacity = c.get(.opacity, 1); glass = c.get(.glass, true); blend = c.get(.blend, blend); hidden = c.get(.hidden, false); x = c.get(.x, 0); y = c.get(.y, 0); scale = c.get(.scale, 1)
    }
}
/// layers that are one piece of glass. Apple calls it a group; one that isn't a folder is shown as its only layer
struct IconPart: Codable, Equatable, Identifiable {
    var id = Icon.new(), name = "", folder = false, layers: [IconLayer] = [], hidden = false
    var light = true, blur = 0.0, clear = 0.0, shadow = "neutral", depth = 0.5    // clear: how much you see through it; depth: how strong its shadow is
    var opacity = 1.0, blend = "normal", x = 0.0, y = 0.0, scale = 1.0
    init(_ l: [IconLayer], folder: String? = nil) { layers = l; if let folder { self.folder = true; name = folder } }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self); self.init([])
        id = c.get(.id, id); name = c.get(.name, ""); folder = c.get(.folder, false); layers = c.get(.layers, []); hidden = c.get(.hidden, false)
        light = c.get(.light, true); blur = c.get(.blur, 0); clear = c.get(.clear, 0); shadow = c.get(.shadow, shadow); depth = c.get(.depth, 0.5)
        opacity = c.get(.opacity, 1); blend = c.get(.blend, blend); x = c.get(.x, 0); y = c.get(.y, 0); scale = c.get(.scale, 1)
        if !folder && layers.count != 1 { folder = true }
    }
}
struct Icon: Codable, Equatable, Identifiable {
    enum Style: String, CaseIterable { case normal, dark, clear, tinted
        var name: String { ["normal": "Default", "dark": "Dark", "clear": "Clear", "tinted": "Tinted"][rawValue]! } }
    var id = Icon.new(), name = "New Icon"
    var glass = false, look: GlassLook?                       // live glass as the background; its own look, nil = like the page
    var back = Fill("soft", "#0a84ff", "#5e5ce6"), dark: Fill?
    var parts: [IconPart] = []                                // the front one first
    var style = "normal", tint = "#0a84ff"
    static func new() -> String { String(UUID().uuidString.prefix(8)).lowercased() }
    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self); self.init()
        id = c.get(.id, id); name = c.get(.name, name); glass = c.get(.glass, false); look = c.get(.look, nil); back = c.get(.back, back); dark = c.get(.dark, nil)
        parts = c.get(.parts, []); style = c.get(.style, style); tint = c.get(.tint, tint)
    }
    var worn: Style { Style(rawValue: style) ?? .normal }
    /// the wallpaper shines through: a glass background, and every icon in the Clear style, as on the home screen
    var onGlass: Bool { glass || worn == .clear }
    /// the glass of the page with this icon's color and light; its shape and how it is pressed stay
    func look(on page: GlassLook) -> GlassLook {
        var g = page
        if glass, let l = look { g.tint = l.tint; g.tintAmount = l.tintAmount; g.frost = l.frost; g.bend = l.bend; g.light = l.light }
        if worn == .dark { g.type = "dark" }
        return g
    }
    func part(of layer: String) -> Int? { parts.firstIndex { $0.layers.contains { $0.id == layer } } }
}

/// all your icons: one file each in the data folder, and their pictures
final class Icons: ObservableObject {
    static let shared = Icons()
    static let mark = "own:"                                  // Key.icon of a button with one of your icons
    static var dir: String { BASE + "/my-icons" }
    @Published private(set) var all: [Icon] = []              // the newest first
    var onChange: () -> Void = {}
    /// what a key shows instead of a symbol on glass. file: the same for the engine
    struct Face { let image: CGImage, file: String, glass: Bool, icon: Icon }
    private var faces: [String: Face] = [:]
    private var order: [String: Date] = [:]
    private init() {
        for f in (try? FileManager.default.contentsOfDirectory(atPath: Icons.dir)) ?? [] where f.hasSuffix(".json") {
            let p = Icons.dir + "/" + f
            guard let d = FileManager.default.contents(atPath: p), var i = try? JSONDecoder().decode(Icon.self, from: d) else { log("icon \(f) is unreadable, left as it is"); continue }
            i.id = String(f.dropLast(5)); all.append(i)
            order[i.id] = (try? FileManager.default.attributesOfItem(atPath: p))?[.creationDate] as? Date
        }
        all.sort { (order[$0.id] ?? .distantPast) > (order[$1.id] ?? .distantPast) }
    }
    func icon(_ id: String) -> Icon? { all.first { $0.id == id } }
    /// the icon a button wears
    static func worn(_ k: Key) -> String? { k.icon.flatMap { $0.hasPrefix(mark) ? String($0.dropFirst(mark.count)) : nil } }
    /// what a small drawing of a button shows: a symbol or a file; nil = its standard icon, also when its own one was deleted
    static func glyph(_ k: Key) -> String? { guard let id = worn(k) else { return k.icon }; return shared.face(id)?.file }
    /// the icon that is the whole key; nil = something else: a symbol, an app, only the name
    static func face(_ k: Key) -> Face? {
        guard let id = worn(k), Kind.of(k).engine == "custom", k.labelAt != "middle" || (k.label ?? "").isEmpty else { return nil }
        return shared.face(id)
    }
    func face(_ id: String) -> Face? {
        if let f = faces[id] { return f }
        guard let i = icon(id) else { return nil }
        let file = Icons.dir + "/drawn/" + id + "-" + Icons.print(i) + ".png", ready = Glass.load(file)
        guard let im = ready ?? IconRender.shared.framed(i, 512) else { return nil }
        if ready == nil { Glass.save(im, file); sweep(id, but: file) }
        let f = Face(image: im, file: file, glass: i.onGlass, icon: i)
        faces[id] = f; return f
    }
    /// pictures of how it looked before
    private func sweep(_ id: String, but file: String) {
        let d = Icons.dir + "/drawn/"
        for f in (try? FileManager.default.contentsOfDirectory(atPath: d)) ?? [] where f.hasPrefix(id + "-") && d + f != file { try? FileManager.default.removeItem(atPath: d + f) }
    }
    /// changes with everything that changes its picture, and when the renderer draws differently
    private static func print(_ i: Icon) -> String {
        let e = JSONEncoder(); e.outputFormatting = .sortedKeys
        var j = i; j.name = ""; j.look = nil
        return SHA256.hash(data: ((try? e.encode(j)) ?? Data()) + Data("\(IconRender.version)".utf8)).prefix(6).map { String(format: "%02x", $0) }.joined()
    }
    func save(_ i: Icon) {
        guard icon(i.id) != i else { return }
        if let n = all.firstIndex(where: { $0.id == i.id }) { all[n] = i } else { all.insert(i, at: 0); order[i.id] = Date() }
        faces[i.id] = nil
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try FileManager.default.createDirectory(atPath: Icons.dir, withIntermediateDirectories: true)
            try e.encode(i).write(to: URL(fileURLWithPath: Icons.dir + "/" + i.id + ".json"), options: .atomic)
        } catch { log("icon \(i.id): \(error.localizedDescription)") }
        onChange()
    }
    /// its file goes to the Trash, so it can come back
    func remove(_ id: String) {
        all.removeAll { $0.id == id }; faces[id] = nil
        let u = URL(fileURLWithPath: Icons.dir + "/" + id + ".json")
        if FAKE != nil { try? FileManager.default.removeItem(at: u) } else { do { try FileManager.default.trashItem(at: u, resultingItemURL: nil) } catch { log("icon \(id): \(error.localizedDescription)") } }
        sweep(id, but: ""); onChange()
    }
    /// a picture for a layer: a copy of the file, so vector drawings stay sharp. Returns its name
    static func keep(_ d: Data, _ ext: String) -> String? {
        guard NSImage(data: d)?.isValid == true else { return nil }
        let name = SHA256.hash(data: d).prefix(10).map { String(format: "%02x", $0) }.joined() + "." + ext, to = dir + "/art/" + name
        guard !FileManager.default.fileExists(atPath: to) else { return name }
        do { try FileManager.default.createDirectory(atPath: dir + "/art", withIntermediateDirectories: true); try d.write(to: URL(fileURLWithPath: to), options: .atomic); return name } catch { log("icon art: \(error.localizedDescription)"); return nil }
    }
}
