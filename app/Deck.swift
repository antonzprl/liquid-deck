// Pages, key presses and the few Stream Deck messages the engine uses. Main thread only.
import AppKit

/// colors of the two touch lights while they match the wallpaper, red green blue 0...1
final class Lamps: ObservableObject {
    @Published private(set) var now: [[Double]] = [[1, 1, 1], [1, 1, 1]]
    @Published private(set) var strips: [[[Double]]]?          // colors along each light, left to right; nil = one color each
    func set(_ n: [[Double]], strips s: [[[Double]]]? = nil) { if n != now { now = n }; if s != strips { strips = s } }
}

final class Deck {
    static let recLight: [UInt8] = [255, 59, 48]

    let host: EngineHost, painter: Painter, store: Store
    private(set) var page: Int                     // index into layout.pages
    var onPage: (() -> Void)?
    var onMirror: ((Int, Int, [String: Any]) -> Void)?    // page id, slot, contents or glass for the window
    var onAlive: ((String, [String: Any]) -> Void)?    // voice level and album cover
    var mirror = false { didSet { if mirror != oldValue { sendMirror() } } }
    let lamps = Lamps(), knobs = Knobs(), connections: Connections
    var setLight: (Int) -> Void = { _ in }        // brightness of the deck, from a dial
    var onSetup: ((Int) -> Void)?                 // a key was pressed that needs to be set up first
    var editing: () -> Bool = { false }           // our window is in front and in Edit: holding a key chooses its button there
    var onHeld: ((Int) -> Void)?
    private var choosing: [Int: DispatchWorkItem] = [:]
    var plugins: PluginHost? { didSet { plugins?.onFace = { [weak self] in self?.sync() }; plugins?.onAlert = { [weak self] c, ok in self?.pluginAlert(c, ok) } } }
    private var pluginDown: [Int: String] = [:]      // key -> plugin context that got keyDown
    private var drift: Timer?
    private var states: [String: Int] = [:]
    private struct Live { let ctx, action: String, settings: [String: Any], place: String }
    private var live: [Int: Live] = [:]            // what the engine is showing right now
    private var down: [Int: String] = [:]          // key -> context that got a normal press
    private struct Press { var ctx: String, hold: DispatchWorkItem?, used = false }
    private var pressed: [Int: Press] = [:], tapped: [Int: DispatchWorkItem] = [:]

    var now: Page { store.layout.pages[min(page, store.layout.pages.count - 1)] }

    init(host: EngineHost, painter: Painter, store: Store, connections: Connections, page: Int) {
        self.connections = connections
        self.host = host; self.painter = painter; self.store = store
        self.page = store.layout.pages.indices.contains(page) ? page : 0
        connections.send = { [weak self] in self?.tell($0, "", $1) }
        connections.onChange = { [weak self] in self?.sync() }
        painter.show(page: now.id); lights()
        host.onReady = { [weak self] in guard let self else { return }; log("engine connected"); self.live = [:]; self.sendMirror(); self.connections.tellEngine(); self.sync() }
        host.onStopped = { [weak self] in self?.down = [:]; self?.live = [:]; self?.states = [:]; self?.connections.timer = false; self?.lights() }
        host.onMessage = { [weak self] in self?.handle($0) }
    }

