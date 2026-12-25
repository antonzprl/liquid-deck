// Icon packs made for Elgato's app (.sdIconPack folders, or .streamDeckIconPack files, a ZIP of one). The ones in Elgato's folder are only read,
// the ones you add lie in icon-packs/. A chosen icon goes through Pictures like your own picture, so a button never needs its pack again.
import AppKit
import Compression
import SwiftUI

struct PackIcon: Identifiable {
    let id: String, name: String, words: [String]             // id: its file; words: its name and tags, ready to compare
}
struct Pack: Identifiable {
    let dir: String, name: String, author: String, icon: String?, terms: String?, mine: Bool, locked: Bool, icons: [PackIcon]          // terms: the file with its license
    var id: String { dir }
    func find(_ q: String) -> [PackIcon] {
        let t = Pack.plain(q).split(separator: " ").map(String.init)
        return t.isEmpty ? icons : icons.filter { i in t.allSatisfy { w in i.words[0].contains(w) || i.words.contains { $0.hasPrefix(w) } } }
    }
    static func plain(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }

    // ---------- reading ----------
    static let ends: Set = ["svg", "png", "jpg", "jpeg", "gif", "webp"]          // what Elgato allows in a pack
    static let most = 20 << 20, count = 10_000                // bytes of a file, icons of a pack
    /// a file inside the pack and nowhere else, whatever its list says; links are followed first
    private static func file(_ rel: String, _ root: String, _ ends: Set<String>) -> String? {
        let u = URL(fileURLWithPath: root + "/" + rel).resolvingSymlinksInPath()
        guard u.path.hasPrefix(root + "/"), ends.contains(u.pathExtension.lowercased()), let v = try? u.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]), v.isRegularFile == true, (v.fileSize ?? 0) <= most else { return nil }
        return u.path
    }
    static func sealed(_ p: String) -> Bool { (FileHandle(forReadingAtPath: p)?.readData(ofLength: 6)).map { $0 == Data("ELGATO".utf8) } ?? false }
    /// lists that people write by hand: with a mark at the start, comments or a comma too many
    private static func json(_ p: String) -> Any? {
        guard var d = FileManager.default.contents(atPath: p) else { return nil }
        if d.starts(with: [0xEF, 0xBB, 0xBF]) { d = Data(d.dropFirst(3)) }
        return try? JSONSerialization.jsonObject(with: d, options: .json5Allowed)
    }
    private static func line(_ v: Any?) -> String { String(((v as? String) ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(80)) }
    /// a pack that can't be read, or that only Elgato's app can open, is only named: from its folder, com.example.flowers -> flowers
    static func read(_ dir: String, mine: Bool) -> Pack {
        let root = URL(fileURLWithPath: dir).resolvingSymlinksInPath().path, folder = ((dir as NSString).lastPathComponent as NSString).deletingPathExtension
        func shut(_ n: String?) -> Pack { Pack(dir: dir, name: n ?? folder.components(separatedBy: ".").last ?? folder, author: "", icon: nil, terms: nil, mine: mine, locked: true, icons: []) }
        guard let list = file("manifest.json", root, ["json"]), !sealed(list), let m = json(list) as? [String: Any] else { return shut(nil) }
        let name = line(m["Name"]).isEmpty ? folder : line(m["Name"])
        guard let known = file("icons.json", root, ["json"]), !sealed(known), let l = json(known) as? [[String: Any]] else { return shut(name) }
        var icons: [PackIcon] = [], seen = Set<String>()
        for i in l.prefix(count) {
            guard let p = i["path"] as? String, !p.isEmpty, let f = file("icons/" + p, root, ends) ?? file(p, root, ends), seen.insert(f).inserted else { continue }
            let n = line(i["name"]).isEmpty ? ((p as NSString).lastPathComponent as NSString).deletingPathExtension : line(i["name"])
            let tags = i["tags"] as? [String] ?? (i["tags"] as? String).map { $0.components(separatedBy: ",") } ?? []
            icons.append(PackIcon(id: f, name: n, words: [plain(n)] + tags.prefix(60).map { plain($0.trimmingCharacters(in: .whitespaces)) }.filter { !$0.isEmpty }))
        }
        if let f = icons.first, sealed(f.id) { return shut(name) }
        return Pack(dir: dir, name: name, author: line(m["Author"]), icon: (m["Icon"] as? String).flatMap { file($0, root, ends) }, terms: ((m["License"] ?? m["Licence"]) as? String).flatMap { file($0, root, ["txt", "md"]) },
                    mine: mine, locked: false, icons: icons)          // Elgato's own text spells it both ways
    }
    var license: String? { terms.flatMap { FileManager.default.contents(atPath: $0) }.map { String(decoding: $0.prefix(40_000), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 } }
}

final class Packs: ObservableObject {
    static let shared = Packs()
    static var dir: String { BASE + "/icon-packs" }
    /// a test never looks into the real one
    static var elgato: String? { FAKE == nil ? ElgatoImport.elgatoFolder + "/IconPacks" : ENV["NEO_ICON_PACKS"] }
    @Published private(set) var all: [Pack] = []
    @Published var tab = ""                                   // the pack that is open in the picker, "" = symbols
    @Published var fresh = false                              // one was just added: the picker opens with it
    @Published private(set) var used: [String: String] = [:]  // icon of a pack -> our copy, to mark the one a button wears
    private let q = DispatchQueue(label: "packs", qos: .userInitiated)

    // ---------- which there are ----------
    private static func same(_ p: Pack) -> String { [(p.dir as NSString).lastPathComponent.lowercased(), p.name, p.author].joined(separator: "\n") }
    private static func list() -> [Pack] {
        func at(_ d: String?, mine: Bool) -> [Pack] {
            guard let d else { return [] }
            return ((try? FileManager.default.contentsOfDirectory(atPath: d)) ?? []).filter { $0.lowercased().hasSuffix(".sdiconpack") }.map { Pack.read(d + "/" + $0, mine: mine) }
        }
        let own = at(dir, mine: true), ids = Set(own.map(same))
        return (own + at(elgato, mine: false).filter { !ids.contains(same($0)) }).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    /// looks again: Elgato's app may have added one since
    func load(_ then: @escaping () -> Void = {}) {
        q.async { let l = Packs.list(); DispatchQueue.main.async { self.all = l; if !l.contains(where: { $0.id == self.tab }) { self.tab = "" }; then() } }
    }
    /// what a profile of Elgato's app means with …/NAME.sdIconPack/icons/x.png
    static func file(_ ref: String) -> String? {
        let w = ref.components(separatedBy: "/"); guard let i = w.lastIndex(where: { $0.lowercased().hasSuffix(".sdiconpack") }), i < w.count - 1, !w[i].hasPrefix(".") else { return nil }
        for d in [dir, elgato].compactMap({ $0 }) { if let f = Pictures.file(w[(i + 1)...].joined(separator: "/"), in: d + "/" + w[i]), fits(f) { return f } }
        return nil
    }

    // ---------- pictures ----------
    /// a small file can hold a gigantic picture
    static func fits(_ p: String) -> Bool {
        if p.lowercased().hasSuffix(".svg") {
            if let k = drawable.object(forKey: p as NSString) { return k.boolValue }
            let ok = SVGSize.fits(p); drawable.setObject(NSNumber(value: ok), forKey: p as NSString); return ok
        }
        guard let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: p) as CFURL, nil), let v = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any],
              let w = v[kCGImagePropertyPixelWidth] as? Int, let h = v[kCGImagePropertyPixelHeight] as? Int else { return false }
        return w > 0 && h > 0 && w <= 8192 && h <= 8192
    }
    private static let drawable = NSCache<NSString, NSNumber>()
    private static let small: NSCache<NSString, CGImage> = { let c = NSCache<NSString, CGImage>(); c.totalCostLimit = 64 << 20; return c }()
    static func ready(_ p: String) -> CGImage? { small.object(forKey: p as NSString) }
    /// what the picker shows: drawn once, when the icon comes into view
    static func thumb(_ p: String) -> CGImage? {
        if let i = ready(p) { return i }
        guard fits(p) else { return nil }
        let n = 120, im: CGImage?
        if p.lowercased().hasSuffix(".svg") {
            guard let i = NSImage(contentsOfFile: p), i.size.width > 0, i.size.height > 0 else { return nil }
            let k = Double(n) / max(i.size.width, i.size.height), w = i.size.width * k, h = i.size.height * k, c = Glass.context(n, n)
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
            i.draw(in: NSRect(x: (Double(n) - w) / 2, y: (Double(n) - h) / 2, width: w, height: h)); NSGraphicsContext.restoreGraphicsState()
            im = c.makeImage()
        } else {
            im = CGImageSourceCreateWithURL(URL(fileURLWithPath: p) as CFURL, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: n, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) }
        }
        if let im { small.setObject(im, forKey: p as NSString, cost: im.width * im.height * 4) }
        return im
    }
    /// a copy for a button, like of your own picture
    func copy(_ p: String, _ then: @escaping (String?) -> Void) {
        q.async { let c = Packs.fits(p) ? Pictures.add(URL(fileURLWithPath: p)) : nil; DispatchQueue.main.async { if let c { self.used[p] = c }; then(c) } }
    }

    // ---------- adding and removing ----------
    enum Added { case pack(String, String, Int), locked, broken, large }          // its folder, name and icons
    func add(_ u: URL, _ then: @escaping (Added) -> Void) {
        q.async {
            let r = Packs.unpack(u)
            // never its name: a log can become a public report
            switch r { case .pack(_, _, let n): log("icon pack: added, \(n) icons"); case .locked: log("icon pack: locked"); case .broken: log("icon pack: not readable"); case .large: log("icon pack: too large") }
            Packs.small.removeAllObjects(); Packs.drawable.removeAllObjects(); let l = Packs.list()
            DispatchQueue.main.async { self.used = [:]; self.all = l; if case .pack(let id, _, _) = r { self.tab = id }; then(r) }
        }
    }
    func remove(_ p: Pack) {
        guard p.mine, p.dir.hasPrefix(Packs.dir + "/") else { return }          // never one of Elgato's
        Packs.trash(p.dir); Packs.small.removeAllObjects(); Packs.drawable.removeAllObjects(); used = [:]; if tab == p.id { tab = "" }
        log("icon pack: removed"); load()
    }
    private static func trash(_ p: String) {
        let u = URL(fileURLWithPath: p)
        do { if FAKE != nil { try FileManager.default.removeItem(at: u) } else { try FileManager.default.trashItem(at: u, resultingItemURL: nil) } } catch { log("icon pack: error \((error as NSError).code)") }
    }

    /// one file of a pack that is being added
    private struct Part { let name: String, size: Int, link: Bool, read: () -> Data? }
    private static let whole = 300 << 20, files = 40_000
    private static func unpack(_ u: URL) -> Added {
        let fm = FileManager.default; var d: ObjCBool = false
        guard fm.fileExists(atPath: u.path, isDirectory: &d) else { return .broken }
        var l: [Part] = [], own = u.deletingPathExtension().lastPathComponent
        if d.boolValue {
            let top = u.resolvingSymlinksInPath().path
            guard let e = fm.enumerator(at: URL(fileURLWithPath: top), includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]) else { return .broken }
            var n = 0
            for case let f as URL in e {
                n += 1; if n > files { return .large }
                guard let v = try? f.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]), v.isRegularFile == true || v.isSymbolicLink == true, let r = f.path.range(of: top + "/", options: .anchored) else { continue }
                l.append(Part(name: String(f.path[r.upperBound...]), size: v.fileSize ?? 0, link: v.isSymbolicLink == true) { fm.contents(atPath: f.path) })
            }
        } else {
            if Pack.sealed(u.path) { return .locked }
            guard let v = try? u.resourceValues(forKeys: [.fileSizeKey]), (v.fileSize ?? 0) <= whole else { return .large }
            guard let raw = try? Data(contentsOf: u, options: .mappedIfSafe), let z = Zip(raw, most: files) else { return .broken }
            l = z.entries.map { e in Part(name: e.name, size: e.size, link: e.link) { z.read(e) } }
        }
        // the pack is where the uppermost manifest is
        func parts(_ s: String) -> [String] { s.components(separatedBy: "/") }
        guard let at = l.map(\.name).filter({ parts($0).last == "manifest.json" && !$0.hasPrefix("__MACOSX") }).min(by: { (parts($0).count, $0) < (parts($1).count, $1) }) else { return .broken }
        let root = String(at.dropLast("manifest.json".count)); if let f = parts(root).dropLast().last { own = (f as NSString).deletingPathExtension }
        guard own != "..", !parts(root).contains("..") else { return .broken }
        let tmp = fm.temporaryDirectory.appendingPathComponent("icon-pack-" + UUID().uuidString).path; defer { try? fm.removeItem(atPath: tmp) }
        var sum = 0
        for p in l where p.name.hasPrefix(root) {
            let rel = String(p.name.dropFirst(root.count)), w = parts(rel)
            if rel.isEmpty || rel.hasSuffix("/") { continue }          // a folder
            // a real pack has nothing like that: don't take any of it
            guard !p.link, !w.contains(""), !w.contains(".."), !w.contains("."), !rel.contains("\\"), !rel.contains("\0"), w.count <= 8 else { return .broken }
            // the pictures for Elgato's shop, hidden files and everything that is no part of a pack stay out
            guard w[0].lowercased() != "previews", !w.contains(where: { $0.hasPrefix(".") }), Pack.ends.union(["json", "txt", "md"]).contains((rel as NSString).pathExtension.lowercased()) else { continue }
            sum += p.size; guard p.size <= Pack.most, sum <= whole else { return .large }
            guard let data = p.read(), data.count <= Pack.most else { return .broken }
            if ["manifest.json", "icons.json"].contains(rel), data.starts(with: Data("ELGATO".utf8)) { return .locked }
            let out = tmp + "/" + rel
            do { try fm.createDirectory(atPath: (out as NSString).deletingLastPathComponent, withIntermediateDirectories: true); try data.write(to: URL(fileURLWithPath: out)) } catch { return .broken }
        }
        let p = Pack.read(tmp, mine: true)
        if p.locked { return p.icons.isEmpty && fm.fileExists(atPath: tmp + "/icons.json") && sealedIcon(tmp) ? .locked : .broken }
        guard !p.icons.isEmpty else { return .broken }
        var safe = String(own.map { "/:\\".contains($0) || $0.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) } ? "-" : $0 }).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        while safe.utf8.count > 200 { safe.removeLast() }
        if safe.isEmpty { safe = "pack" }
        // the same pack replaces its older version. Another one that only has the same folder name gets a number
        func place(_ n: Int) -> String { dir + "/" + safe + (n == 1 ? "" : " \(n)") + ".sdIconPack" }
        func older(_ d: String) -> Bool { let o = Pack.read(d, mine: true); return !o.locked && o.name == p.name && o.author == p.author }
        guard let to = (1...999).lazy.map(place).first(where: { !fm.fileExists(atPath: $0) || older($0) }) else { return .broken }
        do {
            try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
            if fm.fileExists(atPath: to) { trash(to) }          // an older version
            try fm.moveItem(atPath: tmp, toPath: to)
        } catch { log("icon pack: error \((error as NSError).code)"); return .broken }
        return .pack(to, p.name, p.icons.count)
    }
    private static func sealedIcon(_ d: String) -> Bool {
        guard let e = FileManager.default.enumerator(atPath: d + "/icons") else { return false }
        for case let f as String in e where Pack.ends.contains((f as NSString).pathExtension.lowercased()) { return Pack.sealed(d + "/icons/" + f) }
        return false
    }
}

