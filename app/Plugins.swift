// Elgato plugins (.sdPlugin): installs them into the data folder, starts them and speaks Elgato's WebSocket language with them
// and with their settings pages. What they draw lands on the glass like everything else (Deck.wanted).
import AppKit
import Network

struct PluginAction {
    let uuid, name, tooltip: String, icon: String?
    let states: [[String: Any]]
    let pi: String?                                           // settings page, path inside the plugin
    let autoStates: Bool
}
struct Plugin {
    let uuid, name, author, version, dir: String
    let code: String?                                         // the program, absolute
    let actions: [PluginAction]
    let apps: [String]                                        // bundle ids it wants to hear about
    let html: Bool                                            // an old plugin that is a web page: not supported
    static func read(_ dir: String) -> Plugin? {
        guard let d = FileManager.default.contents(atPath: dir + "/manifest.json"), let m = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
              let uuid = m["UUID"] as? String, !uuid.isEmpty else { return nil }
        let pi = m["PropertyInspectorPath"] as? String
        let acts = (m["Actions"] as? [[String: Any]] ?? []).compactMap { a -> PluginAction? in
            guard let u = a["UUID"] as? String else { return nil }
            let c = a["Controllers"] as? [String] ?? ["Keypad"]
            guard c.contains("Keypad"), a["VisibleInActionsList"] as? Bool != false else { return nil }
            return PluginAction(uuid: u, name: a["Name"] as? String ?? u, tooltip: a["Tooltip"] as? String ?? "", icon: (a["Icon"] as? String).flatMap { Pictures.file($0, in: dir) },
                                states: a["States"] as? [[String: Any]] ?? [], pi: a["PropertyInspectorPath"] as? String ?? pi, autoStates: a["DisableAutomaticStates"] as? Bool != true)
        }
        let code = (m["CodePathMac"] as? String) ?? (m["CodePath"] as? String)
        return Plugin(uuid: uuid, name: m["Name"] as? String ?? uuid, author: m["Author"] as? String ?? "", version: m["Version"] as? String ?? "", dir: dir,
                      code: code.map { dir + "/" + $0 }, actions: acts, apps: (m["ApplicationsToMonitor"] as? [String: Any])?["mac"] as? [String] ?? [],
                      html: code?.lowercased().hasSuffix(".html") == true || code?.lowercased().hasSuffix(".htm") == true)
    }
    func action(_ id: String) -> PluginAction? { actions.first { $0.uuid.lowercased() == id.lowercased() } }
}

final class PluginHost {
    static var dir: String { BASE + "/plugins" }
    static var pictures: String { BASE + "/plugin-images" }
    private(set) var installed: [String: Plugin] = [:]
    var onFace: (() -> Void)?                                 // a picture or title changed: show it
    var onSettings: ((String, [String: Any]) -> Void)?       // context, settings to keep in the layout
    var onAlert: ((String, Bool) -> Void)?                    // context, ok (true) or alert
    var onSwitch: (() -> Void)?                               // installed or removed
    private(set) var unreadable = false                       // the last install found no plugin
    private(set) var locked = false                           // ...because Elgato's Marketplace encrypted it for its own app
    /// Marketplace downloads begin with "ELGATO" and are encrypted: only Elgato's app can open them, and Liquid Deck doesn't try
    static func isLocked(_ dir: String) -> Bool { (FileHandle(forReadingAtPath: dir + "/manifest.json")?.readData(ofLength: 6)).map { $0 == Data("ELGATO".utf8) } ?? false }

    struct Face { var image: String?, title: String?, state = 0 }
    struct Inst: Equatable {
        let ctx, plugin, action: String, col, row: Int
        var settings: [String: Any]
        static func == (a: Inst, b: Inst) -> Bool { a.ctx == b.ctx && a.plugin == b.plugin && a.action == b.action && a.col == b.col && a.row == b.row }
    }
    private(set) var faces: [String: Face] = [:]
    private var live: [String: Inst] = [:]                    // on the deck right now, by context
    private var defaults: [String: String] = [:]              // picture file of an action's state
    private let q = DispatchQueue(label: "plugins")
    private var listener: NWListener?, port: UInt16 = 0
    private var procs: [String: Process] = [:], tokens: [String: String] = [:], exits: [String: (Int, Date)] = [:]
    private var conns: [String: NWConnection] = [:]           // plugin -> its connection (main thread)
    private var piConns: [String: NWConnection] = [:]         // context -> its settings page
    private var piTokens: [String: String] = [:]              // token -> context
    private var waiting: [String: [[String: Any]]] = [:]      // for plugins that are still starting
    private var wanted = false

