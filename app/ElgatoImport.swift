// Reads profiles of Elgato's Stream Deck app: an exported .streamDeckProfile, a backup, or an .sdProfile folder.
// Elgato's own actions become Liquid Deck's; actions of plugins stay plugin buttons. Folders become pages.
import AppKit

enum ElgatoImport {
    /// plugins: UUID -> name; dials: what was left out, a line per page
    struct Result { var pages: [Page] = [], notes: [String] = [], plugins: [String: String] = [:], dials: [String] = [] }
    static var elgatoFolder: String { NSHomeDirectory() + "/Library/Application Support/com.elgato.StreamDeck" }

    /// new pages get ids from `firstId` on; nil if there was no profile in it
    static func read(_ url: URL, firstId: Int) -> Result? {
        var tmp: URL?
        defer { if let tmp { try? FileManager.default.removeItem(at: tmp) } }
        var root = url
        if !isFolder(url.path) {                          // a ZIP
            let t = FileManager.default.temporaryDirectory.appendingPathComponent("elgato-" + UUID().uuidString)
            tmp = t
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto"); p.arguments = ["-x", "-k", url.path, t.path]
            p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return nil }
            p.waitUntilExit()
            guard p.terminationStatus == 0 else { return nil }
            root = t
        }
        let profiles = find(root)
        guard !profiles.isEmpty else { return nil }
        var r = Result(), id = firstId
        for p in profiles { profile(p, &r, &id) }
        return r.pages.isEmpty ? nil : r
    }
    /// every .sdProfile inside, or the folder itself
    private static func find(_ u: URL) -> [URL] {
        if u.pathExtension.lowercased() == "sdprofile" || (json(u.appendingPathComponent("manifest.json"))?["Pages"] != nil) { return [u] }
        guard let e = FileManager.default.enumerator(at: u, includingPropertiesForKeys: nil) else { return [] }
        var l: [URL] = []
        for case let f as URL in e where f.pathExtension.lowercased() == "sdprofile" && isFolder(f.path) { l.append(f); e.skipDescendants() }
        return l.sorted { $0.path < $1.path }
    }

    // ---------- one profile ----------
    private struct Raw { let uuid: String, dir: URL, actions: [String: [String: Any]], dials: [String] }
    private static func profile(_ u: URL, _ r: inout Result, _ id: inout Int) {
        let top = json(u.appendingPathComponent("manifest.json")) ?? [:]
        let name = (top["Name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? u.deletingPathExtension().lastPathComponent
        var raws: [Raw] = []
        let sub = u.appendingPathComponent("Profiles")
        for d in ((try? FileManager.default.contentsOfDirectory(at: sub, includingPropertiesForKeys: nil)) ?? []).sorted(by: { $0.path < $1.path }) where isFolder(d.path) {
            let base = d.lastPathComponent.replacingOccurrences(of: ".sdProfile", with: "", options: .caseInsensitive).lowercased()
            if let m = json(d.appendingPathComponent("manifest.json")) { raws.append(Raw(uuid: base, dir: d, actions: actions(m), dials: dials(m))) }
        }
        if raws.isEmpty, top["Actions"] != nil { raws = [Raw(uuid: "", dir: u, actions: actions(top), dials: dials(top))] }      // the oldest format: one page
        let listed = ((top["Pages"] as? [String: Any])?["Pages"] as? [String] ?? []).map { $0.lowercased() }
        // listed pages in their order, then folders
        raws.sort { a, b in
            let i = listed.firstIndex(of: a.uuid) ?? Int.max, j = listed.firstIndex(of: b.uuid) ?? Int.max
            return i != j ? i < j : a.uuid < b.uuid
        }
        var ids: [String: Int] = [:]
        for (n, w) in raws.enumerated() { ids[w.uuid] = id + n }
        let walls = ["std-violet", "std-dusk", "std-graphite", "std-dawn", "std-night"]
        var parent: [String: Int] = [:]                   // folder -> the page that opens it
        for w in raws { for a in w.actions.values where uuid(a) == "com.elgato.streamdeck.profile.openchild" { if let c = (a["Settings"] as? [String: Any])?["ProfileUUID"] as? String { parent[c.lowercased()] = ids[w.uuid] } } }
        let pagesBefore = r.pages.count
        for (n, w) in raws.enumerated() {
            var p = Page(id: id + n, name: "", wall: walls[(r.pages.count) % walls.count])
            let folder = !listed.isEmpty && !listed.contains(w.uuid)
            let mainCount = raws.filter { listed.isEmpty || listed.contains($0.uuid) }.count
            p.name = folder ? "\(name) Folder" : mainCount > 1 ? "\(name) \(n + 1)" : name
            var lost = 0
            for (pos, a) in w.actions {
                let c = pos.split(separator: ",").compactMap { Int($0) }
                guard c.count == 2 else { continue }
                guard c[0] < Board.now.cols, c[1] < Board.now.rows else { lost += 1; continue }
                let slot = c[1] * Board.now.cols + c[0]
                guard slot < p.slots.count else { lost += 1; continue }
                var ctx = Ctx(dir: w.dir, ids: ids, parent: parent[w.uuid], pageIds: raws.map { ids[$0.uuid]! }, r: r)
                if let k = key(a, &ctx) { p.slots[slot] = k }
                r = ctx.r
            }
            if folder, parent[w.uuid] != nil, !p.slots.contains(where: { $0?.press?.kind == "page" && $0?.press?.value == String(parent[w.uuid]!) }),
               let free = (0..<p.slots.count).last(where: { p.slots[$0] == nil }) {       // there must be a way back
                p.slots[free] = Key(kind: "folder", icon: "chevron.backward", label: "Back", press: Act(kind: "page", value: String(parent[w.uuid]!)))
            }
            if lost > 0 { r.notes.append("\(p.name): \(lost) button\(lost == 1 ? "" : "s") did not fit on the \(Board.now.name)") }
            if !w.dials.isEmpty { r.dials.append("\(p.name): " + w.dials.joined(separator: ", ")) }
            r.pages.append(p)
        }
        id += raws.count
        if r.pages.count == pagesBefore { r.notes.append("\(name): no pages found") }
    }
    /// the keys of a page, or its dials ("Encoder")
    private static func actions(_ m: [String: Any], of type: String = "Keypad") -> [String: [String: Any]] {
        if let cs = m["Controllers"] as? [[String: Any]] {
            for c in cs where (c["Type"] as? String ?? "Keypad") == type { if let a = c["Actions"] as? [String: [String: Any]] { return a } }
            return [:]
        }
        return type == "Keypad" ? m["Actions"] as? [String: [String: Any]] ?? [:] : [:]
    }
    /// the names of what a page's dials did, from left to right, with the plugin it came from
    private static func dials(_ m: [String: Any]) -> [String] {
        func at(_ pos: String) -> Int { pos.split(separator: ",").first.flatMap { Int($0) } ?? 0 }
        return actions(m, of: "Encoder").sorted { at($0.key) < at($1.key) }.map { _, a in
            let name = (a["Name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? a["UUID"] as? String ?? "Unknown"
            let plugin = (a["Plugin"] as? [String: Any])?["Name"] as? String ?? ""
            return plugin.isEmpty || plugin == name ? name : "\(name) (\(plugin))"
        }
    }

    // ---------- one button ----------
    private struct Ctx { let dir: URL, ids: [String: Int], parent: Int?, pageIds: [Int]; var r: Result }
    private static func uuid(_ a: [String: Any]) -> String { (a["UUID"] as? String ?? "").lowercased() }
    private static func key(_ a: [String: Any], _ c: inout Ctx) -> Key? {
        guard var k = what(a, &c) else { return nil }
        let states = a["States"] as? [[String: Any]] ?? []
        let st = states.indices.contains(a["State"] as? Int ?? 0) ? states[a["State"] as? Int ?? 0] : states.first ?? [:]
        if let t = (st["Title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty, st["ShowTitle"] as? Bool != false {
            k.label = String(t.replacingOccurrences(of: "\n", with: " ").prefix(24))
            if let al = st["TitleAlignment"] as? String, ["top", "middle"].contains(al) { k.labelAt = al }
            if let col = st["TitleColor"] as? String, col.count == 7, col.lowercased() != "#ffffff" { k.labelColor = col.lowercased() }
            if let s = st["FontSize"] as? Double, s >= 16 { k.labelSize = min(40, s * 1.4) }          // Elgato counts on a key half as big
        }
        if let im = st["Image"] as? String, !im.isEmpty {
            let pic = Pictures.file(im, in: c.dir.path) ?? Pictures.file(im, in: c.dir.deletingLastPathComponent().deletingLastPathComponent().path) ?? Packs.file(im)
            if let pic, let p = Pictures.add(URL(fileURLWithPath: pic)) { k.icon = p }
        }
        return k
    }
    /// what the button does; nil for what has no meaning here
    private static func what(_ a: [String: Any], _ c: inout Ctx) -> Key? {
        let s = a["Settings"] as? [String: Any] ?? [:], u = uuid(a)
        let plugin = ((a["Plugin"] as? [String: Any])?["UUID"] as? String) ?? ""
        if let act = act(a, &c) {
            switch act.kind {
            case "web": return Key(kind: "web", press: act)
            case "app": return Key(kind: "app", icon: Walls.icon(ofApp: act.value), press: act)
            case "hotkey": return Key(kind: "keys", press: act)
            case "page": return Key(kind: "folder", icon: u.hasSuffix("backtoparent") ? "chevron.backward" : nil, press: act)
            case "media": return Key(kind: act.value == "play" ? "play" : act.value == "next" ? "skip" : "blank",
                                     icon: ["prev": "backward.fill", "mute": "speaker.slash.fill", "up": "speaker.plus.fill", "down": "speaker.minus.fill"][act.value], press: act)
            case "text": return Key(kind: "blank", icon: "text.cursor", press: act)
            case "open": return Key(kind: "blank", icon: "doc.fill", press: act)
            case "sound": return Key(kind: "blank", icon: "speaker.wave.2.fill", press: act)
            case "logic": func n(_ i: Int) -> Act? { act.steps.flatMap { $0.indices.contains(i) && $0[i].kind != "none" ? $0[i] : nil } }
                let icon = n(0).flatMap { a in a.kind == "media" ? ["play": "playpause.fill", "next": "forward.fill", "prev": "backward.fill", "mute": "speaker.slash.fill", "up": "speaker.plus.fill", "down": "speaker.minus.fill"][a.value]
                    : ["web": "globe", "hotkey": "command", "text": "text.cursor", "open": "doc.fill", "sound": "speaker.wave.2.fill", "page": "folder.fill", "app": "app.fill"][a.kind] }
                return Key(kind: "blank", icon: icon, press: n(0) ?? Act(), hold: n(2), double: n(1))
            default: return Key(kind: "blank", icon: "square.stack.3d.down.right.fill", press: act)
            }
        }
        if u.hasPrefix("com.elgato.streamdeck.") && (plugin.isEmpty || plugin.hasPrefix("com.elgato.streamdeck.system") || plugin == "com.elgato.streamdeck") {
            c.r.notes.append("“\(a["Name"] as? String ?? u)” is part of Elgato’s app and was left out"); return nil
        }
        // a plugin's action: kept with its settings, it works once the plugin is installed
        let pid = plugin.isEmpty ? (u.components(separatedBy: ".").dropLast().joined(separator: ".")) : plugin
        c.r.plugins[pid] = ((a["Plugin"] as? [String: Any])?["Name"] as? String) ?? pid
        var o = ["plugin": pid, "action": a["UUID"] as? String ?? u, "name": a["Name"] as? String ?? "", "pluginName": c.r.plugins[pid] ?? pid]
        if !s.isEmpty, let d = try? JSONSerialization.data(withJSONObject: s), let t = String(data: d, encoding: .utf8) { o["settings"] = t }
        return Key(kind: "plugin", opts: o)
    }
    /// Elgato's own actions as Liquid Deck actions
    private static func act(_ a: [String: Any], _ c: inout Ctx) -> Act? {
        let s = a["Settings"] as? [String: Any] ?? [:]
        func str(_ k: String...) -> String { for n in k { if let v = s[n] as? String, !v.isEmpty { return v } }; return "" }
        func bool(_ k: String...) -> Bool { k.contains { s[$0] as? Bool == true } }
        switch uuid(a) {
        case "com.elgato.streamdeck.system.website": let v = str("path", "url", "URL"); return v.isEmpty ? nil : Act(kind: "web", value: v)
        case "com.elgato.streamdeck.system.open":
            var p = str("path", "Path").trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
            if p.hasPrefix("file://") { p = URL(string: p)?.path ?? p }
            if p.isEmpty { return nil }
            if p.hasSuffix(".app") { return Act(kind: "app", value: p, name: FileManager.default.displayName(atPath: p).replacingOccurrences(of: ".app", with: "")) }
            if p.contains("://") { return Act(kind: "web", value: p) }
            return Act(kind: "open", value: p, name: (p as NSString).lastPathComponent)
        case "com.elgato.streamdeck.system.hotkey", "com.elgato.streamdeck.system.hotkeyswitch":
            guard let h = (s["Hotkeys"] as? [[String: Any]])?.first(where: { hotkey($0) != nil }).flatMap(hotkey) else { return nil }
            return Act(kind: "hotkey", name: h.name, code: h.code, mods: h.mods)
        case "com.elgato.streamdeck.system.text":
            let t = str("pastedText", "text"); return t.isEmpty ? nil : Act(kind: "text", value: t, code: bool("isSendingEnter", "sendEnter") ? 36 : 0)
        case "com.elgato.streamdeck.system.multimedia":
            let m = ["play", "play", "prev", "next", "up", "down", "mute"], i = s["actionIdx"] as? Int ?? 0
            return Act(kind: "media", value: m.indices.contains(i) ? m[i] : "play")
        case "com.elgato.streamdeck.profile.openchild":
            guard let t = (s["ProfileUUID"] as? String)?.lowercased(), let id = c.ids[t] else { return nil }
            return Act(kind: "page", value: String(id))
        case "com.elgato.streamdeck.profile.backtoparent": return Act(kind: "page", value: c.parent.map(String.init) ?? "prev")
        case "com.elgato.streamdeck.page.next": return Act(kind: "page", value: "next")
        case "com.elgato.streamdeck.page.previous": return Act(kind: "page", value: "prev")
        case "com.elgato.streamdeck.page.goto":
            let i = s["PageIndex"] as? Int ?? 0; return Act(kind: "page", value: c.pageIds.indices.contains(i) ? String(c.pageIds[i]) : "next")
        case "com.elgato.streamdeck.profile.rotate": return Act(kind: "page", value: "next")
        case "com.elgato.streamdeck.soundboard.playaudio":
            let p = str("path"); return FileManager.default.fileExists(atPath: p) ? Act(kind: "sound", value: p, name: (p as NSString).lastPathComponent) : nil
        case "com.elgato.streamdeck.multiactions.delay": return Act(kind: "wait", value: String(Double(s["delay"] as? Int ?? 1000) / 1000))
        case "com.elgato.streamdeck.multiactions.routine", "com.elgato.streamdeck.multiactions.routine2", "com.elgato.streamdeck.multiactions.toggle":
            let groups = a["Actions"] as? [[String: Any]] ?? []
            let first = groups.first?["Actions"] as? [[String: Any]] ?? []
            // either steps in groups, or one group with the steps
            let flat = groups.count > 1 && uuid(a).hasSuffix("toggle") == false ? groups.flatMap { $0["Actions"] as? [[String: Any]] ?? [] } : first
            let steps = flat.compactMap { act($0, &c) }.filter { $0.kind != "steps" && $0.kind != "logic" }
            return steps.isEmpty ? nil : Act(kind: "steps", steps: steps)
        case "com.elgato.streamdeck.keys.logic":
            let g = (a["Actions"] as? [[String: Any]] ?? []).map { (($0["Actions"] as? [[String: Any]]) ?? []).compactMap { act($0, &c) }.first ?? Act() }
            guard g.contains(where: { $0.kind != "none" }) else { return nil }
            return Act(kind: "logic", steps: (0..<3).map { g.indices.contains($0) && g[$0].kind != "none" ? g[$0] : Act() })
        default: return nil
        }
    }

    // ---------- keys ----------
    /// Elgato writes Windows key numbers too; on the Mac NativeCode is the Mac's own number
    static func hotkey(_ h: [String: Any]) -> (name: String, code: Int, mods: UInt)? {
        let native = h["NativeCode"] as? Int ?? -1, vk = h["VKeyCode"] as? Int ?? -1
        if h["QTKeyCode"] as? Int == 33554431 || (native <= 0 && vk <= 0 && h["KeyModifiers"] as? Int ?? 0 == 0) { return nil }     // no key recorded
        let code = vk > 0 && native == vk ? (windows[vk] ?? -1) : native >= 0 ? native : windows[vk] ?? -1
        guard code >= 0, code < 128 else { return nil }
        let bits = h["KeyModifiers"] as? Int ?? 0
        var f = NSEvent.ModifierFlags()
        if h["KeyCmd"] as? Bool == true || bits & 8 != 0 { f.insert(.command) }
        if h["KeyOption"] as? Bool == true || bits & 1 != 0 { f.insert(.option) }
        if h["KeyCtrl"] as? Bool == true || bits & 2 != 0 { f.insert(.control) }
        if h["KeyShift"] as? Bool == true || bits & 4 != 0 { f.insert(.shift) }
        let name = (f.contains(.control) ? "⌃" : "") + (f.contains(.option) ? "⌥" : "") + (f.contains(.shift) ? "⇧" : "") + (f.contains(.command) ? "⌘" : "") + (names[code] ?? "#\(code)")
        return (name, code, f.rawValue)
    }
    static let windows: [Int: Int] = {
        var m: [Int: Int] = [:]
        let letters: [Character: Int] = ["A": 0, "S": 1, "D": 2, "F": 3, "H": 4, "G": 5, "Z": 6, "X": 7, "C": 8, "V": 9, "B": 11, "Q": 12, "W": 13, "E": 14, "R": 15, "Y": 16, "T": 17,
                                         "O": 31, "U": 32, "I": 34, "P": 35, "L": 37, "J": 38, "K": 40, "N": 45, "M": 46]
        for (c, v) in letters { m[Int(c.asciiValue!)] = v }
        for (d, v) in [29, 18, 19, 20, 21, 23, 22, 26, 28, 25].enumerated() { m[48 + d] = v }
        for (f, v) in [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111].enumerated() { m[112 + f] = v }
        for (w, v) in [(13, 36), (9, 48), (32, 49), (8, 51), (27, 53), (46, 117), (36, 115), (35, 119), (33, 116), (34, 121), (37, 123), (39, 124), (40, 125), (38, 126),
                       (186, 41), (187, 24), (188, 43), (189, 27), (190, 47), (191, 44), (192, 50), (219, 33), (220, 42), (221, 30), (222, 39)] { m[w] = v }
        return m
    }()
    static let names: [Int: String] = {
        var n: [Int: String] = [36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 117: "⌦", 123: "←", 124: "→", 125: "↓", 126: "↑", 115: "Home", 119: "End", 116: "Page Up", 121: "Page Down",
                                41: ";", 24: "=", 43: ",", 27: "-", 47: ".", 44: "/", 50: "`", 33: "[", 42: "\\", 30: "]", 39: "'"]
        for (w, v) in windows where (65...90).contains(w) || (48...57).contains(w) { n[v] = String(UnicodeScalar(UInt8(w))) }
        for (f, v) in [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111].enumerated() { n[v] = "F\(f + 1)" }
        return n
    }()

    private static func json(_ u: URL) -> [String: Any]? { (try? Data(contentsOf: u)).flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any] }
    private static func isFolder(_ p: String) -> Bool { var d: ObjCBool = false; return FileManager.default.fileExists(atPath: p, isDirectory: &d) && d.boolValue }
}