/// An SVG can use a part of itself many times, and that part another one: a file of 2 KB can take minutes to draw. Counts what would be drawn before anything is
private final class SVGSize: NSObject, XMLParserDelegate {
    private struct Part { var id: String?, many = 1, uses: [String] = [] }
    private var open: [Part] = [], known: [String: Part] = [:], all: Part?, sum: [String: Int] = [:], busy = Set<String>()
    private static let most = 20_000, bytes = 2 << 20
    static func fits(_ p: String) -> Bool {
        guard let v = try? URL(fileURLWithPath: p).resourceValues(forKeys: [.fileSizeKey]), (v.fileSize ?? 0) <= bytes, let d = FileManager.default.contents(atPath: p) else { return false }
        // Illustrator writes short entities for its addresses. One that contains others, or a long one, can grow the same way
        let s = String(decoding: d, as: UTF8.self)
        for e in s.components(separatedBy: "<!ENTITY").dropFirst() { let t = e.prefix(301); guard let end = t.firstIndex(of: ">"), !t[..<end].contains("&") else { return false } }
        let x = XMLParser(data: d), me = SVGSize(); x.shouldResolveExternalEntities = false; x.delegate = me
        guard x.parse(), let a = me.all else { return false }
        return me.count(a) <= most
    }
    func parser(_: XMLParser, didStartElement _: String, namespaceURI _: String?, qualifiedName _: String?, attributes a: [String: String]) {
        var p = Part(id: a["id"])
        for (k, v) in a {
            if k == "href" || k.hasSuffix(":href") { if v.hasPrefix("#") { p.uses.append(String(v.dropFirst())) } }
            else if v.contains("url(") { for u in v.components(separatedBy: "url(").dropFirst() { if let e = u.firstIndex(of: ")") { let n = u[..<e].trimmingCharacters(in: CharacterSet(charactersIn: "'\" ")); if n.hasPrefix("#") { p.uses.append(String(n.dropFirst())) } } } }
        }
        open.append(p)
    }
    func parser(_: XMLParser, didEndElement _: String, namespaceURI _: String?, qualifiedName _: String?) {
        guard let p = open.popLast() else { return }
        if let i = p.id { known[i] = p }
        if open.isEmpty { all = p } else { open[open.count - 1].many += p.many; open[open.count - 1].uses += p.uses }
    }
    private func count(_ p: Part) -> Int {
        var n = p.many
        for u in p.uses { n += size(u); if n > SVGSize.most { return SVGSize.most + 1 } }
        return n
    }
    private func size(_ id: String) -> Int {
        if let s = sum[id] { return s }
        guard let p = known[id] else { return 0 }
        guard busy.insert(id).inserted else { return SVGSize.most + 1 }          // it contains itself
        let n = count(p); busy.remove(id); sum[id] = n; return n
    }
}

