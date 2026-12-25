// The icon you are working on in the editor: what is selected, every change, undo, and the pictures of it.
import AppKit
import SwiftUI
import UniformTypeIdentifiers

final class IconDesk: ObservableObject {
    enum Sel: Equatable { case back, part(String), layer(String) }
    @Published private(set) var icon: Icon
    @Published var sel = Sel.back
    @Published private(set) var past: [Icon] = []
    private var future: [Icon] = []                           // what was undone
    @Published private(set) var image: CGImage?
    @Published private(set) var thumbs: [Icon.Style: CGImage] = [:]
    @Published var shut = Set<String>()                       // folders whose layers are not listed
    let slot: Int?, page: Int                                 // the button it was opened from
    let fresh: Bool                                           // was made just now
    private(set) var touched = false
    var first: () -> Void = {}                                // a new icon goes onto its button with the first change
    private var lastEdit = ("", Date.distantPast), later: DispatchWorkItem?, saving: DispatchWorkItem?

    init(_ i: Icon, fresh: Bool, slot: Int?, page: Int) { icon = i; self.fresh = fresh; self.slot = slot; self.page = page; if let p = i.parts.first { sel = p.folder ? .part(p.id) : .layer(p.layers[0].id) }; draw() }

    // ---------- changing ----------
    /// same key shortly after another = one undo step, like in Store
    func edit(_ key: String = "", _ f: (inout Icon) -> Void) {
        var i = icon; f(&i)
        guard i != icon else { return }
        if key.isEmpty || lastEdit.0 != key || Date().timeIntervalSince(lastEdit.1) > 2 { past.append(icon); if past.count > 100 { past.removeFirst() } }
        lastEdit = (key, Date()); future = []; icon = i; changed()
    }
    func undo() { guard let i = past.popLast() else { return }; lastEdit = ("", .distantPast); future.append(icon); icon = i; settle(); changed() }
    func redo() { guard let i = future.popLast() else { return }; lastEdit = ("", .distantPast); past.append(icon); icon = i; settle(); changed() }
    /// one gesture is one step: forget which one came before
    func pause() { lastEdit = ("", .distantPast) }
    private func changed() {
        draw(); saving?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.keep() }
        saving = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: w)
    }
    func keep() { saving?.cancel(); saving = nil; Icons.shared.save(icon); if !touched { touched = true; first() } }
    /// writes what is still waiting
    func flush() { if saving != nil { keep() } }
    private func settle() {
        switch sel {
        case .back: break
        case .part(let p): if part(p) == nil { sel = .back }
        case .layer(let l): if layer(l) == nil { sel = .back }
        }
    }
    private func draw() {
        image = IconRender.shared.framed(icon, 1024)
        later?.cancel()
        let w = DispatchWorkItem { [weak self] in guard let self else { return }; for s in Icon.Style.allCases { var i = self.icon; i.style = s.rawValue; self.thumbs[s] = IconRender.shared.framed(i, 400, fine: false) } }
        later = w; if thumbs.isEmpty { w.perform() } else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: w) }
    }

    // ---------- finding ----------
    func part(_ id: String) -> IconPart? { icon.parts.first { $0.id == id } }
    func layer(_ id: String) -> (IconPart, IconLayer)? { icon.part(of: id).flatMap { n in icon.parts[n].layers.first { $0.id == id }.map { (icon.parts[n], $0) } } }
    func change(layer id: String, _ k: String = "", _ f: (inout IconLayer) -> Void) { edit(k.isEmpty ? "" : id + k) { i in if let p = i.part(of: id), let n = i.parts[p].layers.firstIndex(where: { $0.id == id }) { f(&i.parts[p].layers[n]) } } }
    func change(part id: String, _ k: String = "", _ f: (inout IconPart) -> Void) { edit(k.isEmpty ? "" : id + k) { i in if let p = i.parts.firstIndex(where: { $0.id == id }) { f(&i.parts[p]) } } }
    /// in the Dark style you give colors only for Dark
    func fill(_ l: IconLayer) -> Fill { IconRender.fill(l, icon) }
    func fill(layer id: String, _ k: String = "", _ f: (inout Fill) -> Void) { let dark = icon.worn == .dark, i = icon; change(layer: id, k) { l in var v = IconRender.fill(l, i); f(&v); if dark { l.dark = v } else { l.fill = v } } }
    var back: Fill { icon.worn == .dark ? icon.dark ?? IconRender.night : icon.back }
    func back(_ k: String = "", _ f: (inout Fill) -> Void) { let dark = icon.worn == .dark; edit(k.isEmpty ? "" : "back" + k) { i in var v = dark ? i.dark ?? IconRender.night : i.back; f(&v); if dark { i.dark = v } else { i.back = v } } }

    // ---------- layers ----------
    static func title(_ kind: String, _ c: String) -> String {
        switch kind {
        case "symbol": return c == "claude" ? "Claude" : c.split(separator: ".").first.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "Symbol"
        case "shape": return IconArt.shapes.first { $0.0 == c }?.1 ?? "Shape"
        case "text": return "Text"
        case "emoji": return "Emoji"
        default: return ((c as NSString).lastPathComponent as NSString).deletingPathExtension
        }
    }
    func add(_ kind: String, _ content: String, name: String? = nil, scale: Double = 1) {
        let plain = kind == "symbol" || kind == "text" || kind == "shape", bright = !icon.glass && IconRender.luma(back) > 0.8
        var l = IconLayer(kind, content, name ?? IconDesk.title(kind, content), plain ? Fill("color", bright ? "#0a84ff" : "#ffffff") : Fill("own")); l.scale = scale
        var p = IconPart([l]); if plain { p.clear = 0.5 }         // Apple's standard for new layers
        edit { i in
            var at = 0
            switch sel { case .layer(let s): at = i.part(of: s) ?? 0; case .part(let s): at = i.parts.firstIndex { $0.id == s } ?? 0; case .back: at = 0 }
            i.parts.insert(p, at: at)
        }
        sel = .layer(l.id)
    }
    func addPicture() {
        let o = NSOpenPanel(); o.allowedContentTypes = [.image, .svg, .pdf]; o.prompt = "Add"
        o.begin { [weak self] r in if r == .OK, let u = o.url { self?.add(picture: u) } }
    }
    func add(picture u: URL) {
        guard let d = FileManager.default.contents(atPath: u.path), let n = Icons.keep(d, u.pathExtension.lowercased()) else { NSSound.beep(); return }
        let b = IconArt.box(IconLayer("picture", n, "")), s = 640 / max(1, max(b.width, b.height))
        add("picture", n, name: u.deletingPathExtension().lastPathComponent, scale: (s * 1000).rounded() / 1000)
    }
    func addApp() { Studio.chooseApp { [weak self] p, n in _ = Apps.shared.image(p); self?.add("app", p, name: n) } }
    func remove() {
        let was = sel; sel = .back
        edit { i in
            switch was {
            case .back: break
            case .part(let p): i.parts.removeAll { $0.id == p }
            case .layer(let l): if let p = i.part(of: l) { i.parts[p].layers.removeAll { $0.id == l }; if i.parts[p].layers.isEmpty { i.parts.remove(at: p) } }
            }
        }
    }
    func duplicate() {
        var new = Sel.back
        edit { i in
            switch sel {
            case .back: break
            case .part(let id): if let n = i.parts.firstIndex(where: { $0.id == id }) { var p = i.parts[n]; p.id = Icon.new(); p.name += " Copy"; p.x += 40; p.y += 40; for k in p.layers.indices { p.layers[k].id = Icon.new() }; i.parts.insert(p, at: n); new = .part(p.id) }
            case .layer(let id): if let n = i.part(of: id), let k = i.parts[n].layers.firstIndex(where: { $0.id == id }) {
                var l = i.parts[n].layers[k]; l.id = Icon.new(); l.name += " Copy"; l.x += 40; l.y += 40; new = .layer(l.id)
                if i.parts[n].folder { i.parts[n].layers.insert(l, at: k) } else { var p = i.parts[n]; p.id = Icon.new(); p.layers = [l]; i.parts.insert(p, at: n) } }
            }
        }
        if new != .back { sel = new }
    }
    /// a folder around the selected layer
    func group() {
        guard case .layer(let id) = sel, let n = icon.part(of: id), !icon.parts[n].folder else { return }
        let p = icon.parts[n].id
        edit { $0.parts[n].folder = true; $0.parts[n].name = "Group" }; sel = .part(p)
    }
    /// the layers of a folder on their own, each with its glass and where it was
    func ungroup(_ id: String) {
        guard let n = icon.parts.firstIndex(where: { $0.id == id }) else { return }
        let p = icon.parts[n], l = p.layers.map { IconDesk.loose($0, p) }
        edit { $0.parts.replaceSubrange(n...n, with: l) }
        sel = l.first.map { .layer($0.layers[0].id) } ?? .back
    }
    private static func loose(_ l: IconLayer, _ p: IconPart) -> IconPart {
        var o = p, l = l; o.id = Icon.new(); o.folder = false; o.name = ""
        l.x = p.x + l.x * p.scale; l.y = p.y + l.y * p.scale; l.scale *= p.scale; o.x = 0; o.y = 0; o.scale = 1; o.layers = [l]; return o
    }

    // ---------- the list ----------
    struct Line: Identifiable, Equatable { let id: String, sel: Sel, name: String, part: Int, layer: Int?, folder: Bool, inside: Bool, hidden: Bool }
    var lines: [Line] {
        icon.parts.enumerated().flatMap { n, p -> [Line] in
            let l = p.layers.enumerated().map { k, l in Line(id: l.id, sel: .layer(l.id), name: l.name.isEmpty ? IconDesk.title(l.kind, l.content) : l.name, part: n, layer: k, folder: false, inside: p.folder, hidden: l.hidden || p.hidden) }
            return p.folder ? [Line(id: p.id, sel: .part(p.id), name: p.name, part: n, layer: nil, folder: true, inside: false, hidden: p.hidden)] + (shut.contains(p.id) ? [] : l) : l
        }
    }
    func hide(_ l: Line) { if l.folder || !l.inside { change(part: icon.parts[l.part].id) { $0.hidden.toggle() } } else { change(layer: l.id) { $0.hidden.toggle() } } }
    /// drops a line into the gap before line g, or onto a folder. right: held to the right, so at the end of a folder it stays inside
    func move(_ line: Line, gap g: Int, onto: String? = nil, right: Bool = false) {
        let all = lines
        func before() -> String? { all.enumerated().first { $0.offset >= g && !$0.element.inside && icon.parts[$0.element.part].id != (line.inside ? "" : icon.parts[line.part].id) }.map { icon.parts[$0.element.part].id } }        // the part it lands in front of
        edit { i in
            let from = i.parts[line.part]
            if line.folder {
                let next = before(); i.parts.remove(at: line.part)
                i.parts.insert(from, at: next.flatMap { n in i.parts.firstIndex { $0.id == n } } ?? i.parts.count); return
            }
            guard let k = line.layer else { return }
            var into: (String, String?)?                      // folder, and the layer it lands in front of
            if let onto { into = (onto, icon.parts.first { $0.id == onto }?.layers.first?.id) }
            else if g < all.count, all[g].inside { into = (icon.parts[all[g].part].id, all[g].id) }
            else if right, g > 0, all[g - 1].inside || all[g - 1].folder { into = (icon.parts[all[g - 1].part].id, nil) }
            if let into, into.1 == line.id { return }
            let next = before(), alone = IconDesk.loose(from.layers[k], from)
            i.parts[line.part].layers.remove(at: k)
            if i.parts[line.part].layers.isEmpty, into?.0 != from.id { i.parts.remove(at: line.part) }
            if let into, let f = i.parts.firstIndex(where: { $0.id == into.0 }) {
                var l = alone.layers[0], p = i.parts[f]; l.x = (l.x - p.x) / p.scale; l.y = (l.y - p.y) / p.scale; l.scale /= p.scale
                p.layers.insert(l, at: into.1.flatMap { n in p.layers.firstIndex { $0.id == n } } ?? p.layers.count); i.parts[f] = p
            } else { i.parts.insert(line.inside ? alone : from, at: next.flatMap { n in i.parts.firstIndex { $0.id == n } } ?? i.parts.count) }
        }
        sel = line.sel
    }

    // ---------- on the picture ----------
    /// where the selected thing is on the canvas of 1024, y down
    var box: CGRect? {
        switch sel {
        case .back: return nil
        case .layer(let l): return layer(l).map { IconRender.rect($0.1, $0.0) }
        case .part(let p): return part(p).flatMap { p in let r = p.layers.filter { !$0.hidden }.reduce(CGRect.null) { $0.union(IconRender.rect($1, p)) }; return r.isNull ? nil : r }
        }
    }
    /// the front layer at a point; a layer in a selected folder means the folder
    func hit(_ q: CGPoint) -> Sel? {
        for p in icon.parts where !p.hidden { for l in p.layers where !l.hidden {
            let r = IconRender.rect(l, p); guard r.insetBy(dx: -12, dy: -12).contains(q), let im = IconArt.piece(l, 256)?.image else { continue }
            let g = Glass.context(1, 1), s = CGSize(width: CGFloat(im.width) / r.width, height: CGFloat(im.height) / r.height), n: CGFloat = 24          // a small square around the point, squeezed into one pixel
            g.clear(CGRect(x: 0, y: 0, width: 1, height: 1)); g.scaleBy(x: 1 / n, y: 1 / n)
            g.draw(im, in: CGRect(x: -(q.x - r.minX) + n / 2, y: -(r.maxY - q.y) + n / 2, width: CGFloat(im.width) / s.width, height: CGFloat(im.height) / s.height))
            if g.data!.load(fromByteOffset: 3, as: UInt8.self) > 20 { return sel == .part(p.id) ? sel : .layer(l.id) }
        } }
        return nil
    }
    private var held: (box: CGRect, x: Double, y: Double, scale: Double, inner: Double)?
    @Published private(set) var guides = (x: false, y: false)        // it is in the middle
    func grab() {
        guard let b = box else { return }
        pause()
        switch sel {
        case .layer(let l): if let (p, l) = layer(l) { held = (b, l.x, l.y, l.scale, p.scale) }
        case .part(let p): if let p = part(p) { held = (b, p.x, p.y, p.scale, 1) }
        case .back: break
        }
    }
    func drag(_ d: CGSize) {
        guard let h = held else { return }
        var dx = d.width, dy = d.height, at = (x: false, y: false)
        if !Dial.exact {
            if abs(h.box.midX + dx - 512) < 12 { dx = 512 - h.box.midX; at.x = true }
            if abs(h.box.midY + dy - 512) < 12 { dy = 512 - h.box.midY; at.y = true }
        }
        if at.x && !guides.x || at.y && !guides.y { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        guides = at; place(((h.x + dx / h.inner) * 10).rounded() / 10, ((h.y + dy / h.inner) * 10).rounded() / 10)
    }
    private func place(_ x: Double, _ y: Double) {
        switch sel { case .layer(let l): change(layer: l, "place") { $0.x = x; $0.y = y }; case .part(let p): change(part: p, "place") { $0.x = x; $0.y = y }; case .back: break }
    }
    /// k: how much bigger than when it was grabbed
    func resize(_ k: Double) {
        guard let h = held else { return }
        let s = (max(0.05, min(6, h.scale * k)) * 1000).rounded() / 1000
        switch sel { case .layer(let l): change(layer: l, "size") { $0.scale = s }; case .part(let p): change(part: p, "size") { $0.scale = s }; case .back: break }
    }
    func release() { held = nil; guides = (false, false); pause() }
    func nudge(_ dx: Double, _ dy: Double) {
        switch sel { case .layer(let l): change(layer: l, "nudge") { $0.x += dx; $0.y += dy }; case .part(let p): change(part: p, "nudge") { $0.x += dx; $0.y += dy }; case .back: break }
    }
    /// keys that belong to the picture while you don't type somewhere
    func key(_ code: UInt16, _ m: NSEvent.ModifierFlags) -> Bool {
        let step = m.contains(.shift) ? 40.0 : 4
        switch code {
        case 123: nudge(-step, 0); case 124: nudge(step, 0); case 125: nudge(0, step); case 126: nudge(0, -step)
        case 51, 117: if sel == .back { return false }; remove()
        case 2 where m.contains(.command): duplicate()
        case 53: sel = .back
        default: return false
        }
        return true
    }
}