    // ---------- what the engine should show ----------
    private func wanted(_ slot: Int) -> Live {
        let p = now, ctx = "p\(p.id)-\(slot)"
        var s: [String: Any] = ["theme": Walls.folder(p.wall)]
        let g = store.layout.look(p, slot)
        if g.grow != 1 || g.bounce != 0.5 { s["feel"] = ["grow": g.grow, "bounce": g.bounce] }
        if slot == Painter.bar, Board.now.dials > 0 { return Live(ctx: ctx, action: "strip", settings: s.merging(["dials": p.knobs]) { $1 }, place: p.wall) }
        if slot == Painter.bar {
            if p.bar != Bar() { s["bar"] = ["show": p.bar.show, "dictation": p.bar.dictation, "volume": p.bar.volume, "text": p.bar.text ?? ""] as [String: Any] }
            return Live(ctx: ctx, action: "infobar", settings: s, place: p.wall)
        }
        guard let k = p.key(slot) else { return Live(ctx: ctx, action: "empty", settings: s, place: p.wall) }
        let kind = Kind.of(k)
        var look: [String: String] = [:]
        var icon = k.icon, label = k.label
        if k.kind == "plugin", let ph = plugins, ph.action(k) != nil {          // what the plugin draws, else what the profile brought
            let f = ph.face(ctx, k)
            if let i = f.image { icon = i }
            if let t = f.title { label = t.replacingOccurrences(of: "\n", with: " ") }
        }
        if k.ofWave { label = k.labelAt == "none" ? nil : (label ?? "").isEmpty ? k.opts?["channelName"] : label }
        if let f = Apps.face(k) { look["app"] = f.file; look["appOnGlass"] = f.glass ? "1" : nil; icon = nil }           // the app draws it instead of the glass; the engine only without live glass
        else if k.original == false, icon == nil, k.kind == "app", let a = Apps.opens(k) { icon = Apps.shared.file(a) }        // small, on glass
        else if let f = Icons.face(k) { look["app"] = f.file; look["appOnGlass"] = f.glass ? "1" : nil; icon = nil }
        else if Icons.worn(k) != nil { icon = Icons.glyph(k) }
        look["icon"] = icon; look["color"] = k.color; look["tint"] = k.tint
        if let i = icon, Pictures.isOwn(i) {          // glass version unless you want it as it is
            if k.original == true { look["full"] = "1" } else if let g = Pictures.glass(i) { look["icon"] = g; look["glyph"] = "1" }
        }
        if let l = label, !l.isEmpty { look["label"] = l; look["labelAt"] = k.ofWave && k.labelAt == "middle" ? nil : k.labelAt; look["labelColor"] = k.labelColor; look["labelSize"] = k.labelSize.map { String($0) } }
        if !look.isEmpty { s["look"] = look }
        if kind.engine == "custom" { s["icon"] = kind.icon }
        if needsSetup(k) {        // a plain key that says so; a press opens the window there
            s["icon"] = kind.icon; s["look"] = look.merging(["label": "Set Up"]) { $1 }
            return Live(ctx: ctx, action: "custom", settings: s, place: p.wall + "?")
        }
        if k.kind == "lamp" { s["shortcut"] = k.opts?["shortcut"]; s["status"] = k.opts?["status"] }
        if k.ofWave { s["channel"] = k.opts?["channel"] }
        if k.kind == "dictate" { s["hotkey"] = k.opts?["hotkey"] }
        if let h = kind.held { s["held"] = k.opts?["keys"] ?? h; s["heldIcon"] = kind.icon; if kind.id == "ask", k.opts?["insert"] != nil { s["insert"] = true } }
        if kind.tall { s["volStep"] = k.opts?["step"] == "fine" ? 3.125 : 6.25; if k.opts?["out"] == "mac" { s["volTarget"] = "mac" } }
        return Live(ctx: ctx, action: kind.tall ? (p.top(slot) == slot ? "volup" : "voldown") : kind.engine, settings: s, place: p.wall)
    }
    /// buttons that can't do anything yet because something is not connected or chosen
    func needsSetup(_ k: Key) -> Bool {
        switch k.kind {
        case "lamp": return (k.opts?["shortcut"] ?? "").isEmpty && k.press == nil
        case "dictate": return (k.opts?["hotkey"] ?? "").isEmpty
        case "u5", "u7": return !connections.usage
        case "wave", "waveapp": return !connections.useWave || (k.opts?["channel"] ?? "").isEmpty
        case "plugin": return plugins?.action(k) == nil       // until its plugin is installed
        default: return false
        }
    }
    private func send(_ name: String, _ l: Live, _ slot: Int) {
        let bar = slot == Painter.bar
        host.send(["event": name, "action": l.action, "context": l.ctx, "device": "neo", "payload": [
            "coordinates": bar ? ["column": 1, "row": 0] : ["column": Board.now.col(slot), "row": Board.now.row(slot)],
            "settings": l.settings, "state": states[l.action] ?? 0, "controller": bar ? "Neo" : "Keypad", "isInMultiAction": false] as [String: Any]])
    }
    private func tell(_ event: String, _ ctx: String, _ payload: [String: Any] = [:]) { host.send(["event": event, "context": ctx, "payload": payload]) }
    func focus(minutes: Int) { tell("neoFocus", "", ["min": minutes]) }
    private func sendMirror() { if host.connected { tell("neoMirror", "", ["on": mirror]) } }