/// reads a ZIP itself, so nothing is written that wasn't looked at: ditto makes links and unpacks any size
struct Zip {
    struct Entry { let name: String, at: Int, packed: Int, size: Int, method: Int, link: Bool }
    let d: Data, entries: [Entry]
    private static func n(_ d: Data, _ at: Int, _ len: Int) -> Int? {
        guard at >= 0, at + len <= d.count else { return nil }
        return (0..<len).reduce(0) { $0 | Int(d[d.startIndex + at + $1]) << (8 * $1) }
    }
    init?(_ d: Data, most: Int) {
        // the list is at the end, behind it at most a comment
        guard d.count >= 22, let end = stride(from: d.count - 22, through: max(0, d.count - 22 - 65535), by: -1).first(where: { Zip.n(d, $0, 4) == 0x06054b50 }),
              let many = Zip.n(d, end + 10, 2), many <= most, var p = Zip.n(d, end + 16, 4) else { return nil }
        var l: [Entry] = []
        for _ in 0..<many {
            guard Zip.n(d, p, 4) == 0x02014b50, let flags = Zip.n(d, p + 8, 2), let method = Zip.n(d, p + 10, 2), let packed = Zip.n(d, p + 20, 4), let size = Zip.n(d, p + 24, 4),
                  let a = Zip.n(d, p + 28, 2), let b = Zip.n(d, p + 30, 2), let c = Zip.n(d, p + 32, 2), let mode = Zip.n(d, p + 38, 4), let at = Zip.n(d, p + 42, 4), p + 46 + a <= d.count,
                  flags & 1 == 0 else { return nil }          // with a password
            let from = d.startIndex + p + 46
            l.append(Entry(name: String(decoding: d[from..<from + a], as: UTF8.self), at: at, packed: packed, size: size, method: method, link: (mode >> 16) & 0xF000 == 0xA000))
            p += 46 + a + b + c
        }
        self.d = d; entries = l
    }
    /// never more than the list says; nil if it is not exactly that
    func read(_ e: Entry) -> Data? {
        guard Zip.n(d, e.at, 4) == 0x04034b50, let a = Zip.n(d, e.at + 26, 2), let b = Zip.n(d, e.at + 28, 2), e.size <= Pack.most else { return nil }
        let from = e.at + 30 + a + b; guard from + e.packed <= d.count else { return nil }
        let raw = Data(d[(d.startIndex + from)..<(d.startIndex + from + e.packed)])
        if e.method == 0 { return raw.count == e.size ? raw : nil }
        guard e.method == 8 else { return nil }
        if e.size == 0 { return Data() }
        guard !raw.isEmpty else { return nil }
        var out = Data(count: e.size + 1)                 // room for one more: then the list lied
        let got = out.withUnsafeMutableBytes { o in raw.withUnsafeBytes { r in compression_decode_buffer(o.bindMemory(to: UInt8.self).baseAddress!, e.size + 1, r.bindMemory(to: UInt8.self).baseAddress!, r.count, nil, COMPRESSION_ZLIB) } }
        return got == e.size ? out.prefix(got) : nil
    }
}