// ---------- opening, closing, files ----------
extension Studio {
    /// icon nil: a new one. slot: the button that gets it
    func openIcon(_ i: Icon?, slot: Int? = nil) {
        closeIcon(keep: false); trying = false; drag = nil
        var icon = i ?? Icon()
        if i == nil {
            let names = Set(Icons.shared.all.map(\.name)); var n = 1; while names.contains("My Icon \(n)") { n += 1 }
            icon.name = "My Icon \(n)"; var p = IconPart([IconLayer("symbol", "star.fill", "Star")]); p.clear = 0.5; icon.parts = [p]
        }
        let d = IconDesk(icon, fresh: i == nil, slot: slot, page: page.id)
        d.first = { [weak self, weak d] in if let self, let d { self.wear(d) } }
        desk = d
    }
    /// keep: also a new one nobody changed
    func closeIcon(keep: Bool) {
        guard let d = desk else { return }
        d.flush()
        if keep, d.fresh, !d.touched { d.keep() } else if keep { wear(d) }
        desk = nil
    }
    /// its button gets it
    private func wear(_ d: IconDesk) {
        guard let s = d.slot else { return }
        store.edit { l in
            guard let p = l.pages.firstIndex(where: { $0.id == d.page }), var k = l.pages[p].own(s), !Kind.of(k).tall else { return }
            k.icon = Icons.mark + d.icon.id; k.original = nil; if k.labelAt == "middle" { k.labelAt = nil }; l.pages[p].slots[s] = k
        }
    }
    func deleteIcon(_ i: Icon) {
        let used = store.layout.pages.flatMap(\.slots).filter { $0.flatMap(Icons.worn) == i.id }.count
        if FAKE == nil {
            let a = NSAlert(); a.messageText = "Delete “\(i.name)”?"; a.informativeText = used == 0 ? "It goes to the Trash." : "It goes to the Trash. \(used == 1 ? "One button uses" : "\(used) buttons use") it and will show the standard icon again."
            a.addButton(withTitle: "Delete"); a.addButton(withTitle: "Cancel"); guard a.runModal() == .alertFirstButtonReturn else { return }
        }
        if desk?.icon.id == i.id { desk = nil }
        Icons.shared.remove(i.id)
    }
    func importIcon() {
        let o = NSOpenPanel(); o.canChooseDirectories = true; o.canChooseFiles = true; o.treatsFilePackagesAsDirectories = false; o.prompt = "Import"; o.message = "Choose a .icon file from Apple’s Icon Composer"
        if let t = UTType(filenameExtension: "icon") { o.allowedContentTypes = [t, .folder] }
        o.begin { [weak self] r in if r == .OK, let u = o.url { self?.importIcon(u) } }
    }
    func importIcon(_ u: URL) {
        do {
            let i = try IconFile.read(u); Icons.shared.save(i)
            openIcon(i, slot: desk?.slot)
        } catch { log("icon import: \(IconFile.why(error))"); if FAKE == nil { say("This icon can’t be opened", (error as? IconFile.Failed)?.text ?? error.localizedDescription) } }
    }
    func exportIcon(picture: Bool) {
        guard let d = desk else { return }
        let o = NSSavePanel(); o.nameFieldStringValue = d.icon.name + (picture ? ".png" : ".icon"); o.prompt = "Export"
        if picture { o.allowedContentTypes = [.png] }
        o.begin { [weak self] r in if r == .OK, let u = o.url { self?.exportIcon(u, picture: picture) } }
    }
    func exportIcon(_ u: URL, picture: Bool) {
        guard let d = desk else { return }
        if picture { if let im = IconRender.shared.framed(d.icon, 1024) { Glass.save(im, u.path) }; return }
        do { try IconFile.write(d.icon, u.pathExtension == "icon" ? u : u.appendingPathExtension("icon")) } catch { log("icon export: \(IconFile.why(error))"); if FAKE == nil { say("The icon could not be exported", (error as? IconFile.Failed)?.text ?? error.localizedDescription) } }
    }
}