    init() { load() }
    func load() {
        installed = [:]
        for d in (try? FileManager.default.contentsOfDirectory(atPath: PluginHost.dir)) ?? [] where d.lowercased().hasSuffix(".sdplugin") {
            if let p = Plugin.read(PluginHost.dir + "/" + d) { installed[p.uuid] = p }
        }
    }
    func plugin(_ k: Key) -> Plugin? { k.opts?["plugin"].flatMap { installed[$0] } }
    func action(_ k: Key) -> PluginAction? { plugin(k).flatMap { p in k.opts?["action"].flatMap { p.action($0) } } }

    // ---------- installing ----------
    /// a .streamDeckPlugin file (a ZIP) or an .sdPlugin folder; asks first, because a plugin is a program
    func install(_ url: URL, ask: Bool = true) -> Plugin? {
        let fm = FileManager.default, tmp = fm.temporaryDirectory.appendingPathComponent("plugin-" + UUID().uuidString)
        defer { try? fm.removeItem(at: tmp) }
        unreadable = true; locked = false
        var src = url
        if url.pathExtension.lowercased() != "sdplugin" {
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto"); p.arguments = ["-x", "-k", url.path, tmp.path]
            p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return nil }
            p.waitUntilExit()
            guard p.terminationStatus == 0, let e = fm.enumerator(at: tmp, includingPropertiesForKeys: nil) else { return nil }
            var found: URL?
            for case let f as URL in e where f.pathExtension.lowercased() == "sdplugin" { found = f; break }
            guard let found else { return nil }
            src = found
        }
        guard let p = Plugin.read(src.path) else { locked = PluginHost.isLocked(src.path); return nil }
        unreadable = false
        if ask && FAKE == nil {
            let a = NSAlert(); a.messageText = "Install “\(p.name)”\(p.author.isEmpty ? "" : " by \(p.author)")?"
            a.informativeText = "A plugin is a program. It runs on your Mac with your rights: it can read your files and use the internet. Only install plugins from people you trust."
            a.addButton(withTitle: "Install"); a.addButton(withTitle: "Cancel")
            if a.runModal() != .alertFirstButtonReturn { return nil }
        }
        if p.html { log("plugin \(p.uuid): made as a web page, which Liquid Deck can't run") }
        let to = PluginHost.dir + "/" + p.uuid + ".sdPlugin"
        stop(p.uuid)
        try? fm.createDirectory(atPath: PluginHost.dir, withIntermediateDirectories: true)
        if fm.fileExists(atPath: to) { try? fm.trashItem(at: URL(fileURLWithPath: to), resultingItemURL: nil) }      // an older version, to the Trash
        do { try fm.copyItem(atPath: src.path, toPath: to) } catch { log("plugin \(p.uuid): \(error.localizedDescription)"); return nil }
        let x = Process(); x.executableURL = URL(fileURLWithPath: "/usr/bin/xattr"); x.arguments = ["-dr", "com.apple.quarantine", to]; try? x.run(); x.waitUntilExit()
        load(); defaults = [:]
        log("plugin installed: \(p.uuid) \(p.version)")
        if wanted, let n = installed[p.uuid] { launch(n) }
        onSwitch?()
        return installed[p.uuid]
    }
    func remove(_ uuid: String) {
        stop(uuid)
        if let p = installed[uuid] { try? FileManager.default.trashItem(at: URL(fileURLWithPath: p.dir), resultingItemURL: nil) }
        load(); onSwitch?()
    }

    // ---------- running ----------
    func start() {
        if wanted { return }
        wanted = true
        let ws = NWProtocolWebSocket.Options(); ws.autoReplyPing = true; ws.maximumMessageSize = 16 << 20
        let p = NWParameters.tcp
        p.defaultProtocolStack.applicationProtocols.insert(ws, at: 0)
        p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        guard let l = try? NWListener(using: p) else { log("plugins: could not open a local port"); return }
        listener = l
        l.newConnectionHandler = { [weak self] c in self?.accept(c) }
        l.stateUpdateHandler = { [weak self] s in
            if case .ready = s, let port = l.port?.rawValue { DispatchQueue.main.async { self?.port = port; self?.installed.values.forEach { self?.launch($0) } } }
            if case .failed(let e) = s { log("plugins: \(e)") }
        }
        l.start(queue: q)
    }
    func stopAll() {
        wanted = false
        for u in Array(procs.keys) { stop(u) }
        listener?.cancel(); listener = nil
    }
    private func stop(_ uuid: String) {
        if let p = procs.removeValue(forKey: uuid), p.isRunning { p.terminate() }
        if let c = conns.removeValue(forKey: uuid) { q.async { c.cancel() } }
        tokens = tokens.filter { $0.value != uuid }
    }
    private func launch(_ p: Plugin) {
        guard wanted, port != 0, procs[p.uuid] == nil, !p.html, let code = p.code, FileManager.default.fileExists(atPath: code) else { return }
        let token = UUID().uuidString
        tokens[token] = p.uuid
        let pr = Process(), ext = (code as NSString).pathExtension.lowercased()
        let args = ["-port", String(port), "-pluginUUID", token, "-registerEvent", "registerPlugin", "-info", info(p)]
        if ["js", "mjs", "cjs"].contains(ext) {
            guard let node = EngineHost.node else { log("plugin \(p.uuid): Node.js not found"); return }
            pr.executableURL = URL(fileURLWithPath: node); pr.arguments = ["--enable-source-maps", code] + args
        } else {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: code)
            pr.executableURL = URL(fileURLWithPath: code); pr.arguments = args
        }
        pr.currentDirectoryURL = URL(fileURLWithPath: (code as NSString).deletingLastPathComponent)
        pr.standardInput = FileHandle.nullDevice
        let pipe = Pipe(); pr.standardOutput = pipe; pr.standardError = pipe
        let name = p.uuid
        pipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil } else { log("plugin \(name): " + String(String(decoding: d, as: UTF8.self).trimmingCharacters(in: .newlines).prefix(500))) }
        }
        pr.terminationHandler = { [weak self] x in DispatchQueue.main.async { self?.exited(name, x) } }
        do { try pr.run() } catch { log("plugin \(p.uuid) did not start: \(error.localizedDescription)"); return }
        procs[p.uuid] = pr
        log("plugin started: \(p.uuid), pid \(pr.processIdentifier)")
    }
    private func exited(_ uuid: String, _ x: Process) {
        guard procs[uuid] === x else { return }
        procs[uuid] = nil
        if let c = conns.removeValue(forKey: uuid) { q.async { c.cancel() } }
        log("plugin \(uuid) exited, code \(x.terminationStatus)")
        guard wanted, let p = installed[uuid] else { return }
        let (n, at) = exits[uuid] ?? (0, .distantPast), quick = Date().timeIntervalSince(at) < 60 ? n + 1 : 1
        exits[uuid] = (quick, Date())
        if quick > 5 { log("plugin \(uuid) keeps stopping, left off until the next start"); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(1 << quick)) { [weak self] in self?.launch(p) }
    }
    /// what Elgato's app tells a plugin about itself and the deck
    private func info(_ p: Plugin?) -> String {
        let types = ["neo": 9, "plus": 7, "xl": 2, "classic": 0, "mini": 1, "plusxl": 13], b = Board.now
        let o: [String: Any] = [
            "application": ["font": ".AppleSystemUIFont", "language": "en", "platform": "mac", "platformVersion": ProcessInfo.processInfo.operatingSystemVersionString, "version": "7.1.0"],
            "plugin": ["uuid": p?.uuid ?? "", "version": p?.version ?? ""], "devicePixelRatio": 2,
            "colors": ["buttonPressedBackgroundColor": "#303030FF", "buttonPressedBorderColor": "#646464FF", "buttonPressedTextColor": "#969696FF", "highlightColor": "#0A84FFFF", "buttonMouseOverBackgroundColor": "#464646FF"],
            "devices": [["id": b.id, "name": b.name, "size": ["columns": b.cols, "rows": b.rows], "type": types[b.id] ?? 0]]]
        return (try? JSONSerialization.data(withJSONObject: o)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }

    // ---------- the WebSocket ----------
    private func accept(_ c: NWConnection) {                  // on q
        c.start(queue: q)
        c.receiveMessage { [weak self] d, _, _, _ in
            guard let self, let d, let m = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let t = m["uuid"] as? String else { c.cancel(); return }
            DispatchQueue.main.async {
                if let u = self.tokens[t], m["event"] as? String == "registerPlugin" { self.registered(u, c) }
                else if let ctx = self.piTokens[t] { self.piConns[ctx]?.cancel(); self.piConns[ctx] = c; self.fromPI(ctx, ["event": "getSettings"]) }
                else { c.cancel(); return }
                self.receive(c)
            }
        }
    }
    private func receive(_ c: NWConnection) {
        c.receiveMessage { [weak self] d, _, _, err in
            guard let self, err == nil, let d, !d.isEmpty else { return }
            if let m = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] {
                DispatchQueue.main.async {
                    if let u = self.conns.first(where: { $0.value === c })?.key { self.fromPlugin(u, m) }
                    else if let ctx = self.piConns.first(where: { $0.value === c })?.key { self.fromPI(ctx, m) }
                }
            }
            self.receive(c)
        }
    }
    private func write(_ c: NWConnection?, _ o: [String: Any]) {
        guard let c, let d = try? JSONSerialization.data(withJSONObject: o) else { return }
        q.async { c.send(content: d, contentContext: .init(identifier: "m", metadata: [NWProtocolWebSocket.Metadata(opcode: .text)]), isComplete: true, completion: .contentProcessed { _ in }) }
    }
    private func send(_ uuid: String, _ o: [String: Any]) {
        if let c = conns[uuid] { write(c, o) } else { waiting[uuid, default: []].append(o) }
    }
    private func registered(_ uuid: String, _ c: NWConnection) {
        conns[uuid]?.cancel(); conns[uuid] = c
        log("plugin connected: \(uuid)")
        let b = Board.now, types = ["neo": 9, "plus": 7, "xl": 2, "classic": 0, "mini": 1, "plusxl": 13]
        write(c, ["event": "deviceDidConnect", "device": b.id, "deviceInfo": ["name": b.name, "size": ["columns": b.cols, "rows": b.rows], "type": types[b.id] ?? 0]])
        for a in NSWorkspace.shared.runningApplications { if let id = a.bundleIdentifier, installed[uuid]?.apps.contains(id) == true { write(c, ["event": "applicationDidLaunch", "payload": ["application": id]]) } }
        for o in waiting.removeValue(forKey: uuid) ?? [] { write(c, o) }
    }
    private func event(_ name: String, _ i: Inst, _ extra: [String: Any] = [:]) -> [String: Any] {
        var pay: [String: Any] = ["settings": i.settings, "coordinates": ["column": i.col, "row": i.row], "state": faces[i.ctx]?.state ?? 0, "controller": "Keypad", "isInMultiAction": false, "resources": [String: String]()]
        pay.merge(extra) { $1 }
        return ["event": name, "action": i.action, "context": i.ctx, "device": Board.now.id, "payload": pay]
    }

    // ---------- the deck ----------
    /// what is on the deck now: only what changed reaches the plugins
    func show(_ want: [String: Inst]) {
        for (c, i) in live where want[c] != i {
            send(i.plugin, event("willDisappear", i)); live[c] = nil
            if want[c] == nil { faces[c] = nil; piConns.removeValue(forKey: c).map { x in q.async { x.cancel() } } }
        }
        for (c, w) in want {
            if let l = live[c] {
                if !NSDictionary(dictionary: l.settings).isEqual(to: w.settings) { live[c] = w; send(w.plugin, event("didReceiveSettings", w)) }
                continue
            }
            live[c] = w; send(w.plugin, event("willAppear", w))
            if faces[c] == nil { faces[c] = Face() }
        }
    }
    func key(_ ctx: String, _ down: Bool) {
        guard let i = live[ctx] else { return }
        send(i.plugin, event(down ? "keyDown" : "keyUp", i))
        if !down, let a = installed[i.plugin]?.action(i.action), a.autoStates, a.states.count > 1 {      // like Elgato: a toggle switches by itself
            faces[ctx, default: Face()].state = ((faces[ctx]?.state ?? 0) + 1) % a.states.count; onFace?()
        }
    }
    func wake() { for u in conns.keys { send(u, ["event": "systemDidWakeUp"]) } }
    func app(_ id: String, launched: Bool) {
        for (u, p) in installed where p.apps.contains(id) { send(u, ["event": launched ? "applicationDidLaunch" : "applicationDidTerminate", "payload": ["application": id]]) }
    }
    /// an action's icon for the library, on glass like the keys
    private var listIcons: [String: String] = [:]
    func icon(_ a: PluginAction) -> String? {
        guard let f = a.icon else { return nil }
        if listIcons[f] == nil { listIcons[f] = Pictures.add(URL(fileURLWithPath: f), in: PluginHost.pictures) ?? "" }
        return listIcons[f]!.isEmpty ? nil : Pictures.glass(listIcons[f]!) ?? listIcons[f]
    }
    /// the picture for a key: what the plugin set, else its manifest's for this state
    func face(_ ctx: String, _ k: Key) -> (image: String?, title: String?) {
        let f = faces[ctx] ?? Face()
        if let i = f.image { return (i, f.title) }
        guard let p = plugin(k), let a = action(k) else { return (nil, f.title) }
        let st = a.states.indices.contains(f.state) ? a.states[f.state] : a.states.first ?? [:]
        let key = p.uuid + "|" + a.uuid + "|\(f.state)"
        if defaults[key] == nil { defaults[key] = (st["Image"] as? String).flatMap { Pictures.file($0, in: p.dir) }.flatMap { Pictures.add(URL(fileURLWithPath: $0), in: PluginHost.pictures) } ?? "" }
        let t = f.title ?? (st["ShowTitle"] as? Bool == false ? nil : (st["Title"] as? String).flatMap { $0.isEmpty ? nil : $0 })
        return (defaults[key]!.isEmpty ? nil : defaults[key], t)
    }

    // ---------- what plugins say ----------
    private func fromPlugin(_ uuid: String, _ m: [String: Any]) {
        let e = m["event"] as? String ?? "", ctx = m["context"] as? String ?? "", pay = m["payload"] as? [String: Any] ?? [:]
        switch e {
        case "setTitle":
            guard live[ctx] != nil else { return }
            faces[ctx, default: Face()].title = pay["title"] as? String; onFace?()
        case "setImage":
            guard live[ctx] != nil else { return }
            let uri = pay["image"] as? String ?? ""
            if uri.isEmpty { faces[ctx]?.image = nil; onFace?(); return }
            let dir = installed[uuid]?.dir
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let p = Pictures.add(uri: uri, folder: dir, in: PluginHost.pictures)
                DispatchQueue.main.async { guard let self, self.live[ctx] != nil, let p else { return }; self.faces[ctx, default: Face()].image = p; self.onFace?(); self.tidy() }
            }
        case "setState": guard live[ctx] != nil else { return }; faces[ctx, default: Face()].state = pay["state"] as? Int ?? 0; onFace?()
        case "showAlert", "showOk": if live[ctx] != nil { onAlert?(ctx, e == "showOk") }
        case "setSettings":
            guard var i = live[ctx] else { return }
            i.settings = pay; live[ctx] = i; onSettings?(ctx, pay)
            write(piConns[ctx], event("didReceiveSettings", i))
        case "getSettings": if let i = live[ctx] { send(uuid, event("didReceiveSettings", i)) }
        case "setGlobalSettings": global(uuid, pay); for c in piConns.keys where live[c]?.plugin == uuid { write(piConns[c], ["event": "didReceiveGlobalSettings", "payload": ["settings": pay]]) }
        case "getGlobalSettings": send(uuid, ["event": "didReceiveGlobalSettings", "payload": ["settings": global(uuid)]])
        case "openUrl": open(pay["url"] as? String)
        case "logMessage": log("plugin \(uuid): " + String((pay["message"] as? String ?? "").prefix(300)))
        case "sendToPropertyInspector": write(piConns[ctx], ["event": "sendToPropertyInspector", "action": live[ctx]?.action ?? "", "context": ctx, "payload": pay])
        case "switchToProfile", "setFeedback", "setFeedbackLayout", "setTriggerDescription", "setResources": break
        default: log("plugin \(uuid) sent \(e), which Liquid Deck does not know")
        }
    }
    private func fromPI(_ ctx: String, _ m: [String: Any]) {
        guard var i = live[ctx] else { return }
        let pay = m["payload"]
        switch m["event"] as? String ?? "" {
        case "setSettings":
            let s = pay as? [String: Any] ?? [:]
            i.settings = s; live[ctx] = i; onSettings?(ctx, s)
            send(i.plugin, event("didReceiveSettings", i))
        case "getSettings": write(piConns[ctx], event("didReceiveSettings", i))
        case "sendToPlugin": send(i.plugin, ["event": "sendToPlugin", "action": i.action, "context": ctx, "payload": pay ?? [:]])
        case "setGlobalSettings": let s = pay as? [String: Any] ?? [:]; global(i.plugin, s); send(i.plugin, ["event": "didReceiveGlobalSettings", "payload": ["settings": s]])
        case "getGlobalSettings": write(piConns[ctx], ["event": "didReceiveGlobalSettings", "payload": ["settings": global(i.plugin)]])
        case "openUrl": open((pay as? [String: Any])?["url"] as? String)
        default: break
        }
    }
    private func open(_ s: String?) { if let s, let u = URL(string: s), ["http", "https"].contains(u.scheme?.lowercased() ?? "") { if FAKE != nil { print("WOULD open \(u.host ?? "")") } else { NSWorkspace.shared.open(u) } } }
    @discardableResult private func global(_ uuid: String, _ set: [String: Any]? = nil) -> [String: Any] {
        let f = BASE + "/plugin-settings/" + uuid + ".json"
        if let set {
            try? FileManager.default.createDirectory(atPath: BASE + "/plugin-settings", withIntermediateDirectories: true)
            try? JSONSerialization.data(withJSONObject: set).write(to: URL(fileURLWithPath: f), options: .atomic); return set
        }
        return (FileManager.default.contents(atPath: f).flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]) ?? [:]
    }
    /// pictures of plugins that change often (a clock) must not pile up
    private var lastTidy = Date.distantPast
    private func tidy() {
        guard Date().timeIntervalSince(lastTidy) > 60 else { return }
        lastTidy = Date()
        let used = Set(faces.values.compactMap(\.image)).union(defaults.values).union(listIcons.values), dir = PluginHost.pictures, fm = FileManager.default
        for f in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] where f.hasSuffix(".png") {
            let p = dir + "/" + f
            guard !used.contains(p), let at = (try? fm.attributesOfItem(atPath: p))?[.modificationDate] as? Date, Date().timeIntervalSince(at) > 120 else { continue }
            try? fm.removeItem(atPath: p); try? fm.removeItem(atPath: dir + "/glass/" + f)
        }
    }

    // ---------- settings pages ----------
    /// what the page needs to connect; the window calls connectElgatoStreamDeckSocket with it
    func settingsPage(_ ctx: String) -> (url: URL, root: URL, call: String)? {
        guard let i = live[ctx], let p = installed[i.plugin], let a = p.action(i.action), let pi = a.pi, port != 0 else { return nil }
        let f = URL(fileURLWithPath: p.dir + "/" + pi)
        guard FileManager.default.fileExists(atPath: f.path) else { return nil }
        let token = UUID().uuidString
        piTokens = piTokens.filter { $0.value != ctx }; piTokens[token] = ctx
        let ai: [String: Any] = ["action": i.action, "context": ctx, "device": Board.now.id, "payload": ["settings": i.settings, "coordinates": ["column": i.col, "row": i.row], "state": faces[ctx]?.state ?? 0, "controller": "Keypad", "isInMultiAction": false]]
        func js(_ s: String) -> String { (try? JSONSerialization.data(withJSONObject: [s])).map { String(decoding: $0, as: UTF8.self).dropFirst().dropLast() }.map(String.init) ?? "\"\"" }
        let aiText = (try? JSONSerialization.data(withJSONObject: ai)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        let call = "connectElgatoStreamDeckSocket(\(js(String(port))), \(js(token)), \"registerPropertyInspector\", \(js(info(p))), \(js(aiText)))"
        return (f, URL(fileURLWithPath: p.dir), call)
    }
    func settingsPage(opened ctx: String, _ on: Bool) {
        guard let i = live[ctx] else { return }
        send(i.plugin, ["event": on ? "propertyInspectorDidAppear" : "propertyInspectorDidDisappear", "action": i.action, "context": ctx, "device": Board.now.id])
        if !on { piTokens = piTokens.filter { $0.value != ctx }; piConns.removeValue(forKey: ctx).map { x in q.async { x.cancel() } } }
    }
}