// ---------- in the window ----------
extension Studio {
    /// starts where Elgato's app was, if it was ever installed
    func choosePack() {
        let o = NSOpenPanel(); o.canChooseDirectories = true; o.treatsFilePackagesAsDirectories = false; o.prompt = "Add"
        o.message = "Choose a .streamDeckIconPack file or an .sdIconPack folder"
        o.begin { [weak self] r in if r == .OK, let u = o.url { self?.addPack(u) } }
    }
    func addPack(_ u: URL) {
        Packs.shared.add(u) { [self] r in
            if FAKE != nil { switch r { case .pack(let id, _, let n): print("PACK added \((id as NSString).lastPathComponent) icons=\(n)"); default: print("PACK \(r)") } }
            switch r {
            case .pack(_, let name, let n):
                // the picker of the chosen button shows it, without one the message says where it is
                if !trying, desk == nil, let i = chosen, let k = page.own(i), !Kind.of(k).tall, !Kind.of(k).engine.hasPrefix("usage") { tab = 0; Packs.shared.fresh = true }
                else if FAKE == nil { say("Icon pack added", "“\(name)” has \(n) icon\(n == 1 ? "" : "s"). To use one, click a button, then All… next to Icon.") }
            case _ where FAKE != nil: break
            case .locked: say("This icon pack is locked to Elgato’s app", "It is encrypted so that only Elgato’s app can open it. Many icon packs are also published openly, for example on GitHub: those work in Liquid Deck.")
            case .large: say("This icon pack is too large", "Liquid Deck takes packs of up to 300 MB, with at most 20 MB for one icon.")
            case .broken: say("This is not an icon pack Liquid Deck can read", "Choose a .streamDeckIconPack file or an .sdIconPack folder.")
            }
        }
    }
    func removePack(_ p: Pack) {
        if FAKE == nil {
            let a = NSAlert(); a.messageText = "Remove “\(p.name)”?"; a.informativeText = "The icon pack goes to the Trash. Buttons that use one of its icons keep it."
            a.addButton(withTitle: "Remove"); a.addButton(withTitle: "Cancel")
            if a.runModal() != .alertFirstButtonReturn { return }
        }
        Packs.shared.remove(p)
    }
    func wear(_ icon: PackIcon, fill: Bool, on i: Int) {
        let id = page.id
        Packs.shared.copy(icon.id) { [self] c in
            guard let c, page.id == id, page.own(i) != nil else { NSSound.beep(); return }
            editKey(i) { $0.icon = c; $0.original = fill ? true : nil }
        }
    }
}
/// an icon pack can land anywhere in the window. Other things only on a key, so they are not taken here
struct PackDrop: DropDelegate {
    let s: Studio
    static func takes(_ u: URL) -> Bool { u.isFileURL && ["streamdeckiconpack", "sdiconpack"].contains(u.pathExtension.lowercased()) }
    private var dragged: [URL] { ((NSPasteboard(name: .drag).readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []).filter(Self.takes) }
    func validateDrop(info: DropInfo) -> Bool { s.welcome == nil && !dragged.isEmpty }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .copy) }
    func performDrop(info: DropInfo) -> Bool { let l = dragged; l.forEach(s.addPack); return !l.isEmpty }
}