    /// brings the engine and the Neo up to date with the layout: only what really changed
    func sync() {
        if page >= store.layout.pages.count { page = store.layout.pages.count - 1; onPage?() }
        painter.show(page: now.id); lights(); knobs.use(now.knobs); knobs.move((0..<Board.now.dials).contains { now.knob($0) != "none" && now.knobLook($0).move != nil })
        if let ph = plugins {
            var w: [String: PluginHost.Inst] = [:]
            for i in 0..<Board.now.keys where now.top(i) == i {
                guard let k = now.key(i), k.kind == "plugin", let p = k.opts?["plugin"], let a = k.opts?["action"], ph.action(k) != nil else { continue }
                let set = (k.opts?["settings"]).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } as? [String: Any] ?? [:]
                let c = "p\(now.id)-\(i)"
                w[c] = .init(ctx: c, plugin: p, action: a, col: Board.now.col(i), row: Board.now.row(i), settings: set)
            }
            ph.show(w)
        }
        guard host.connected else { return }
        let want = Board.now.slots.map(wanted)
        func same(_ a: Live, _ b: Live) -> Bool { a.ctx == b.ctx && a.action == b.action && a.place == b.place }
        for (i, l) in live where !same(l, want[i]) { release(i); send("willDisappear", l, i); live[i] = nil }
        for (i, w) in want.enumerated() {
            if let l = live[i] { if !NSDictionary(dictionary: l.settings).isEqual(to: w.settings) { send("didReceiveSettings", w, i) } else { continue } }
            else { send("willAppear", w, i) }
            live[i] = w
        }
    }
    /// how bright the touch lights are, in even steps for the eye
    var lampPower: Double { pow(max(0, min(1, store.layout.lights ?? Layout.lights)), 1.8) }
    private static func led(_ c: [UInt8], _ power: Double) -> [UInt8] { c.map { $0 == 0 ? 0 : UInt8(max(1, Double($0) * power)) } }
    static func led(_ c: [Double], _ power: Double) -> [UInt8] { led(c.map { UInt8(pow($0, 1.5) * 255) }, power) }         // LEDs look paler than a screen
    var saving = false { didSet { if saving != oldValue, !saving { lights() } } }       // the screensaver has the lights
    func lights() {
        if saving { return }
        let t = now.touch
        if t.color != "match" { drift?.invalidate(); drift = nil }
        else if drift == nil { let x = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.lights() }; RunLoop.main.add(x, forMode: .common); drift = x }
        let power = lampPower
        func led(_ c: [UInt8]) -> [UInt8] { Deck.led(c, power) }
        if t.color == "match" {         // clear glass: each light shows the wallpaper behind it
            let s = Walls.behind(now.wall), mean = s.map { c in (0..<3).map { i in c.reduce(0) { $0 + $1[i] } / Double(c.count) } }
            lamps.set(mean, strips: t.flat != true && Board.now.touch ? s : nil)
        }
        func bytes(_ c: [Double]) -> [UInt8] { Deck.led(c, power) }
        if t.rec && states["dictate"] == 1 { painter.lights(Deck.recLight, Deck.recLight) }
        else if t.color == "match", let s = lamps.strips { painter.strips(s.map { $0.map(bytes) }) }
        else if t.color == "match" { let c = lamps.now.map(bytes); painter.lights(c[0], c[1]) }
        else { let c = led(LEDS[t.color] ?? [0, 0, 0]); painter.lights(c, c) }
    }
    func go(to p: Int) {
        guard p != page, store.layout.pages.indices.contains(p) else { return }
        releaseAll()
        page = p
        sync()                                // last known pictures at once, fresh ones follow
        onPage?()
    }
    /// another model with its own layout; the engine was stopped and gets everything anew
    func changed(page p: Int) { live = [:]; states = [:]; page = store.layout.pages.indices.contains(p) ? p : 0; painter.show(page: now.id); lights(); knobs.use(now.knobs); knobs.move((0..<Board.now.dials).contains { now.knob($0) != "none" && now.knobLook($0).move != nil }) }
    func go(id: String) {
        let n = store.layout.pages.count
        if id == "next" { go(to: (page + 1) % n) } else if id == "prev" { go(to: (page + n - 1) % n) }
        else if let i = store.layout.pages.firstIndex(where: { String($0.id) == id }) { go(to: i) }
    }

    // ---------- dials ----------
    private var pageAt = Date.distantPast, dimmed: Int?
    func dial(_ e: DialEvent) {
        let k = now.knobs
        switch e {
        case .turn(let i, let n):
            guard k.indices.contains(i), n != 0 else { return }
            knobs.turned(i, n)
            switch k[i] {
            case "pages": if -pageAt.timeIntervalSinceNow > 0.14 { pageAt = Date(); go(id: n > 0 ? "next" : "prev") }
            case "light": dimmed = nil; light(Int(knobs.brightness) + 5 * n)
            case "none": break
            default: tellDial(k[i], n)
            }
        case .push(let i, let on):
            guard k.indices.contains(i) else { return }
            knobs.push(i, on)
            guard on else { return }
            switch k[i] {
            case "pages": go(to: 0)
            case "light": if knobs.brightness < 100 { dimmed = Int(knobs.brightness); light(100) } else { light(dimmed ?? 50) }
            case "none": break
            default: tellDial(k[i], 0)
            }
        case .tap(let i): dial(.push(i, true)); DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { self.knobs.push(i, false) }
        case .flick(let d): go(id: d < 0 ? "next" : "prev")             // like turning a page with the finger
        }
    }
    private func tellDial(_ kind: String, _ n: Int) { if host.connected { tell("neoDial", "p\(now.id)-\(Painter.bar)", ["kind": kind, "ticks": n]) } }
    private func light(_ v: Int) { let v = max(10, min(100, v)); knobs.brightness = Double(v); knobs.refresh(); setLight(v) }

    /// someone needs the deck without touching it: the focus timer runs, or you dictate
    var busy: Bool { why != nil }
    /// why someone is there although nobody touches anything. Nobody dictates for ten minutes: then another program keeps the microphone on,
    /// for example Wave Link, and the engine waits for an end that never comes
    var why: String? { connections.timer ? "the focus timer runs" : states["dictate"] == 1 && Date().timeIntervalSince(spoke) < 600 ? "dictation is on" : nil }
    var spoke = Date.distantPast                 // when dictation began

    // ---------- presses ----------
    let touched = Pressed()                   // for the window: which keys are down
    func input(_ i: Int, _ on: Bool) {
        let left = Board.now.keys
        if i < left { if on { touched.now.insert(i) } else { touched.now.remove(i) } }
        if i >= left {
            if on { run((i == left ? now.touch.left : now.touch.right) ?? Act(kind: "page", value: i == left ? "prev" : "next"), nil) }
            return
        }
        guard host.connected else { return }
        if !on { release(i); return }
        let edit = !byMouse && editing()
        if edit { choose(i) }
        guard let k = now.key(i), let l = live[i] else { return }
        let kind = Kind.of(k)
        if needsSetup(k) { if k.press == nil { onSetup?(i) }; tell("neoPress", l.ctx, ["down": true]); pressed[i] = Press(ctx: l.ctx, hold: nil, used: k.press == nil); return }
        if k.kind == "plugin" && k.press == nil && k.hold == nil && k.double == nil { pluginDown[i] = "p\(now.id)-\(i)"; tell("neoPress", l.ctx, ["down": true]); plugins?.key(pluginDown[i]!, true); return }
        if kind.held != nil {                   // the engine holds Claude's keys down until the button is let go
            if FAKE == nil, !AXIsProcessTrusted() { log("Accessibility is not allowed yet"); tell("neoError", l.ctx); return }
            down[i] = l.ctx
            // Claude types into the app in front: the one you came from, not our own window
            if byMouse, NSApp.isActive, let app = lastApp, !app.isTerminated {
                NSApp.yieldActivation(to: app); app.activate()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in if self?.down[i] == l.ctx { self?.send("keyDown", l, i) } }
            } else { send("keyDown", l, i) }
            return
        }
        // buttons left as they are go straight to the engine
        if kind.tall || (kind.engine != "custom" && k.press == nil && k.hold == nil && k.double == nil && !(edit && kind.hold == nil)) { down[i] = l.ctx; send("keyDown", l, i); return }
        var p = Press(ctx: l.ctx, hold: nil)
        tell("neoPress", p.ctx, ["down": true])
        if let t = tapped.removeValue(forKey: i), let d = k.double {        // second press in time
            t.cancel(); p.used = true; pressed[i] = p; run(d, p.ctx); return
        }
        if let h = k.hold ?? (kind.hold != nil ? Act(kind: "default") : nil), h.kind != "none" {
            let w = DispatchWorkItem { [weak self] in
                guard let self, self.pressed[i] != nil else { return }
                self.pressed[i]!.used = true
                if h.kind == "default" { self.tell("neoDo", p.ctx, ["what": "hold"]) } else { self.run(h, p.ctx) }
            }
            p.hold = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: w)
        }
        pressed[i] = p
    }
    /// a moment longer than a hold: what a button does when it is held stays, but where nothing is on Hold, letting go must not press it
    private func choose(_ i: Int) {
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            choosing[i] = nil; guard editing() else { return }
            pressed[i]?.used = true; onHeld?(i)
        }
        choosing[i]?.cancel(); choosing[i] = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: w)
    }
    private func release(_ i: Int) {
        choosing.removeValue(forKey: i)?.cancel()
        if let c = down.removeValue(forKey: i), let l = live[i], l.ctx == c { send("keyUp", l, i) }
        if let c = pluginDown.removeValue(forKey: i) { plugins?.key(c, false); if let l = live[i] { tell("neoPress", l.ctx, ["down": false]) } }
        guard let p = pressed.removeValue(forKey: i) else { return }
        p.hold?.cancel()
        tell("neoPress", p.ctx, ["down": false])
        guard !p.used, let k = now.key(i), live[i]?.ctx == p.ctx else { return }
        let go = { [weak self] in
            guard let self else { return }
            if let a = k.press, a.kind != "default" { self.run(a, p.ctx) }
            else if k.kind == "plugin" { let c = "p\(self.now.id)-\(i)"; self.plugins?.key(c, true); self.plugins?.key(c, false) }
            else { self.tell("neoDo", p.ctx, ["what": "press"]) }
        }
        if let d = k.double, d.kind != "none" {       // wait a moment: it might become a double press
            let w = DispatchWorkItem { [weak self] in self?.tapped[i] = nil; go() }
            tapped[i] = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.28, execute: w)
        } else { go() }
    }
    /// nothing may stay "held" when the page changes or the Neo is unplugged (a held volume key repeats)
    func releaseAll() {
        if !touched.now.isEmpty { touched.now = [] }
        choosing.values.forEach { $0.cancel() }; choosing = [:]
        for i in pressed.keys { pressed[i]!.used = true }
        for i in Set(down.keys).union(pressed.keys).union(pluginDown.keys) { release(i) }
        tapped.values.forEach { $0.cancel() }; tapped = [:]
    }
    var byMouse = false                       // the last press was a click in the window
    var lastApp: NSRunningApplication?        // the app that was in front before Liquid Deck
    private func run(_ a: Act, _ ctx: String?) {
        // keystrokes belong to the app you came from, not to our own window
        if byMouse, NSApp.isActive, ["hotkey", "text", "window", "steps"].contains(a.kind), let app = lastApp, !app.isTerminated {
            NSApp.yieldActivation(to: app); app.activate()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self.perform(a, ctx) }
        } else { perform(a, ctx) }
    }
    private func perform(_ a: Act, _ ctx: String?) {
        Actions.run(a, page: { [weak self] in self?.go(id: $0) },
                    shortcut: { [weak self] in self?.tell("neoRun", ctx ?? "", ["name": $0]) },
                    failed: { [weak self] in log("action \(a.kind): \($0)"); if let ctx { self?.tell("neoError", ctx) } })
    }

    private func pluginAlert(_ ctx: String, _ ok: Bool) {
        guard let d = ctx.firstIndex(of: "-"), let p = Int(ctx.dropFirst().prefix(upTo: d)), let slot = Int(ctx[ctx.index(after: d)...]) else { return }
        if ok { if let l = live[slot], l.ctx == ctx { tell("neoPress", l.ctx, ["down": true, "shown": true]); DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.tell("neoPress", l.ctx, ["down": false]) } } }
        else { painter.alert(page: p, slot: slot) }
    }
    private func handle(_ m: [String: Any]) {
        guard let e = m["event"] as? String else { return }
        if e == "logMessage" { return }       // the engine writes its own log file
        if e == "neoVoice" || e == "neoAlbum" { onAlive?(e, m["payload"] as? [String: Any] ?? [:]); return }
        if e == "neoStrip" { knobs.heard(m["payload"] as? [String: Any] ?? [:]); return }
        if e == "neoState" { connections.heard(m["payload"] as? [String: Any] ?? [:]); return }
        guard let c = m["context"] as? String, c.hasPrefix("p"), let dash = c.firstIndex(of: "-"),
              let p = Int(c[c.index(after: c.startIndex)..<dash]), let slot = Int(c[c.index(after: dash)...]), Board.now.slots.contains(slot) else { return }
        let pay = m["payload"] as? [String: Any] ?? [:]
        switch e {
        case "setImage": if let s = pay["image"] as? String, !s.isEmpty { painter.picture(page: p, slot: slot, uri: s) }
        case "setFeedback": if let s = pay["face"] as? String, !s.isEmpty { painter.picture(page: p, slot: slot, uri: s) }
        case "neoMirror": onMirror?(p, slot, pay)
        case "setState":
            guard let a = live[slot]?.action, live[slot]?.ctx == c else { return }
            let now = pay["state"] as? Int ?? 0; if a == "dictate", now == 1, states[a] != 1 { spoke = Date() }
            states[a] = now
            if a == "dictate" { lights() }
        case "showAlert": painter.alert(page: p, slot: slot)
        default: log("engine sent \(e), which Liquid Deck does not know")
        }
    }
}