/// symbols, and every pack there is
struct PackTabs: View {
    @ObservedObject var packs: Packs
    var body: some View {
        ScrollViewReader { r in
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    tab("", "Symbols") { Image(systemName: "star.fill").font(.system(size: 11, weight: .semibold)) }
                    ForEach(packs.all) { p in
                        tab(p.id, p.name) { if p.locked { Image(systemName: "lock.fill").font(.system(size: 11, weight: .semibold)) } else if let i = p.icon ?? p.icons.first?.id { PackPicture(file: i).frame(width: 18, height: 18).clipShape(.rect(cornerRadius: 5, style: .continuous)) } }
                    }
                }
            }.scrollIndicators(.never).onAppear { r.scrollTo(packs.tab) }.onChange(of: packs.tab) { _, t in withAnimation { r.scrollTo(t) } }
        }
    }
    private func tab<V: View>(_ id: String, _ name: String, @ViewBuilder _ icon: () -> V) -> some View {
        let on = packs.tab == id
        return Button { packs.tab = id } label: {
            HStack(spacing: 6) { icon(); Text(name).lineLimit(1).truncationMode(.tail).frame(maxWidth: 150).fixedSize() }.fontWeight(.medium).padding(.horizontal, 10).frame(height: 28)
                .background(on ? Color(hex: "#0a84ff") : .white.opacity(0.09), in: .capsule).contentShape(Capsule())
        }.buttonStyle(.plain).id(id).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
}
struct PackPicture: View {
    let file: String
    @State private var im: CGImage?
    var body: some View {
        ZStack { if let i = im ?? Packs.ready(file) { Image(decorative: i, scale: 1).resizable().interpolation(.high).aspectRatio(contentMode: .fit) } else { Color.clear } }
            .task(id: file) {
                im = Packs.ready(file); if im != nil { return }
                try? await Task.sleep(for: .milliseconds(30)); if Task.isCancelled { return }          // scrolled past
                let f = file, i = await Task.detached(priority: .userInitiated) { Packs.thumb(f) }.value
                if !Task.isCancelled { im = i }
            }
    }
}
struct PackCell: View {
    let icon: PackIcon, on: Bool, tap: () -> Void
    @State private var over = false
    var body: some View {
        let r = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Button(action: tap) {
            Color.clear.aspectRatio(1, contentMode: .fit).overlay { PackPicture(file: icon.id) }.background(.white.opacity(over ? 0.16 : 0.07)).clipShape(r)
                .overlay { if on { r.strokeBorder(Color(hex: "#0a84ff"), lineWidth: 3) } else if over { r.strokeBorder(.white.opacity(0.35), lineWidth: 1) } }.contentShape(r)
        }.buttonStyle(.plain).onHover { over = $0 }.help(icon.name).accessibilityLabel(icon.name).accessibilityAddTraits(on ? .isSelected : [])
    }
}
/// the icons of one pack, and who made them
struct PackView: View {
    @ObservedObject var s: Studio
    @ObservedObject var packs: Packs
    let pack: Pack, key: Key, slot: Int, q: String
    @State private var terms: String?
    @State private var fill = false
    private let blue = Color(hex: "#64b5ff")
    var body: some View {
        let l = pack.find(q)
        if pack.locked {
            VStack(spacing: 10) {
                Image(systemName: "lock.fill").font(.system(size: 30, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
                Text("Locked").font(.system(size: 15, weight: .semibold))
                Text("Only Elgato’s app can open this icon pack. It still works there.").foregroundStyle(.secondary).multilineTextAlignment(.center)
                if pack.mine { remove }
            }.buttonStyle(.plain).padding(40).frame(maxWidth: .infinity).frame(height: 376)          // as high as the others, or the panel jumps
        } else {
            HStack(spacing: 14) {
                Text("\(l.count) icon\(l.count == 1 ? "" : "s")" + (pack.author.isEmpty ? "" : " by \(pack.author)")).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 0)
                if pack.terms != nil { Button(terms == nil ? "License" : "Icons") { terms = terms == nil ? pack.license ?? "The license is empty." : nil }.foregroundStyle(blue).fixedSize() }
                if pack.mine { remove }
            }.buttonStyle(.plain).frame(height: 16)
            Group {
                if let t = terms { ScrollView { Text(t).font(.system(size: 12)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(12) }.background(.white.opacity(0.06), in: .rect(cornerRadius: 12, style: .continuous)) }
                else {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) { ForEach(l) { i in PackCell(icon: i, on: key.icon != nil && packs.used[i.id] == key.icon) { s.wear(i, fill: fill, on: slot) } } }
                        if l.isEmpty { nothing }
                    }.clipShape(.rect(cornerRadius: 14, style: .continuous))
                }
            }.frame(height: 274)
            HStack { HStack { Text("Fill the Key"); Text(fill ? "The whole picture" : "Its symbol on the glass").foregroundStyle(.secondary) }.accessibilityHidden(true); Spacer(minLength: 0)
                Toggle("", isOn: Binding(get: { fill }, set: { v in fill = v; if key.icon.map(Pictures.isOwn) == true { s.editKey(slot) { $0.original = v ? true : nil } } })).toggleStyle(.switch).labelsHidden().controlSize(.small).accessibilityLabel("Fill the Key with the Whole Picture")
            }.frame(height: 28).onAppear { fill = key.original == true }
        }
    }
    private var remove: some View { Button("Remove…") { s.removePack(pack) }.foregroundStyle(blue).fixedSize().help("Moves this icon pack to the Trash. Buttons keep their icons") }
    /// other packs may have it
    private var nothing: some View {
        let more = packs.all.filter { $0.id != pack.id && !$0.find(q).isEmpty }.prefix(3)
        return VStack(spacing: 10) {
            Text(pack.icons.isEmpty ? "This icon pack is empty" : "No icon found").foregroundStyle(.secondary)
            ForEach(Array(more)) { p in Button("\(p.find(q).count) in \(p.name)") { packs.tab = p.id }.buttonStyle(.plain).foregroundStyle(blue) }
        }.padding(30)
    }
}
