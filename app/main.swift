// Liquid Deck: drives a Stream Deck directly, without Elgato's app.
import AppKit
import ApplicationServices
import IOKit.hid
import SwiftUI

if let i = CommandLine.arguments.firstIndex(of: "--walls") { Scenery.make(into: CommandLine.arguments[i + 1]); exit(0) }       // only while building
/// for wallpapers you cut yourself: bg/c0r0.png ... c3r1.png and bg/infobar.png in a folder get their glass
if let i = CommandLine.arguments.firstIndex(of: "--glass") { exit(Walls.glass(CommandLine.arguments[i + 1], dark: CommandLine.arguments.contains("--dark")) ? 0 : 1) }

let ELGATO = "com.elgato.StreamDeck"
let ENV = ProcessInfo.processInfo.environment
let FAKE = ENV["NEO_FAKE"]                                       // test folder: simulated deck, NEO_BOARD says which model
let BASE = FAKE ?? NSHomeDirectory() + "/Library/Application Support/Liquid Deck"       // everything that is yours
let logQ = DispatchQueue(label: "log")
let stamp: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
func log(_ s: String) {
    let now = Date()
    logQ.async {
        let path = BASE + "/app.log", fm = FileManager.default
        if FAKE != nil { print("LOG", s) }
        try? fm.createDirectory(atPath: BASE, withIntermediateDirectories: true)
        if let n = (try? fm.attributesOfItem(atPath: path))?[.size] as? Int, n > 256 * 1024 {
            try? fm.removeItem(atPath: path + ".old"); try? fm.moveItem(atPath: path, toPath: path + ".old")
        }
        if !fm.fileExists(atPath: path) { fm.createFile(atPath: path, contents: nil) }
        if let h = FileHandle(forWritingAtPath: path) { h.seekToEndOfFile(); h.write(Data("\(stamp.string(from: now)) \(s)\n".utf8)); try? h.close() }
    }
}
if CommandLine.arguments.dropFirst().first == "--swap" { exit(Updates.swap(Array(CommandLine.arguments.dropFirst(2)))) }          // while updating, see Updates.swift
if let i = CommandLine.arguments.firstIndex(of: "--nap") { exit(DeckDevice.nap(Int(CommandLine.arguments[i + 1]) ?? 60)) }
/// pictures of the screensavers for tests: --savers FOLDER MODEL WALLPAPER [LOOK [SAVER]], a look as in settings.json: '{"frost":0.5}', and only this one
if let i = CommandLine.arguments.firstIndex(of: "--savers") { let a = Array(CommandLine.arguments[(i + 1)...]); exit(Saver.drafts(a[0], .of(a[1]), a[2], a.count > 3 ? a[3] : nil, a.count > 4 ? a[4] : nil)) }

/// draws icons of Icon Composer as pictures, to compare them with Apple's: --icon NAME.icon normal|dark|clear|tinted SIDE OUT.png, as many as you like
if let i = CommandLine.arguments.firstIndex(of: "--solid") { let a = Array(CommandLine.arguments[(i + 1)...]); exit(Render.drafts(a[0], a.count > 1 ? [.of(a[1])] : Board.all, a.dropFirst(2).compactMap(Double.init))) }          // FOLDER [MODEL [YAW PITCH]]
if let i = CommandLine.arguments.firstIndex(of: "--icon") { exit(IconFile.compare(Array(CommandLine.arguments.dropFirst(i + 1)))) }

/// started by an update while nobody was there: no window, and a deck that was dark goes dark again
var quietly = CommandLine.arguments.contains("--quiet")

/// tests only: looks active without taking the keyboard away (Liquid Glass is drawn fully only in the active window)
final class AwakeWindow: NSWindow {
    override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { r }
    /// out of the way: only the clear tip of its round corner touches the screen, so macOS keeps drawing it. NEO_SHOW=1 puts it in the middle
    func hideAway() {
        guard ENV["NEO_SHOW"] == nil, let s = NSScreen.screens.max(by: { $0.frame.maxX < $1.frame.maxX }) else { return }
        setFrameOrigin(NSPoint(x: s.frame.maxX - 1, y: s.frame.minY - frame.height + 1))
    }
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    @objc(_hasActiveAppearance) func active1() -> Bool { true }
    @objc(_hasKeyAppearance) func active2() -> Bool { true }
    @objc(_hasMainAppearance) func active3() -> Bool { true }
    /// the small panels at a key would open on the screen, next to the hidden window: they stay clear
    static func hidePopovers() {
        guard ENV["NEO_SHOW"] == nil, let c = NSClassFromString("_NSPopoverWindow") else { return }
        let alpha = #selector(setter: NSWindow.alphaValue), show = #selector(NSWindow.order(_:relativeTo:))
        guard let a = class_getInstanceMethod(c, alpha), let o = class_getInstanceMethod(c, show) else { return }
        typealias Set = @convention(c) (AnyObject, Selector, CGFloat) -> Void
        typealias Order = @convention(c) (AnyObject, Selector, Int, Int) -> Void
        let set = unsafeBitCast(method_getImplementation(a), to: Set.self), order = unsafeBitCast(method_getImplementation(o), to: Order.self)
        let clear: @convention(block) (AnyObject, CGFloat) -> Void = { w, _ in set(w, alpha, 0) }
        let quiet: @convention(block) (AnyObject, Int, Int) -> Void = { w, m, n in set(w, alpha, 0); order(w, show, m, n); set(w, alpha, 0) }
        class_replaceMethod(c, alpha, imp_implementationWithBlock(clear), method_getTypeEncoding(a))
        class_replaceMethod(c, show, imp_implementationWithBlock(quiet), method_getTypeEncoding(o))
    }
    /// NEO_ZOOM=2: everything twice as big and twice as fine, for a sharp picture of the window from a Mac whose displays are not Retina
    static let zoom = CGFloat(Double(ENV["NEO_ZOOM"] ?? "") ?? 1)
    override var backingScaleFactor: CGFloat { max(super.backingScaleFactor, Self.zoom) }
    func enlarge<A: View, B: View, C: View>(_ v: FirstClick<A>, _ corner: FirstClick<B>, _ left: FirstClick<C>) {
        let size = frame.size, big = NSSize(width: size.width * Self.zoom, height: size.height * Self.zoom), box = NSView(frame: NSRect(origin: .zero, size: big))
        setContentSize(big); contentView = box; box.setBoundsSize(size)
        v.frame = NSRect(origin: .zero, size: size); v.additionalSafeAreaInsets = NSEdgeInsets(top: 52 - 52 / Self.zoom, left: 0, bottom: 0, right: 0); box.addSubview(v)
        corner.frame = NSRect(x: size.width - 740, y: size.height - 59, width: 740, height: 52); corner.safeAreaRegions = []; box.addSubview(corner)
        left.frame = NSRect(x: 84, y: size.height - 59, width: 240, height: 52); left.safeAreaRegions = []; box.addSubview(left)
        for (i, t) in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].enumerated() {          // the real three can't be enlarged
            standardWindowButton(t)?.isHidden = true; let b = NSView(frame: NSRect(x: 19 + 23 * CGFloat(i), y: size.height - 33, width: 14, height: 14)); b.wantsLayer = true
            b.layer!.cornerRadius = 7; b.layer!.backgroundColor = [NSColor.systemRed, .systemYellow, .systemGreen][i].cgColor; box.addSubview(b)
        }
    }
}
/// the first click on the inactive window already counts
final class FirstClick<V: View>: NSHostingView<V> { override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true } }

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate, NSMenuItemValidation {
    let store = UserDefaults.standard
    let layout = Store(path: BASE + "/" + Board.now.file)
    let faces = Faces(), alive = Alive()
    var room: GlassRoom?                                  // live glass; nil = the engine draws
    var studio: Studio!, window: NSWindow?, settings: NSWindow?
    var autoPage: (id: Int, back: Int)?                  // page that came with an app, and where to go back to
    let painter = Painter(), plugins = PluginHost()
    var host: EngineHost!, deck: Deck!
    var link: Link?
    var fake: FakeDeck?, plugged = Board.now, unplugged = false, switching = false
    var seen: [Board] = []                                // plugged in at the last look: only a newly plugged one takes over by itself
    static let absent = "No Stream Deck connected"
    var status = "Starting…" { didSet { if status != oldValue { log("status: \(status)"); studio?.status = status; studio?.connected = status == "Connected" } } }
    var record: Record?                                   // tests only: a film of the window
    var item: NSStatusItem!, question: NSWindow?          // question: asks after a crash
    var elgatoUntil = Date.distantPast, sleeping = false, quitting = false
    var noted: Layout?                         // tests: how everything was
    var resting = false, trial = false, used = Date(), idle = ENV["NEO_IDLE"].flatMap(Double.init), shutIn: Bool?, shut: Date?, wasShut = false, under = false       // dark because nobody is there; last time the deck was needed; idle: tests say how long the Mac was not used

    func applicationDidFinishLaunching(_ n: Notification) {
        if FAKE == nil, let id = Bundle.main.bundleIdentifier, NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 { exit(0) }
        if ENV["NEO_OLDGLASS"] == nil {
            room = makeRoom()
            if room == nil { log("live glass is not available on this macOS, using the calculated one") }
        }
        Walls.calculated = room == nil
        host = EngineHost(dir: ENV["NEO_ENGINE"] ?? Bundle.main.resourcePath! + "/engine",
                          env: ["NEO_DATA": BASE, "NEO_PX": String(Board.now.px)].merging(room == nil ? [:] : ["NEO_GLASS": "live"]) { $1 }.merging(ENV["NEO_HOME"].map { ["HOME": $0] } ?? [:]) { $1 })
        deck = Deck(host: host, painter: painter, store: layout, connections: Connections(path: BASE + "/connections.json"), page: FAKE != nil ? 0 : store.integer(forKey: Board.now.pageKey))
        deck.editing = { [unowned self] in window?.isVisible == true && (window?.isKeyWindow == true || studio.filling != nil) && studio.canHold }
        deck.onHeld = { [unowned self] i in studio.held(i) }
        deck.onSetup = { [unowned self] i in showWindow(); studio.setUp(i) }
        deck.plugins = plugins
        plugins.onSettings = { [unowned self] ctx, set in       // a plugin or its settings page keeps settings: in the layout, like Elgato
            guard let d = ctx.firstIndex(of: "-"), let pid = Int(ctx.dropFirst().prefix(upTo: d)), let slot = Int(ctx[ctx.index(after: d)...]) else { return }
            let text = (try? JSONSerialization.data(withJSONObject: set, options: .sortedKeys)).map { String(decoding: $0, as: UTF8.self) }
            layout.quietly { l in if let i = l.pages.firstIndex(where: { $0.id == pid }), l.pages[i].slots.indices.contains(slot), l.pages[i].slots[slot]?.kind == "plugin" { l.pages[i].slots[slot]!.opts?["settings"] = set.isEmpty ? nil : text } }
        }
        studio = Studio(store: layout, deck: deck, faces: faces, alive: alive, brightness: store.object(forKey: "brightness") as? Int)
        studio.plugins = plugins
        plugins.onSwitch = { [unowned self] in deck.sync(); studio.objectWillChange.send() }
        plugins.start()
        if FAKE == nil, let l = store.stringArray(forKey: "boards") { studio.boards = Board.all.filter { b in b === Board.now || l.contains(b.id) } }
        alive.knobs = deck.knobs; deck.knobs.brightness = studio.brightness; deck.knobs.use(deck.now.knobs)
        deck.setLight = { [unowned self] v in studio.brightness = Double(v); studio.setBrightness(v) }
        deck.knobs.onChange = { [unowned self] in if let room { room.refresh() } else { strip() } }
        studio.choose = { [unowned self] b in choose(b) }
        studio.forget = { [unowned self] b in if b !== Board.now { studio.boards.removeAll { $0 === b }; saveBoards() } }
        studio.setBrightness = { [unowned self] v in if FAKE == nil { store.set(v, forKey: "brightness") }; painter.brightness(v); if deck.knobs.brightness != Double(v) { deck.knobs.brightness = Double(v); deck.knobs.refresh() } }
        layout.onChange = { [unowned self] in deck.sync(); studio.pageMoved(); follow(); room?.refresh(); strip() }
        if room != nil {
            deck.onMirror = { [unowned self] p, i, pay in face(p, i, pay) }
            deck.onAlive = { [unowned self] e, d in
                if e == "neoVoice" { alive.voice = (d["v"] as? NSNumber)?.doubleValue ?? 0; alive.voiceAt = d["at"] as? String ?? "" } else { alive.album = Alive.color(d["art"] as? String ?? "") }
                moved()
            }
        }
        deck.onPage = { [unowned self] in if FAKE == nil { store.set(deck.page, forKey: Board.now.pageKey) }; studio.pageMoved(); follow(); room?.refresh(); strip() }
        studio.restartEngine = { [unowned self] in restartEngine() }
        Actions.saver = { [unowned self] in startSaver(byHand: true) }
        studio.preview = { [unowned self] on in if on { startSaver(byHand: true) } else { rouse() } }        // from one to the next without the buttons in between
        studio.report = { [unowned self] in report() }
        studio.openSettings = { [unowned self] t in showSettings(t) }
        studio.raise = { [unowned self] in showWindow() }
        studio.still = { [unowned self] in window?.makeFirstResponder(nil) }
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [unowned self] e in e.window === window && press(e.keyCode, e.modifierFlags) ? nil : e }
        beginWelcome()
        Report.shared.look = { [unowned self] in window.flatMap { $0.isVisible ? Shot.of($0) : nil } }
        Report.shared.tell = { [unowned self] k in facts(k) }
        DispatchQueue.main.asyncAfter(deadline: .now() + (FAKE == nil ? 6 : 1)) { [weak self] in self?.askAboutCrash(); self?.askAboutUpdates() }       // macOS needs a moment to write a crash down
        Power.shared.onChange = { [unowned self] in Motion.shared.pace(); deck.connections.tellEngine(); room?.refresh() }
        Power.shared.start()
        Updates.shared.restart = { NSApp.terminate(nil) }
        Updates.shared.free = { [unowned self] in free }
        Updates.shared.start()
        Apps.shared.onChange = { [unowned self] in deck.sync(); moved(); studio.objectWillChange.send() }
        Icons.shared.onChange = { [unowned self] in deck.sync(); moved(); studio.objectWillChange.send() }
        Apps.shared.start()
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [unowned self] _ in Apps.shared.ask(sleeping || resting || saving || switching || link == nil ? [] : deck.now.slots.compactMap { k in k?.press == nil ? nil : k.flatMap(Apps.opens) }) }
        Motion.shared.allowed = { [unowned self] in !sleeping && !resting && !saving && !quitting && !switching && room?.live == true && (link != nil || window?.isVisible == true) }
        Motion.shared.onFrame.append { [unowned self] f in room?.refresh(); if f.n % max(1, Int(Scenery.fps(f.wall) / 3)) == 0, Board.now.touch { deck.lights() } }
        follow()
        Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [unowned self] _ in Apps.shared.recheck(); deck.sync(); follow(); painter.again(); moved(); strip() }       // the sun
        makeMainMenu()
        painter.onStuck = { [weak self] v in DispatchQueue.main.async { if let s = self?.studio, s.stuck != v { s.stuck = v } } }
        painter.onWriteError = { [weak self] in DispatchQueue.main.async { self?.lost("write failed") } }
        if FAKE == nil {
            painter.brightness(store.object(forKey: "brightness") as? Int)
            makeMenu()
            if studio.welcome == nil { AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) }          // the welcome explains it first
            let c = NSWorkspace.shared.notificationCenter
            for name in [NSWorkspace.willLaunchApplicationNotification, NSWorkspace.didLaunchApplicationNotification] {
                c.addObserver(forName: name, object: nil, queue: .main) { [unowned self] n in
                    if (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier == ELGATO { elgatoUntil = Date().addingTimeInterval(10); tick() }
                }
            }
            c.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [unowned self] n in
                guard let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, let id = a.bundleIdentifier else { return }
                if a != .current { deck.lastApp = a }
                front(id)
            }
            for (name, on) in [(NSWorkspace.didLaunchApplicationNotification, true), (NSWorkspace.didTerminateApplicationNotification, false)] {
                c.addObserver(forName: name, object: nil, queue: .main) { [unowned self] n in if let id = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier { plugins.app(id, launched: on) } }
            }
            c.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [unowned self] _ in sleep() }
            c.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [unowned self] _ in wake() }
        } else { listenForTestCommands() }
        signal(SIGTERM, SIG_IGN)
        term.setEventHandler { NSApp.terminate(nil) }
        term.resume()
        let t = Timer(timeInterval: 1, repeats: true) { [unowned self] _ in tick() }
        RunLoop.main.add(t, forMode: .common)
        tick()
        if FAKE == nil && !startedAtLogin && !CommandLine.arguments.contains("--quiet") { showWindow() }
    }
    let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)

    // ---------- which model, and who owns it ----------
    private func makeRoom() -> GlassRoom? {
        let b = Board.now
        return GlassRoom(faces: faces, alive: alive, layout: { [unowned self] in (layout.layout, deck.now) }, out: { [unowned self, painter] p, i, im in if b === Board.now { painter.picture(page: p, slot: i, image: im); DispatchQueue.main.async { if b === Board.now, p == self.deck.now.id { self.studio.photosNow.now[i] = im } } } })
    }
    func present() -> [Board] { FAKE == nil ? DeckDevice.present() : unplugged ? [] : [plugged] }
    private func look(_ now: [Board]) { if studio.here.map(\.id) != now.map(\.id) { studio.here = now } }
    private func saveBoards() { if FAKE == nil { store.set(studio.boards.map(\.id), forKey: "boards") } }
    /// you picked a model in the window or the menu; it does not have to be plugged in
    func choose(_ b: Board) {
        guard b !== Board.now, !switching else { return }
        letGo(); seen = present(); use(b); tick()
    }
    /// another model was opened: its own layout, its own glass, and a fresh engine
    func use(_ b: Board) {
        guard b !== Board.now else { return }
        studio.endTour(keep: false)                                         // its page belongs to the other model
        switching = true; defer { switching = false }
        log("now using \(b.name)"); endSaver(show: false)
        host.stop(); deck.releaseAll(); autoPage = nil
        let live = room != nil
        room?.close(); room = nil
        layout.save()
        painter.change(to: b)
        faces.now = [:]; studio.photosNow.now = [:]; alive.ripples = [:]; alive.owner = ""
        layout.open(BASE + "/" + b.file)
        deck.changed(page: FAKE != nil ? 0 : store.integer(forKey: b.pageKey))
        studio.boardChanged()                 // before the new room: it lets the window draw while it starts
        if live { room = makeRoom(); Walls.calculated = room == nil; if room == nil { log("live glass did not come back, quit and reopen Liquid Deck") } }
        Motion.shared.reset(); follow()
        host.env["NEO_PX"] = String(b.px)
        if !studio.boards.contains(where: { $0 === b }) { studio.boards = Board.all.filter { x in x === b || studio.boards.contains { $0 === x } }; saveBoards() }
        if FAKE == nil { store.set(b.id, forKey: "board"); DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.measure() } }          // the large ones cost more to draw
    }
    var elgatoRuns: Bool { FAKE == nil && (!NSRunningApplication.runningApplications(withBundleIdentifier: ELGATO).isEmpty || Date() < elgatoUntil) }
    func tick() {
        if quitting || sleeping || switching { return }
        rest()
        if free { Updates.shared.alone() }
        if elgatoRuns {                       // never both: step aside, including the engine (same ports, same files)
            letGo(); host.stop()
            status = "Paused: Elgato's app is running"
            return
        }
        // the welcome explains Input Monitoring before macOS asks, which it does as soon as we open the deck
        if link == nil && !(FAKE == nil && studio.welcome != nil && !Access.keys) { connect() } else if looking {
            let l = present(); look(l)
            if link == nil, let b = l.first, !l.contains(where: { $0 === Board.now }) { choose(b) }          // the welcome is about the one that is plugged in
        }
        if host.noNode && link != nil { status = "Node.js is missing, see the README" }
        if link == nil && window?.isVisible == true { host.start() }       // without a deck the window still shows live keys
    }
    /// one of our windows is open
    var looking: Bool { window?.isVisible == true || settings?.isVisible == true }
    /// seconds since someone used the Mac, the deck, either of them
    var macAway: Double { idle ?? (FAKE != nil ? 0 : CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)) }
    var deckAway: Double { -used.timeIntervalSinceNow }
    var away: Double { min(macAway, deckAway) }
    /// the login window or a locked screen lies over everything
    var locked: Bool { shutIn ?? (FAKE == nil && (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true) }
    /// how long nobody has been there for the screensaver, and how long that has to be. Which of the two counts is chosen in the settings
    func quiet(_ p: Prefs) -> (now: Double, enough: Double) {
        guard p.saver != nil else { return (away, .infinity) }
        let after = Double(p.saverAfter) * 60
        switch p.saverStart {
        case .both: return (away, after)
        case .deck: return (deckAway, after)
        case .mac: return (deckAway < min(60, after) ? min(macAway, deckAway) : macAway, after)        // a press shows the buttons for a minute, however long the Mac was not used
        case .lock:                 // soon after it was locked, but a press while it is shows the buttons for a minute. Started by hand on an open Mac: like any other
            if let s = shut { return (deckAway, used > s ? 60 : 5) }
            return (wasShut ? 0 : away, .infinity)
        case .hand: return (away, .infinity)
        }
    }
    /// nobody would notice if the app was gone for a moment
    var free: Bool { !quitting && !sleeping && !switching && question == nil && !looking && window?.isMiniaturized != true && settings?.isMiniaturized != true && !deck.busy && !(saving && quiet(Prefs.shared).enough == .infinity) && away >= 300 }          // a screensaver started by hand: after a restart nothing would bring it back
    /// shows the screensaver and goes dark after the times you chose, and comes back when someone uses the Mac or the deck
    func rest() {
        let p = Prefs.shared, after = Double(p.rest) * 60
        if p.saverStart == .lock, p.saver != nil, locked { if shut == nil { shut = Date() }; if saving { wasShut = true } } else { shut = nil }
        // only the deck counts, but you are changing its buttons in our window right now
        if p.saverStart == .deck, looking, NSApp.isActive || window?.isKeyWindow == true || settings?.isKeyWindow == true, macAway < 60, !saving { used = Date() }
        let q = quiet(p); if p.saverStart == .both { waiting(q.enough) }
        if deck.busy { used = Date() }                    // the focus timer or dictation: someone looks at it without touching anything
        let away = self.away
        if trial, away > 60 { trial = false }              // you tried it and left: from now on it ends like any other
        if resting { if after == 0 || away < 3 { let u = used, back = under; rouse(); if back { again(u) } } }
        else if after > 0, link != nil, away > after { log("nobody there, the deck goes dark"); under = saving; endSaver(show: false); deck.releaseAll(); painter.sleep(); resting = true; deck.connections.dark = true }
        else if saving { if !trial && !p.saverStays && q.now < 3 || p.saver == nil || link == nil && window?.isVisible != true { rouse() } }
        else if link != nil, !deck.busy, q.now > q.enough { startSaver() }
    }
    private var toldWhy = false
    /// says in the log, once, what holds the screensaver back although nobody touches the keyboard, the mouse or the deck: without this a report can't tell
    private func waiting(_ show: Double) {
        let hands = idle ?? (FAKE != nil ? 0 : CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!))       // real keys and mice only
        if hands < show { toldWhy = false; return }
        guard !toldWhy, !saving, !resting, link != nil, hands > show + 30 else { return }
        if let w = deck.why { toldWhy = true; log("the screensaver waits: \(w)") }
        else if away < show, -used.timeIntervalSinceNow > show { toldWhy = true; log("the screensaver waits: a program acts as if someone used the Mac") }
    }
    /// the deck was dark in between, but only a press may end the screensaver, and nobody pressed: it comes back. since: when the deck was last used
    private func again(_ since: Date) {
        guard Prefs.shared.saver != nil, Prefs.shared.saverHolds else { return }
        used = since; startSaver()
    }
    func rouse() {
        used = Date(); if FAKE != nil { idle = nil }
        endSaver()
        guard resting else { return }
        resting = false; deck.connections.dark = false; log("back on"); painter.wake(); Motion.shared.poke(); room?.refresh()
    }
    /// the deck was touched. false: it was dark or showed the screensaver, so this only brought the buttons back
    private func woken(_ on: Bool = true) -> Bool { let was = resting || saving; if on { rouse() }; return !was }

    // ---------- the screensaver ----------
    var saving: Bool { Saver.shared?.running != nil }
    /// byHand: from the settings. Then it stays while you use the Mac, until you press the deck or stop it
    func startSaver(byHand: Bool = false) {
        guard let s = Saver.shared, let kind = Prefs.shared.saver, !resting, !sleeping, !switching, link != nil || window?.isVisible == true else { return }
        if !saving { log("the screensaver starts") }; trial = byHand; deck.releaseAll()
        if byHand { studio.trying = false }
        deck.connections.dark = true
        let t = deck.now.touch; deck.saving = true
        s.start(kind, painter, lamps: t.color == "match" ? (deck.lampPower, t.flat == true) : nil, glow: { [lamps = deck.lamps] s in
            lamps.set(s.map { c in (0..<3).map { i in c.reduce(0) { $0 + $1[i] } / Double(c.count) } }, strips: s[0].count > 1 ? s : nil)
        }) { [weak self] in Saver.Scene(self?.deck.now.wall ?? "std-violet") }
        studio.saving = true
    }
    /// show: the buttons come back at once
    func endSaver(show: Bool = true) {
        guard saving else { return }
        Saver.shared?.stop(); trial = false; wasShut = false; studio.saving = false; deck.saving = false; deck.connections.dark = resting || sleeping
        log("the screensaver ends")
        if show { painter.cover(false); Motion.shared.poke(); room?.refresh() }
    }
    /// pages that open with an app; leaving the app brings the page before back
    func front(_ id: String) {
        if id == Bundle.main.bundleIdentifier { return }
        if studio.pinned { return }
        if let a = autoPage, deck.now.id != a.id { autoPage = nil }         // you went somewhere else yourself
        if let p = layout.layout.pages.first(where: { $0.app == id }) {
            if deck.now.id != p.id { autoPage = (p.id, autoPage?.back ?? deck.now.id); deck.go(id: String(p.id)) }
        } else if let a = autoPage { autoPage = nil; deck.go(id: String(a.back)) }
    }
    var startedAtLogin: Bool {
        let e = NSAppleEventManager.shared().currentAppleEvent
        return e?.eventID == kAEOpenApplication && e?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    // ---------- live glass ----------
    func face(_ p: Int, _ i: Int, _ pay: [String: Any]) {
        if let g = pay["guest"] as? Bool { faces.set(p, i) { $0.guest = g; $0.image = nil }; room?.refresh() }         // an add-on lays something over a key that has no picture of its own
        if let g = pay["glass"] as? [String: Any] {
            let n = Pane(g), key = "\(p)-\(i)", was = faces.now[key]?.glass
            if n == was { return }
            if n.lift > 0.02, (was?.lift ?? 0) <= 0.02, p == deck.now.id { Motion.shared.poke() }
            if n.lift > 0.02, (was?.lift ?? 0) <= 0.02, alive.ripple(key) < 0 { alive.ripples[key] = Date(); if p == deck.now.id, i < Board.now.keys { alive.ripples["\(p)-\(deck.now.top(i))"] = Date() }; run() }
            faces.set(p, i) { $0.glass = n }; room?.refresh()
            if n.lift > 0.03, alive.owner != key, layout.layout.look(deck.now, i).merge { alive.owner = key; if window?.isVisible == true { studio.objectWillChange.send() } }
        }
        guard let uri = pay["image"] as? String else { return }
        inbox.async { guard let im = Painter.decode(uri) else { return }; DispatchQueue.main.async { self.faces.set(p, i) { $0.image = im }; self.room?.refresh() } }
    }
    /// the touch strip on a Mac without live glass
    func strip() {
        guard room == nil, !switching, Board.now.dials > 0 else { return }
        let b = Board.now, p = deck.now, s = layout.layout.scene(p, b.bar, faces, alive)
        if let im = StripLayer.plain(s, GlassRoom.backdrop(Walls.slices(p.wall), b.bar), unit: 2) { painter.picture(page: p.id, slot: b.bar, image: im) }
    }
    private let inbox = DispatchQueue(label: "contents", qos: .userInteractive)
    /// a wallpaper that moves runs only while its page is on the deck and the live glass works
    func follow() {
        let was = Motion.shared.wall
        Motion.shared.follow(room == nil ? "" : deck.now.wall)
        if Motion.shared.wall != was { studio?.objectWillChange.send() }
    }
    func moved() { if window?.isVisible == true { faces.objectWillChange.send() }; room?.refresh() }
    /// keeps the window moving while a ripple runs; the room does that by itself
    private func run() { moved(); if alive.moving { DispatchQueue.main.asyncAfter(deadline: .now() + max(0.016, Power.pause)) { if self.window?.isVisible == true && self.alive.moving { self.run() } } } }

    // ---------- window ----------
    @objc func showWindow() {
        if window == nil {
            let w = (FAKE == nil ? NSWindow.self : AwakeWindow.self).init(contentRect: NSRect(x: 0, y: 0, width: 1240, height: 780), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Liquid Deck"; w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden; w.isReleasedWhenClosed = false
            w.appearance = NSAppearance(named: .darkAqua); w.backgroundColor = .black; w.colorSpace = .sRGB; w.delegate = self; w.tabbingMode = .disallowed
            w.toolbar = NSToolbar(); w.toolbarStyle = .unified           // puts the three buttons at the height of the top row
            let bar = NSTitlebarAccessoryViewController(); bar.layoutAttribute = .trailing
            bar.view = FirstClick(rootView: TopRight(s: studio)); bar.view.frame.size = NSSize(width: 740, height: 52)
            let back = NSTitlebarAccessoryViewController(); back.layoutAttribute = .leading
            back.view = FirstClick(rootView: TopLeft(s: studio)); back.view.frame.size = NSSize(width: 240, height: 52); w.addTitlebarAccessoryViewController(back)
            if AwakeWindow.zoom > 1, let a = w as? AwakeWindow { a.enlarge(FirstClick(rootView: RootView(s: studio)), FirstClick(rootView: TopRight(s: studio)), FirstClick(rootView: TopLeft(s: studio))); w.removeTitlebarAccessoryViewController(at: 0) } else { w.contentView = FirstClick(rootView: RootView(s: studio)); w.addTitlebarAccessoryViewController(bar) }
            w.contentMinSize = NSSize(width: 1020, height: 640)
            w.center(); if FAKE == nil { w.setFrameAutosaveName("main") }
            window = w
        }
        DispatchQueue.main.async { self.window?.makeFirstResponder(nil) }       // no blinking cursor in the search field
        studio.pageMoved(); studio.refresh()
        if room == nil {
        painter.watch { [weak self] p, i, im in if i == Painter.bar { DispatchQueue.main.async { self?.studio.faces.set(p, i) { $0.image = im } } } }
        deck.onMirror = { [weak self] p, i, pay in
            if let g = pay["glass"] as? [String: Any] { self?.studio.faces.set(p, i) { $0.glass = Pane(g) } }
            guard let uri = pay["image"] as? String else { return }
            DispatchQueue.global(qos: .userInitiated).async {
                guard let im = Painter.decode(uri) else { return }
                let out = i == Painter.bar ? Painter.barPicture(im, upright: true, scale: 2) : im
                DispatchQueue.main.async { self?.studio.faces.set(p, i) { $0.image = out } }
            }
        }
        deck.mirror = true
        }
        if FAKE != nil {
            reachable()
            (window as? AwakeWindow)?.hideAway(); window?.orderFrontRegardless(); return
        }
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil); NSApp.activate()
        Power.shared.signs.sky = 0                      // moving wallpapers get another chance
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.measure() }
        tick()
        Saver.shared?.look()
    }
    func measure() { if let w = window, w.isVisible, Tilt.can { let z = Tilt.wide * w.backingScaleFactor; Power.shared.measure(CGSize(width: studio.neo.width * z, height: studio.neo.height * z)) } }
    func windowWillClose(_ n: Notification) {
        if n.object as? NSWindow === settings { layout.save(); if window?.isVisible != true && window?.isMiniaturized != true { lastClosed() }; return }
        if room == nil { deck.mirror = false; painter.watch(nil); deck.onMirror = nil; faces.now = [:] }
        studio.closeIcon(keep: false); layout.save(); studio.trying = false; studio.filling = nil
        studio.endTour(keep: false)
        if !quitting { studio.endWelcome() }
        if settings?.isVisible != true && settings?.isMiniaturized != true { lastClosed() }
    }
    /// no window left
    private func lastClosed() {
        if FAKE == nil { NSApp.setActivationPolicy(.accessory) }
        // you only set up a model that isn't there: the real one goes back to work
        if link == nil, !quitting, let b = present().first(where: { $0 !== Board.now }) { DispatchQueue.main.async { self.choose(b) } }
    }
    func windowDidBecomeKey(_ n: Notification) { studio.refresh() }
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows v: Bool) -> Bool { showWindow(); return false }
    func makeMainMenu() {
        let bar = NSMenu()
        func menu(_ t: String, _ items: [(String, Selector?, String)?]) -> NSMenu {
            let m = NSMenu(title: t), i = NSMenuItem(); i.submenu = m; bar.addItem(i)
            for x in items { if let x { m.addItem(NSMenuItem(title: x.0, action: x.1, keyEquivalent: x.2)) } else { m.addItem(.separator()) } }
            return m
        }
        _ = menu("Liquid Deck", [("About Liquid Deck", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""), ("Check for Updates…", #selector(checkUpdates), ""), nil, ("Settings…", #selector(openSettings), ","), ("Open at Login", #selector(toggleLogin), ""), nil,
                              ("Hide Liquid Deck", #selector(NSApplication.hide(_:)), "h"), nil, ("Quit Liquid Deck", #selector(quit), "q")])
        _ = menu("File", [("New Page", #selector(newPage), "n"), ("New Icon", #selector(newIcon), ""), ("Save", #selector(saveNow), "s"), nil, ("Close Window", #selector(NSWindow.performClose(_:)), "w")])
        _ = menu("Edit", [("Undo", #selector(undoChange), "z"), ("Redo", #selector(redoChange), "Z"), nil, ("Cut", #selector(cutThis), "x"), ("Copy", #selector(copyThis), "c"), ("Paste", #selector(pasteThis), "v"), ("Duplicate", #selector(duplicateThis), "d"), ("Delete", #selector(deleteThis), ""), nil, ("Select All", #selector(NSText.selectAll(_:)), "a"), nil, ("Search Buttons", #selector(searchButtons), "f")])
        let pages = menu("Page", [("Next Page", #selector(nextPage), "\u{F703}"), ("Previous Page", #selector(lastPage), "\u{F702}"), nil, ("Rename Page", #selector(renamePage), ""), ("Duplicate Page", #selector(copyPage), ""), ("Delete Page", #selector(deletePage), "")])
        for i in pages.items.prefix(2) { i.keyEquivalentModifierMask = [.command, .option] }          // with the arrows, they are on every keyboard
        NSApp.windowsMenu = menu("Window", [("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"), ("Zoom", #selector(NSWindow.performZoom(_:)), "")])
        NSApp.helpMenu = menu("Help", [("Liquid Deck Help", #selector(showHelp), "?"), ("Tutorial", #selector(showTour), ""), ("Welcome to Liquid Deck", #selector(welcomeAgain), ""), ("Report a Problem…", #selector(report), "")])
        NSApp.mainMenu = bar
    }
    @objc func newPage() { showWindow(); studio.closeIcon(keep: false); studio.addPage() }
    @objc func nextPage() { studio.show((studio.pageIndex + 1) % layout.layout.pages.count) }
    @objc func lastPage() { let n = layout.layout.pages.count; studio.show((studio.pageIndex + n - 1) % n) }
    @objc func renamePage() { studio.naming = studio.page.id }
    @objc func copyPage() { studio.copyPage() }
    @objc func deletePage() { studio.deletePage() }
    @objc func searchButtons() { studio.trying = false; studio.shelf = 0; studio.search += 1 }
    /// the main window is in front and shows a page
    private var onPages: Bool { window?.isKeyWindow == true && studio.desk == nil && !studio.covered }
    @objc func newIcon() { showWindow(); studio.openIcon(nil, slot: studio.desk?.slot) }
    @objc func saveNow() { layout.saveNow() }
    @objc func undoChange() {
        if let t = (NSApp.keyWindow ?? window)?.firstResponder as? NSTextView, t.undoManager?.canUndo == true { t.undoManager?.undo() } else if settings?.isKeyWindow != true { studio.undo() }
    }
    @objc func redoChange() {
        if let t = (NSApp.keyWindow ?? window)?.firstResponder as? NSTextView, t.undoManager?.canRedo == true { t.undoManager?.redo() } else if settings?.isKeyWindow != true { studio.redo() }
    }
    // ---------- copy, paste and keys: for the chosen button, or for the text somebody types ----------
    private var onButtons: Bool { guard let w = window, w.isKeyWindow, !w.typing else { return false }; return studio.desk == nil && !studio.covered && !studio.trying }
    private func pass(_ a: Selector, _ s: Any?, _ f: () -> Void) { if onButtons { f() } else { NSApp.sendAction(a, to: nil, from: s) } }
    @objc func cutThis(_ s: Any?) { pass(#selector(NSText.cut(_:)), s) { studio.cut() } }
    @objc func copyThis(_ s: Any?) { pass(#selector(NSText.copy(_:)), s) { studio.copy() } }
    @objc func pasteThis(_ s: Any?) { pass(#selector(NSText.paste(_:)), s) { studio.paste() } }
    @objc func deleteThis(_ s: Any?) { pass(#selector(NSText.delete(_:)), s) { if let i = studio.chosen { studio.remove(i) } } }
    @objc func duplicateThis(_ s: Any?) { if onButtons { studio.duplicate() } }
    func press(_ code: UInt16, _ m: NSEvent.ModifierFlags) -> Bool { m.intersection([.command, .option, .control]).isEmpty && window?.typing == false && studio.typed(code) }
    // ---------- settings ----------
    @objc func openSettings() { showSettings(studio.topic == .report ? .general : studio.topic) }
    func showSettings(_ t: Topic) {
        studio.topic = Topic.listed.contains(t) || t == .report ? t : .general
        if settings == nil {
            let w = (FAKE == nil ? NSWindow.self : AwakeWindow.self).init(contentRect: NSRect(x: 0, y: 0, width: 780, height: 680), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Settings"; w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden; w.isReleasedWhenClosed = false
            w.appearance = NSAppearance(named: .darkAqua); w.backgroundColor = .black; w.colorSpace = .sRGB; w.delegate = self; w.tabbingMode = .disallowed
            w.toolbar = NSToolbar(); w.toolbarStyle = .unified           // the three buttons lie in the sidebar, not on its edge
            w.contentView = FirstClick(rootView: SettingsRoot(s: studio)); w.contentMinSize = NSSize(width: 640, height: 440)
            w.center(); if FAKE == nil { w.setFrameAutosaveName("settings") }
            settings = w
        }
        studio.refresh(); Saver.shared?.look()
        if FAKE != nil { (settings as? AwakeWindow)?.hideAway(); settings?.orderFrontRegardless(); return }
        NSApp.setActivationPolicy(.regular)
        settings?.makeKeyAndOrderFront(nil); NSApp.activate()
        tick()
    }
    // ---------- welcome ----------
    @objc func showHelp() { showSettings(.help) }
    @objc func showTour() { showWindow(); studio.showTour() }
    @objc func welcomeAgain() { studio.showWelcome() }
    /// only for new people. macOS likes to restart the app after a permission: then it goes on where it was
    private func beginWelcome() {
        guard FAKE == nil else { return }
        let p = Prefs.shared, new = !Board.all.contains { FileManager.default.fileExists(atPath: BASE + "/" + $0.file) }
        if p.welcomed == nil { p.welcomed = !new }
        guard p.welcomed == false else { return }
        studio.fresh = new || layout.layout == Layout.standard.fitted()
        studio.welcome = new ? 0 : Access.keys ? 2 : 1
    }
    // ---------- updates ----------
    @objc func checkUpdates() { openSettings(); if Updates.shared.offer == nil { Updates.shared.check() } }
    func askAboutUpdates() {
        let p = Prefs.shared; if FAKE != nil, ENV["NEO_UPDATE"] == nil { return }
        guard p.met else { p.met = true; return }
        guard p.updates == nil, question == nil, studio.welcome == nil else { return }
        ask(UpdateQuestion { [weak self] yes in self?.question?.close(); self?.question = nil; if FAKE != nil { print("ANSWER \(yes)") }; p.updates = yes; if yes { Updates.shared.check(quietly: true) } })
    }
    // ---------- report a problem ----------
    @objc func report() { let before = studio.topic == .report && settings?.isVisible == true ? Report.shared.photo : Report.shared.look(); Report.shared.open(before); showSettings(.report) }
    /// how things are, without anything personal. kinds: also which kinds of buttons are on the page
    func facts(_ kinds: Bool) -> String {
        func sys(_ n: String) -> String { var c = 0; sysctlbyname(n, nil, &c, nil, 0); var b = [CChar](repeating: 0, count: max(c, 1)); sysctlbyname(n, &b, &c, nil, 0); return String(cString: b) }
        func yes(_ b: Bool) -> String { b ? "yes" : "no" }
        let i = ProcessInfo.processInfo, c = deck.connections, w = deck.now.wall, all = Set(Kind.list.flatMap(\.1).map(\.id) + ["plugin"])
        var l = ["Liquid Deck \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "test") (\(FileManager.default.fileExists(atPath: Bundle.main.bundlePath + "/Contents/Helpers/node") ? "download" : "own build")), macOS \(i.operatingSystemVersionString.replacingOccurrences(of: "Version ", with: "")), \(sys("hw.model")), \(sys("machdep.cpu.brand_string")), \(i.physicalMemory >> 30) GB",
                 "\(Board.now.name): \(status)\(sleeping || resting ? " (dark)" : saving ? " (screensaver)" : ""), \(layout.layout.pages.count) pages, \(plugins.installed.count) plugins",
                 "Accessibility \(yes(AXIsProcessTrusted())), Input Monitoring \(yes(IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted))",
                 "Spotify login \(c.spotify), usage \(yes(c.usage)), usage check \(yes(c.check)), Claude messages \(yes(c.messages)), add-ons \(AddOn.all.count), Wave Link \(c.wave), Apple Music \(c.music), Cider \(c.cider)",
                 "Performance \(Prefs.shared.power.rawValue), low power \(Power.shared.why?.rawValue ?? "no"), 3D \(yes(Tilt.works)), live glass \(yes(room?.live == true)), wallpaper \(Walls.builtIn.contains { $0.0 == w } ? w : Walls.moving(w) != nil ? "own, moves" : "own")"]
        if kinds { l.append("Buttons: " + deck.now.slots.prefix(Board.now.keys).map { $0.map { all.contains($0.kind) ? $0.kind : "other" } ?? "-" }.joined(separator: ", ") + ", Infobar " + (BarKind.all.contains { $0.id == deck.now.bar.show } ? deck.now.bar.show : "other")) }
        return l.joined(separator: "\n")
    }
    /// only the app itself: a helper that stops is started again and nobody notices
    func askAboutCrash() {
        let p = Prefs.shared; if FAKE != nil, !FileManager.default.fileExists(atPath: Crash.dir) { return }
        guard let seen = p.crash else { p.crash = Date(); return }                 // crashes from before this version are old news
        guard let c = Crash.all(since: seen.addingTimeInterval(1), Tidy(names: [], own: [])).first(where: \.app) else { return }
        p.crash = c.at
        guard p.ask else { return }
        if FAKE != nil { print("ASKS about \(c.part)") }
        ask(CrashQuestion { [weak self] yes in self?.question?.close(); self?.question = nil; if FAKE != nil { print("ANSWER \(yes)") }; if yes { self?.report() } })
    }
    func ask<V: View>(_ q: V) {
        let w = (FAKE == nil ? NSWindow.self : AwakeWindow.self).init(contentRect: .zero, styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden; w.title = "Liquid Deck"; w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); w.level = .floating
        let v = NSHostingView(rootView: q); v.safeAreaRegions = []
        w.contentView = v; w.setContentSize(v.fittingSize); w.center(); question = w
        (w as? AwakeWindow)?.hideAway(); w.orderFrontRegardless()                   // in front, but the keyboard stays where it is
    }
    @objc func toggleLogin() { studio.refused = !Login.set(!Login.on); if studio.refused { showSettings(.general) } }
    func validateMenuItem(_ i: NSMenuItem) -> Bool {
        switch i.action {
        case #selector(toggleLogin): i.state = Login.on ? .on : .off
        case #selector(cutThis), #selector(copyThis), #selector(deleteThis): if onButtons { return studio.chosen != nil }
        case #selector(pasteThis): if onButtons { return studio.canPaste }
        case #selector(newPage), #selector(newIcon): return !studio.covered
        case #selector(undoChange), #selector(redoChange): return NSApp.keyWindow?.firstResponder is NSTextView || !studio.covered && settings?.isKeyWindow != true          // nothing in the settings belongs to the pages
        case #selector(nextPage), #selector(lastPage), #selector(deletePage): return onPages && layout.layout.pages.count > 1
        case #selector(renamePage): return onPages && !studio.trying
        case #selector(copyPage), #selector(searchButtons): return onPages
        case #selector(duplicateThis): return onButtons && studio.chosen.map(studio.canDuplicate) == true
        default: break
        }
        return true
    }
    func connect() {
        let l: Link, now = present(), fresh = now.first { b in !seen.contains { $0 === b } }
        seen = now
        look(now)
        // the chosen model, or one that was just plugged in. Another one that was there all along stays quiet
        guard let want = now.first(where: { $0 === Board.now }) ?? fresh else { status = App.absent; return }
        func again() { seen.removeAll { $0 === want } }
        if FAKE != nil {
            use(want); let f = FakeDeck(want); fake = f; l = f
        } else {
            switch DeckDevice.open(want) {
            case .ok(let d): use(d.board); l = d
            case .missing: again(); status = App.absent; return
            case .busy: again(); status = "Another program is using the Stream Deck"; return
            case .refused: again(); status = "Not allowed: turn on Liquid Deck under Input Monitoring"; return
            case .failed(let r): again(); status = String(format: "Could not open the Stream Deck (0x%08x)", UInt32(bitPattern: r)); return
            }
        }
        l.onInput = { [weak self] i, d in DispatchQueue.main.async { guard let self, self.woken(d) else { return }; self.deck.byMouse = false; self.deck.input(i, d) } }
        l.onGone = { [weak self, weak l] in DispatchQueue.main.async { if let self, let l, self.link === l { self.lost("unplugged") } } }
        l.onDial = { [weak self] e in DispatchQueue.main.async { guard let self, self.woken() else { return }; self.deck.byMouse = false; self.deck.dial(e) } }
        (l as? DeckDevice)?.start()
        endSaver(show: false); link = l; resting = false; deck.connections.dark = false; used = quietly ? .distantPast : Date(); quietly = false
        painter.attach(l)
        host.start()
        status = "Connected"
    }
    func lost(_ why: String) {
        guard let l = link else { return }
        log("\(Board.now.name) lost: \(why)")
        endSaver(show: false); deck.releaseAll(); painter.detach(logo: false); link = nil; l.close()
        status = App.absent
    }
    func letGo() {
        guard let l = link else { return }
        endSaver(show: false); deck.releaseAll(); painter.detach(logo: true); link = nil; l.close()
    }
    func sleep() { log("Mac goes to sleep"); under = saving || resting && under; endSaver(show: false); deck.releaseAll(); painter.sleep(mac: true); sleeping = true; deck.connections.dark = true }
    func wake() { log("Mac woke up"); sleeping = false; resting = false; deck.connections.dark = false; let u = used; used = Date(); Power.shared.signs.sky = 0; painter.wake(); plugins.wake(); if under { again(u) }; tick() }

    func applicationShouldTerminate(_ s: NSApplication) -> NSApplication.TerminateReply {
        if !quitting { quitting = true; Updates.started(); studio.desk?.flush(); studio.endTour(keep: false); layout.save(); letGo(); host.stop(); plugins.stopAll(); log("quit"); logQ.sync {} }
        return .terminateNow
    }

    // ---------- menu ----------
    func makeMenu() {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "square.grid.2x2.fill", accessibilityDescription: "Liquid Deck")
        let m = NSMenu(); m.delegate = self; item.menu = m
    }
    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        func add(_ t: String, _ a: Selector?, to menu: NSMenu? = nil, tag: Int = 0, on: Bool = false) {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: ""); i.target = self; i.tag = tag; i.state = on ? .on : .off
            (menu ?? m).addItem(i)
        }
        add("Open Liquid Deck…", #selector(showWindow))
        add(status, nil)
        if !AXIsProcessTrusted() { add("Allow Accessibility (for media keys, hotkeys and dictation)…", #selector(openAX)) }
        m.addItem(.separator())
        for (i, p) in layout.layout.pages.enumerated() { add(p.name, #selector(pickPage), tag: i, on: i == deck.page) }
        m.addItem(.separator())
        let b = NSMenu(), now = store.object(forKey: "brightness") as? Int
        for v in [25, 50, 75, 100] { add("\(v) %", #selector(pickBrightness), to: b, tag: v, on: v == now) }
        let bi = NSMenuItem(title: "Brightness", action: nil, keyEquivalent: ""); bi.submenu = b; m.addItem(bi)
        if studio.boards.count > 1 {
            let d = NSMenu(); for b in studio.boards { add(b.name, #selector(pickBoard), to: d, tag: Board.all.firstIndex { $0 === b }!, on: b === Board.now) }
            let di = NSMenuItem(title: "Stream Deck", action: nil, keyEquivalent: ""); di.submenu = d; m.addItem(di)
        }
        add("Restart Engine", #selector(restartEngine))
        add("Settings…", #selector(openSettings))
        add("Connections…", #selector(openConnections))
        add("Import Elgato Profile…", #selector(importElgato))
        add("Install Elgato Plugin…", #selector(installPlugin))
        add("Show Log", #selector(showLog))
        add("Report a Problem…", #selector(report))
        add(Updates.shared.offer.map { "Update to \($0.version)…" } ?? "Check for Updates…", #selector(checkUpdates))
        m.addItem(.separator())
        add("Open at Login", #selector(toggleLogin), on: Login.on)
        if NSWorkspace.shared.urlForApplication(withBundleIdentifier: ELGATO) != nil { add("Switch to Elgato's App", #selector(toElgato)) }
        add("Quit Liquid Deck", #selector(quit))
    }
    @objc func pickPage(_ s: NSMenuItem) { deck.go(to: s.tag) }
    @objc func pickBrightness(_ s: NSMenuItem) { studio.brightness = Double(s.tag); studio.setBrightness(s.tag) }
    @objc func pickBoard(_ s: NSMenuItem) { choose(Board.all[s.tag]) }
    @objc func restartEngine() { host.stop(); if link != nil || window?.isVisible == true { host.start() } }
    @objc func openConnections() { showSettings(.connections) }
    @objc func installPlugin() { showWindow(); studio.choosePlugin() }
    @objc func importElgato() { showWindow(); studio.closeIcon(keep: false); studio.chooseElgatoProfile() }
    @objc func showLog() { Outside.open(URL(fileURLWithPath: BASE + "/app.log")) }
    @objc func openAX() { Outside.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!) }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func toElgato() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: ELGATO) else { return }
        quitting = true; letGo(); host.stop(); log("switching to Elgato's app")
        NSWorkspace.shared.openApplication(at: url, configuration: .init()) { _, _ in DispatchQueue.main.async { NSApp.terminate(nil) } }
    }

    // ---------- simulated deck ----------
    func allClasses(_ v: NSView) -> [String] { v.layoutSubtreeIfNeeded(); return [NSStringFromClass(type(of: v))] + v.subviews.flatMap(allClasses) }
    /// test clicks reach an inactive window only like this. Again after the editor opened: it brings views of its own
    func reachable() {
        let on: @convention(block) (AnyObject, NSEvent?) -> Bool = { _, _ in true }
        for c in ["NSView", "NSScrollView", "NSClipView"] + (window!.contentView.map(allClasses) ?? []) { if let k = NSClassFromString(c) { class_replaceMethod(k, #selector(NSView.acceptsFirstMouse(for:)), imp_implementationWithBlock(on), "B@:@") } }
    }
    /// the window in front: the settings, if they are open
    var top: NSWindow? { settings?.isVisible == true ? settings : window }
    /// what VoiceOver finds in a window: role, name, value and place from the top left. Tests read it without a picture
    func parts(_ w: NSWindow) -> [(role: String, name: String, value: String, at: CGRect, win: NSWindow)] {
        var l: [(role: String, name: String, value: String, at: CGRect, win: NSWindow)] = [], seen = Set<ObjectIdentifier>()
        _ = NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true, with: "AXEnhancedUserInterface")          // SwiftUI builds the list only when somebody listens
        func go(_ o: Any, _ deep: Int, _ w: NSWindow) {
            guard deep < 60, let e = o as? NSObject, seen.insert(ObjectIdentifier(e)).inserted else { return }
            func ask(_ n: String) -> Any? { e.responds(to: Selector(n)) ? e.value(forKey: n) : nil }          // SwiftUI's own parts answer, but don't say that they can
            func text(_ n: String) -> String { switch ask(n) { case let s as NSAttributedString: return s.string; case let s as String: return s; case let n as NSNumber: return n.stringValue; default: return "" } }
            let r = (ask("accessibilityFrame") as? NSValue)?.rectValue ?? .zero, role = text("accessibilityRole"), v = text("accessibilityValue"), name = [text("accessibilityLabel"), text("accessibilityTitle")].first { !$0.isEmpty } ?? ""
            if !name.isEmpty || !v.isEmpty { l.append((role, name, v, CGRect(x: r.minX - w.frame.minX, y: w.frame.maxY - r.maxY, width: r.width, height: r.height), w)) }
            for c in ask("accessibilityChildren") as? [Any] ?? [] { go(c, deep + 1, w) }
        }
        if let v = w.contentView { go(v, 0, w) }
        for b in w.titlebarAccessoryViewControllers { go(b.view, 0, w) }
        for p in w.childWindows ?? [] where p.isVisible { if let v = p.contentView { l.append(("POPOVER", "", "", p.frame, p)); go(v, 0, p) } }
        return l
    }
    func shot(_ name: String) { if let w = top { shoot(w, name) } }
    func shoot(_ w: NSWindow, _ name: String) {
        var code: Int32 = 1
        for i in 0..<4 where code != 0 {          // macOS refuses now and then while the Mac is busy
            if i > 0 { Thread.sleep(forTimeInterval: 0.25) }
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "-o", "-l\(w.windowNumber)", "\(BASE)/\(name).png"]
            try? p.run(); p.waitUntilExit(); code = p.terminationStatus
        }
        print("SHOT \(name) \(code)")
    }
    /// a picture of a panel at a key: in a hidden window of its own, because the real one stays clear in tests
    func still<V: View>(_ view: V, _ size: NSSize, _ name: String) {
        let p = AwakeWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        p.titlebarAppearsTransparent = true; p.titleVisibility = .hidden; p.appearance = NSAppearance(named: .darkAqua); p.backgroundColor = NSColor(white: 0.16, alpha: 1); p.isReleasedWhenClosed = false
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { p.standardWindowButton(b)?.isHidden = true }
        let v = NSHostingView(rootView: view), z = AwakeWindow.zoom
        if z > 1 { v.safeAreaRegions = []; let big = NSSize(width: size.width * z, height: size.height * z), box = NSView(frame: NSRect(origin: .zero, size: big)); p.setContentSize(big); p.contentView = box; box.setBoundsSize(size); v.frame = NSRect(origin: .zero, size: size); box.addSubview(v) } else { p.contentView = v }
        p.hideAway(); p.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { self.shoot(p, name); p.close() }
    }
    /// window points from the top left: x y, or x y x2 y2 for a drag, or every point of a way
    func mouse(_ a: [Double], way: [(Double, Double)]? = nil, lift: Bool = true, in q: NSWindow? = nil) {
        guard let w = q ?? top else { return }
        let h = w.contentView!.bounds.height, b = a.count == 4 ? a : a + a
        let pts: [(Double, Double)] = way ?? (a.count == 2 ? [(a[0], a[1])] : (0...12).map { i in let k = Double(i) / 12; return (b[0] + (b[2] - b[0]) * k, b[1] + (b[3] - b[1]) * k) })
        func send(_ t: NSEvent.EventType, _ p: (Double, Double)) {
            if let e = NSEvent.mouseEvent(with: t, location: NSPoint(x: p.0, y: h - p.1), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { w.sendEvent(e) }
        }
        send(.leftMouseDown, pts[0])
        for (i, p) in pts.enumerated().dropFirst() { DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.02) { send(.leftMouseDragged, p) } }
        if lift { DispatchQueue.main.asyncAfter(deadline: .now() + Double(pts.count) * 0.02 + 0.03) { send(.leftMouseUp, pts.last!) } }
    }
    /// the icon editor
    func icon(_ w: [String]) {
        let rest = w.dropFirst().joined(separator: " "), d = studio.desk
        switch w[0] {
        case "new": studio.openIcon(nil, slot: Int(rest)); DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.reachable() }
        case "open": let a = w[1].split(separator: "@").map(String.init); studio.openIcon(Icons.shared.all.first { $0.name == a[0] }, slot: a.count > 1 ? Int(a[1]) : nil)
        case "done": studio.closeIcon(keep: true)
        case "back": studio.closeIcon(keep: false)
        case "undo": studio.undo()
        case "key": if let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: w.count > 2 ? .shift : [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window!.windowNumber, context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: UInt16(w[1])!) { NSApp.sendEvent(e) }
        case "import": studio.importIcon(URL(fileURLWithPath: rest))
        case "export": studio.exportIcon(URL(fileURLWithPath: rest), picture: rest.hasSuffix(".png"))
        case "add": if w[1] == "picture" { d?.add(picture: URL(fileURLWithPath: w[2])) } else { d?.add(w[1], w[2...].joined(separator: " ")) }
        case "sel": d?.sel = w[1] == "back" ? .back : d!.lines[Int(w[1])!].sel
        case "style": d?.edit { $0.style = w[1] }
        case "glass": d?.edit { $0.glass = w[1] == "on" }
        case "group": d?.group()
        case "remove": d?.remove()
        case "copy": d?.duplicate()
        case "move": let l = d!.lines[Int(w[1])!]; if w[2].hasPrefix("on") { d?.move(l, gap: 0, onto: d!.lines[Int(w[2].dropFirst(2))!].id) } else { d?.move(l, gap: Int(w[2])!, right: w.count > 3) }
        case "layer": if case .layer(let id)? = d?.sel, let v = (try? JSONSerialization.jsonObject(with: Data(rest.utf8))) as? [String: Any] {       // some of its values
            d?.change(layer: id) { l in guard var o = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(l))) as? [String: Any] else { return }; o.merge(v) { $1 }; if let n = try? JSONDecoder().decode(IconLayer.self, from: JSONSerialization.data(withJSONObject: o)) { l = n } } }
        case "part": if let l = d?.lines.first(where: { $0.sel == d?.sel }), let v = (try? JSONSerialization.jsonObject(with: Data(rest.utf8))) as? [String: Any], let id = d?.icon.parts[l.part].id {
            d?.change(part: id) { p in guard var o = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(p))) as? [String: Any] else { return }; o.merge(v) { $1 }; if let n = try? JSONDecoder().decode(IconPart.self, from: JSONSerialization.data(withJSONObject: o)) { p = n } } }
        case "back!": if let f = try? JSONDecoder().decode(Fill.self, from: Data(rest.utf8)) { d?.back { $0 = f } }
        case "show": print("ICON " + (d.map { d in "\(d.icon.name)|\(d.icon.worn.rawValue)|glass=\(d.icon.glass)|undo=\(d.past.count)|sel=\(d.lines.firstIndex { $0.sel == d.sel } ?? -1)|box=\(d.box.map { "\(Int($0.minX.rounded())),\(Int($0.minY.rounded())),\(Int($0.width.rounded())),\(Int($0.height.rounded()))" } ?? "none")|" + d.lines.map { ($0.inside ? ">" : "") + ($0.folder ? "/" : "") + $0.name + ($0.hidden ? "-" : "") }.joined(separator: ",") } ?? "closed"))
        case "list": print("ICONS " + Icons.shared.all.map(\.name).joined(separator: "|") + " on " + deck.now.slots.enumerated().compactMap { i, k in k.flatMap(Icons.worn).map { "\(i):" + (Icons.shared.icon($0)?.name ?? "gone") } }.joined(separator: "|"))
        case "delete": if let i = Icons.shared.all.first(where: { $0.name == rest }) { studio.deleteIcon(i) }
        default: print("? icon", w)
        }
    }
    func listenForTestCommands() {
        setvbuf(stdout, nil, _IONBF, 0); Dial.test = []; AwakeWindow.hidePopovers()
        Thread.detachNewThread {
            while let line = readLine() {
                let w = line.split(separator: " ").map(String.init)
                // on a busy Mac the answer about an update comes later than a test looks: wait for it, but not forever
                if w.first == "update" { for _ in 0..<200 { if DispatchQueue.main.sync(execute: { !Updates.shared.busy }) { break }; usleep(50_000) } }
                DispatchQueue.main.async { [self] in
                    switch w.first {
                    case "down": fake?.onInput?(Int(w[1])!, true)
                    case "up": fake?.onInput?(Int(w[1])!, false)
                    case "press": fake?.onInput?(Int(w[1])!, true); fake?.onInput?(Int(w[1])!, false)          // in one step: on a busy Mac down and up can lie so far apart that it counts as holding
                    case "snap": fake?.snap("\(BASE)/\(w[1]).png")
                    case "turn": var p = [UInt8](repeating: 0, count: 14); p[0] = 1; p[1] = 3; p[2] = UInt8(Board.now.dials + 1); p[4] = 1; p[5 + Int(w[1])!] = UInt8(bitPattern: Int8(w[2])!); fake?.report(p)
                    case "push", "pull": var p = [UInt8](repeating: 0, count: 14); p[0] = 1; p[1] = 3; p[2] = UInt8(Board.now.dials + 1); if w[0] == "push" { p[5 + Int(w[1])!] = 1 }; fake?.report(p)
                    case "tap": fake?.report([1, 2, 10, 0, 1, 0] + le(Int(w[1])!) + le(50))
                    case "flick": fake?.report([1, 2, 14, 0, 3, 0] + le(Int(w[1])!) + le(50) + le(Int(w[2])!) + le(50))
                    case "heard": deck.knobs.heard((try? JSONSerialization.jsonObject(with: Data(w[1...].joined(separator: " ").utf8))) as? [String: Any] ?? [:])
                    case "strip": print("STRIP " + deck.knobs.faces(layout.layout, deck.now).map { "\($0.kind)|\($0.text)|\($0.title)|\($0.sub)|\(String(format: "%.2f", $0.grow))|\($0.here ? "here" : "")|\(String(format: "%.2f", $0.loud))" }.joined(separator: ";"))
                    case "unplug": unplugged = true; fake?.onGone?()
                    case "plug": unplugged = false; tick()
                    case "board": plugged = .of(w[1]); fake?.onGone?(); tick()         // unplug this one, plug in another model
                    case "choose": studio.choose(.of(w[1]))
                    case "forget": studio.forget(.of(w[1]))
                    case "decks": showSettings(.deck)
                    case "settings!": showSettings(w.count > 1 ? Topic(rawValue: w[1])! : .general)
                    case "main": settings?.close()                                  // back to the main window
                    case "redo": studio.redo()
                    case "type!": print("TYPED \(press(UInt16(w[1])!, []))")           // a key by its code
                    case "cut": studio.cut()
                    case "copy": studio.copy()
                    case "paste": studio.paste(at: w.count > 1 ? Int(w[1]) : nil)
                    case "duplicate": studio.duplicate()
                    case "told": print("TOLD \(studio.saying?.text ?? "-")")
                    case "nextpage": nextPage()
                    case "search!": searchButtons()
                    case "receive!": print("RECEIVE \(studio.receive(w[2...].map { URL(fileURLWithPath: $0) }, at: Int(w[1])))")          // several at once
                    case "filling": studio.filling = Int(w[1])
                    case "fill!": let i = Int(w[1])!; studio.fill(i, w[2].hasPrefix("/") ? Kind.app("App", w[2]) : Kind.all[w[2]]!.make())
                    case "found": print("FOUND " + studio.found(w.dropFirst().joined(separator: " ")).flatMap(\.1).map(\.id).joined(separator: ","))
                    case "suggested": print("SUGGESTED " + studio.suggested(5).map(\.id).joined(separator: ",") + " recent=" + studio.recent(5).map(\.id).joined(separator: ","))
                    case "receive": print("RECEIVE \(studio.receive(w[2].hasPrefix("/") || w[2].hasPrefix("tests") ? URL(fileURLWithPath: w[2...].joined(separator: " ")) : URL(string: w[2])!, at: Int(w[1])))")
                    case "newpage": if w.count > 1 { studio.addPage(Starter.all.first { $0.id == w[1] }!) } else { studio.addPage() }
                    case "movepage": studio.movePage(Int(w[1])!, to: Int(w[2])!)
                    case "rename": studio.rename(studio.store.layout.pages[Int(w[1])!].id, w[2...].joined(separator: " "))
                    case "dropage": studio.deletePage(Int(w[1]))
                    case "send!": let i = Int(w[1])!; if let k = studio.page.own(i) { studio.send(Drag(key: k, from: i, at: .zero), to: Int(w[2])!) }
                    case "welcome": if w.count > 1, w[1] == "begin" { studio.begin(everyday: w[2] == "yes", Starter.all.filter { w[3...].contains($0.id) }) } else { studio.fresh = w.count > 2; studio.showWelcome(); studio.welcome = w.count > 1 ? Int(w[1]) : 0 }
                    case "pages": print("PAGES at=\(studio.pageIndex) " + layout.layout.pages.map { p in "\(p.name):" + p.slots.prefix(Board.now.keys).map { $0?.kind ?? "-" }.joined(separator: ",") }.joined(separator: " | ") + " redo=\(layout.future.count)")
                    case "parts": for p in top.map(parts) ?? [] { print("PART \(p.role)|\(p.name)|\(p.value.replacingOccurrences(of: "\n", with: " "))|\(Int(p.at.minX)),\(Int(p.at.minY)) \(Int(p.at.width))x\(Int(p.at.height))") }; print("PARTS end")
                    case "typing": print("TYPING \(window?.typing == true)")          // does a text field have the keyboard?
                    case "picker":                                                   // the panel of an empty key in a hidden window, a picture of the real one would be clear
                        still(KeyPicker(s: studio, slot: Int(w[1])!).ignoresSafeArea(), NSSize(width: 366, height: 432), w[2])
                    case "icons!": let i = Int(w[1])!          // the picker for the icon of a key, the same way: icons! KEY NAME, then what is searched for
                        if let k = studio.page.own(i) { let v = IconPicker(key: k, s: studio, slot: i, q: w[3...].joined(separator: " ")) { _ in }.foregroundStyle(.white).ignoresSafeArea(); let h = NSHostingView(rootView: v); h.safeAreaRegions = []; still(v, h.fittingSize, w[2]) }
                    case "pack": switch w[1] {                  // icon packs: list, add FILE, open NAME, find WORDS, remove, wear KEY NAME
                        case "list": Packs.shared.load { print("PACKS " + Packs.shared.all.map { "\($0.name):\($0.icons.count):\($0.author):\($0.mine ? "mine" : "elgato")\($0.locked ? ":locked" : "")\($0.terms == nil ? "" : ":license")" }.joined(separator: "|") + " tab=\(Packs.shared.all.first { $0.id == Packs.shared.tab }?.name ?? "symbols")") }
                        case "add": studio.addPack(URL(fileURLWithPath: w[2...].joined(separator: " ")))
                        case "open": let n = w[2...].joined(separator: " "); Packs.shared.load { Packs.shared.tab = Packs.shared.all.first { $0.name == n }?.id ?? "" }
                        case "find": let t = DispatchTime.now().uptimeNanoseconds, l = Packs.shared.all.first { $0.id == Packs.shared.tab }?.find(w[2...].joined(separator: " ")) ?? []; print("FOUND \(l.count) " + l.prefix(4).map(\.name).joined(separator: ",") + " ms=\((DispatchTime.now().uptimeNanoseconds - t) / 1_000_000)")
                        case "remove": if let p = Packs.shared.all.first(where: { $0.id == Packs.shared.tab }) { studio.removePack(p) }
                        case "fits": print("FITS \((w[2] as NSString).lastPathComponent) \(Packs.fits(w[2]))")
                        case "worn": let k = studio.page.own(Int(w[2])!); print("WORN \(w[2]) own=\(k?.icon.map(Pictures.isOwn) == true) glass=\(k?.icon.flatMap(Pictures.glass) != nil) full=\(k?.original == true) there=\(k?.icon.map { FileManager.default.fileExists(atPath: $0) } == true)")
                        default: let l = Packs.shared.all.first { $0.id == Packs.shared.tab }?.icons ?? []; if let i = l.first(where: { $0.name == w[3...].joined(separator: " ").replacingOccurrences(of: " full", with: "") }) { studio.wear(i, fill: w.last == "full", on: Int(w[2])!) } else { print("NO ICON") }
                        }
                    case "shown": for i in (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []) where i[kCGWindowOwnerPID as String] as? Int32 == getpid() { let b = i[kCGWindowBounds as String] as? [String: Any] ?? [:]; print("SHOWN \(b["X"] ?? 0),\(b["Y"] ?? 0) \(b["Width"] ?? 0)x\(b["Height"] ?? 0) alpha=\(i[kCGWindowAlpha as String] ?? "")") }          // which of our windows somebody could see
                    case "push!": let n = w.dropFirst().joined(separator: " "), l = top.map(parts) ?? []          // a click in the middle of what has this name
                        if let p = l.first(where: { $0.name == n && $0.role == "AXButton" }) ?? l.first(where: { $0.name == n || $0.value == n }) ?? l.first(where: { $0.name.hasPrefix(n) }) { mouse([p.at.midX, p.at.midY], in: p.win) } else { print("NOT THERE \(n)") }
                    case "missing": print("MISSING " + studio.unfinished.map { "\($0.0)" }.joined(separator: ","))
                    case "report": report()
                    case "words": Report.shared.words = w[1...].joined(separator: " ").replacingOccurrences(of: "|", with: "\n")
                    case "include": if w[1] == "picture" { Report.shared.picture = w[2] == "on"; Report.shared.takePicture() } else { Report.shared.kinds = w[2] == "on" }
                    case "send": let r = Report.shared, u = r.link.absoluteString; r.send(); try? u.write(toFile: "\(BASE)/link-\(w[1]).txt", atomically: true, encoding: .utf8)
                        try? r.issue.write(toFile: "\(BASE)/issue-\(w[1]).txt", atomically: true, encoding: .utf8); print("REPORT \(w[1]) link=\(u.count) files=\(r.files.map(\.lastPathComponent).joined(separator: "|")) crashes=\(r.crashes.count)")
                    case "answer": if let q = question { shoot(q, "question"); let h = q.contentView!.bounds.height; mouse([w[1] == "yes" ? 198 : 72, h - 33], in: q) }
                    case "power": Prefs.shared.power = Power.Mode(rawValue: w[1])!
                    case "prefer": switch w[1] { case "battery": Prefs.shared.battery = w[2] == "on"; case "solid": Prefs.shared.solid = w[2] == "on"; default: Prefs.shared.rest = Int(w[2])! }
                    case "sign": let v = Double(w[2])!; switch w[1] { case "saving": Power.shared.signs.saving = v > 0; case "hot": Power.shared.signs.hot = v > 0; case "battery": Power.shared.signs.battery = v > 0; case "sky": Power.shared.signs.sky = v; case "light": Power.shared.signs.light = v; default: Power.shared.signs.frame = v }
                    case "update": let u = Updates.shared
                        switch w[1] { case "check": u.check(); case "install": u.install(); case "fetch": u.install(alone: true); case "since": u.pretend(days: Double(w[2])!); case "doubt": u.doubt(); case "auto": Prefs.shared.updates = true; Prefs.shared.alone = w[2] == "on"; case "told": u.told(); case "later": u.later(); case "betas": u.betas(w[2] == "on")
                        default: print("UPDATE \(w[1]) state=\({ switch u.state { case .quiet: return "quiet"; case .checking: return "checking"; case .latest: return "latest"; case .found: return "found"; case .loading: return "loading"; case .installing: return "installing"; case .failed: return "failed" } }()) offer=\(u.offer?.version ?? "-") beta=\(u.beta) chip=\(u.shown) undone=\(u.undone ?? "-") auto=\(Prefs.shared.updates.map(String.init) ?? "-") due=\(u.due.map { $0 <= Date() ? "now" : "later" } ?? "-") did=\(Prefs.shared.did.map { $0.version + ($0.undone == true ? " undone" : "") } ?? "-") dark=\(resting) news=\(studio.covered)") }
                    case "measure": Power.most = Double(w[1])!; measure()
                    case "powered": print("POWER \(Power.shared.why?.rawValue ?? "full") solid=\(Tilt.works) frames=\(Motion.shared.frames) dark=\(resting) rest=\(Prefs.shared.rest)")
                    case "spoke": deck.spoke = Date(timeIntervalSinceNow: -Double(w[1])!)          // dictation began so many seconds ago
                    case "away": idle = Double(w[1])!; used = Date(timeIntervalSinceNow: -idle!); tick()
                    case "unused": idle = Double(w[1])!; used = Date(timeIntervalSinceNow: -Double(w[2])!); tick()          // seconds the Mac, and the deck, were not used
                    case "locked": shutIn = w[1] == "on"; tick()
                    case "theme": switch w[1] {               // theme ID [all], theme off [all], theme note (remembers how everything is), theme look
                        case "note": noted = layout.layout
                        case "look": print("THEME worn=\(Theme.worn(studio.page, layout.layout)?.id ?? "-") same=\(noted == layout.layout) voice=\(layout.layout.look(studio.page, nil).voice)")
                        default: studio.wear(Theme.all.first { $0.id == w[1] }, everywhere: w.count > 2) }
                    case "gallery": let v = ThemeGallery(s: studio).ignoresSafeArea(), h = NSHostingView(rootView: v); h.safeAreaRegions = []; still(v, h.fittingSize, w[1])
                    case "tour": switch w[1] { case "ask": studio.showTour(); case "begin": studio.beginTour(); case "to": studio.step(to: Int(w[2])!); case "end": studio.endTour(keep: w[2] == "keep"); default: print("TOUR step=\(studio.tour.map { TourStep.all.indices.contains($0) ? TourStep.all[$0].id : "\($0)" } ?? "-") of=\(TourStep.all.count) done=\(studio.tour.map { TourStep.all.indices.contains($0) && TourStep.all[$0].done(studio, studio.tourWas) } ?? false) pages=\(studio.store.layout.pages.count) page=\(studio.page.name) tint=\(studio.page.glass?.tint ?? "-") icon=\(studio.page.slots.compactMap { $0?.color }.first ?? "-")") }
                    case "help": studio.asked = w.dropFirst().joined(separator: " "); studio.answer = Answer.found(studio.asked).first?.id; print("HELP \(Answer.found(studio.asked).map(\.id).joined(separator: " "))")
                    case "saver": switch w[1] {                    // saver clock 5: this one, after 5 minutes; none, now, stop, look
                        case "when": Prefs.shared.saverStart = SaverStart(rawValue: w[2])!
                        case "stays": Prefs.shared.saverStays = w[2] == "on"
                        case "now": studio.preview(true)
                        case "stop": studio.preview(false)
                        case "adjust": studio.adjusting = w[2] == "on"
                        case "set": let k = Prefs.shared.saver!; var l = Prefs.shared.look(k)          // saver set frost 0.5, saver set tint #ff9f0a, saver set date off, saver set reset
                            switch w[2] {
                            case "reset": l = SaverLook()
                            case "tint": l.tint = w[3]
                            case "tintAmount": l.tintAmount = Double(w[3])
                            case "colors": l.colors = w[3]
                            case "date": l.date = w[3] == "on"
                            case "branch": l.branch = w[3] == "on"
                            case "petals": l.petals = w[3] == "on" ? true : nil
                            case "mosaic": l.mosaic = w[3] == "on" ? true : nil
                            default: l[keyPath: SaverLook.parts(k).first { $0.id == w[2] }!.key] = Double(w[3])
                            }
                            Prefs.shared.wear(k, l)
                        case "add": studio.use(saver: w[2] == "again" ? OwnSavers.video(Prefs.shared.saver!)! : URL(fileURLWithPath: w[2...].joined(separator: " "))) {       // again: the video that runs, as a new file
                            print("ADDED \($0 ?? "nothing") video=\($0.flatMap(OwnSavers.video) != nil) all=\(self.studio.savers.count)") }
                        case "forget": studio.forget(saver: Prefs.shared.saver ?? ""); print("FORGOT all=\(studio.savers.count) saver=\(Prefs.shared.saver ?? "-")")
                        case "look": let s = Saver.shared; print("SAVER \(s?.running ?? "-") frames=\(s?.frames ?? 0) sent=\(s?.sent ?? 0) ms=\(String(format: "%.1f", (s?.times.sorted() ?? []).dropFirst((s?.times.count ?? 0) / 2).first ?? 0)) mirrors=\(s?.mirrors ?? 0) face=\(s?.face != nil) dark=\(resting)")
                        default: Prefs.shared.saver = w[1] == "none" ? nil : w[1]; if w.count > 2 { Prefs.shared.saverAfter = Int(w[2])! }
                    }
                    case "bright": studio.brightness = Double(w[1])!; studio.setBrightness(Int(w[1])!)
                    case "nap": print("NAP \(fake?.nap ?? -1) bright=\(fake?.bright ?? -1) hint=\(studio.stuck)")
                    case "mute": FakeDeck.mute = w[1] == "on"
                    case "try": studio.trying = w[1] == "on"
                    case "tilt": print("TILT \(String(format: "%.2f", Tilt.seen)) yaw=\(Int(Tilt.pose.yaw.rounded())) pitch=\(Int(Tilt.pose.pitch.rounded()))")
                    case "at" where w[1].hasPrefix("d"): let p = studio.middle(of: Int(w[1].dropFirst())!); mouse([p.x, p.y])          // a dial where it is in space
                    case "at" where w[1].hasPrefix("s"): let b = Board.now, k = studio.neo.width / b.face.width, r = Studio.rect(b.bar), p = Tilt.shown(CGPoint(x: r.minX + r.width * (Double(w[1].dropFirst())! + 0.5) / Double(b.dials), y: r.midY), b, z: 0); mouse([studio.neo.minX + p.x * k, studio.neo.minY + p.y * k])          // its field on the touch strip
                    case "around": let c = studio.middle(of: Int(w[1])!), r = Solid.dial * Board.now.mm * studio.neo.width / Board.now.face.width * 0.6; mouse([], way: (0...12).map { let a = Double(w[2])! * Double($0) / 12 * .pi / 180; return (c.x + r * cos(a), c.y + r * sin(a)) })          // drag around a dial: which one, degrees
                    case "at": let i = Int(w[1])!, b = Board.now, k = studio.neo.width / b.face.width, r = i < b.keys ? Studio.rect(i) : CGRect(x: b.pad.x + (i == b.keys ? 51 : 429), y: b.pad.y + 291, width: 0, height: 0), p = Tilt.shown(CGPoint(x: r.midX, y: r.midY), b); mouse([studio.neo.minX + p.x * k, studio.neo.minY + p.y * k])       // click a key where it is in space
                    case "gpu": let z = Double(w[1])!, q = CGSize(width: 1078 * z, height: 786 * z); Render.shared?.time(q, light: false) { a in Render.shared?.time(q, light: true) { print(String(format: "GPU full %.2f light %.2f ms", a, $0)) } }
                    case "sleep": sleep()
                    case "wake": wake()
                    case "window": showWindow()
                    case "shot": shot(w[1])
                    case "film": if w[1] == "stop" { print("FILM " + (record?.stop() ?? "nothing")); record = nil } else { record = window.flatMap { Record($0, "\(BASE)/\(w[1]).mov") } }          // film NAME, later film stop
                    case "swing": let q = w.dropFirst().map { Double($0)! }, n = Int(q[2] * 60); Tilt.grab()          // turns the deck in Try as if dragged: x y seconds. With NEO_ZOOM the mouse doesn't reach it
                        for i in 0...n { DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) / 60) { let k = Double(i) / Double(n), e = k * k * (3 - 2 * k); Tilt.drag(CGSize(width: q[0] * e, height: q[1] * e), free: false) } }
                    case "close": window?.close(); settings?.close()
                    case "size": window?.setContentSize(NSSize(width: Double(w[1])!, height: Double(w[2])!))
                    case "tall": settings?.setContentSize(NSSize(width: 780, height: Double(w[1])!))          // the settings, so that a long panel fits into one picture
                    case "hold": let q = w.dropFirst().map { Double($0)! }; mouse(q, lift: false)
                    case "optdrag": Dial.test = .option; mouse(w.dropFirst().map { Double($0)! }); DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { Dial.test = [] }
                    case "over": let c = window!.contentView!; var v = c.superview!.hitTest(NSPoint(x: Double(w[1])!, y: c.superview!.bounds.height - Double(w[2])!)), l: [String] = []; while let x = v { l.append("\(type(of: x)) \(x.convert(x.bounds, to: nil))"); v = x.superview }; print("OVER " + l.joined(separator: " < "))
                    case "click", "drag": mouse(w.dropFirst().map { Double($0)! })
                    case "front": front(w[1])
                    case "state": print("STATE page=\(deck.page) pick=\(studio.pick) slots=\(studio.page.slots.map { $0?.kind ?? "-" }.joined(separator: ",")) undo=\(layout.past.count) glass=\(layout.layout.glass.map { "bend \($0.bend) round \($0.round) frost \($0.frost) size \($0.size)" } ?? "standard") brightness=\(studio.brightness) wall=\(studio.page.wall) suns=\(layout.layout.suns?.count ?? 0) board=\(Board.now.id) linked=\(link != nil) stuck=\(studio.stuck) mine=\(studio.boards.map(\.id).joined(separator: "+"))")
                    case "scene": let i = layout.layout.scene(deck.now, Int(w[1])!, faces, alive); let r = SceneLayer.body(i); print("SCENE \(w[1]) hidden=\(i.hidden) near=\(i.near.count) lift=\(i.pane.lift) glass=\(i.glass) icon=\(i.icon != nil) side=\(String(format: "%.2f", r.width)) round=\(String(format: "%.4f", SceneLayer.radius(i, r) / r.width)) badge=\(i.badge)")
                    case "blind": GlassRoom.blind = w[1] == "1"
                    case "room": room?.photo("\(BASE)/\(w[1]).png")
                    case "type": for c in w[1] { for d in [NSEvent.EventType.keyDown, .keyUp] { if let e = NSEvent.keyEvent(with: d, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window!.windowNumber, context: nil, characters: c == "/" ? "\r" : String(c), charactersIgnoringModifiers: c == "/" ? "\r" : String(c), isARepeat: false, keyCode: c == "/" ? 36 : 0) { window?.sendEvent(e) } } }     // "/" = Return
                    case "pageglass": let g = try? JSONDecoder().decode(GlassLook.self, from: Data(w[1...].joined(separator: " ").utf8)); studio.edit { $0.glass = g; $0.touch.still = true; $0.bar.show = "text"; $0.bar.text = "Hallo"; $0.bar.volume = false; $0.wall = "std-dusk"; $0.name = "Test" }
                    case "touch": layout.edit { l in for i in l.pages.indices { l.pages[i].touch.color = w[1] }; l.lights = 0.4 }
                    case "save": layout.saveNow()
                    case "saved": print("SAVED \(layout.state) \(layout.count)")
                    case "bar": studio.setBar(w[1])
                    case "bartext": studio.edit { $0.bar.text = w[1...].joined(separator: " ") }
                    case "undo": studio.undo()
                    case "glass": let g = try? JSONDecoder().decode(GlassLook.self, from: Data(w[1...].joined(separator: " ").utf8)); layout.edit { $0.glass = g }
                    case "times": let t = (room?.times ?? []).sorted(); if !t.isEmpty { print("TIMES n=\(t.count) median=\(Int(t[t.count / 2] * 1000)) p95=\(Int(t[t.count * 95 / 100] * 1000)) max=\(Int(t.last! * 1000)) ms") }
                    case "album": alive.album = w[1]; moved()
                    case "voice": alive.voice = Double(w[1])!; moved()
                    case "connections": showSettings(.connections)
                    case "pick!": studio.setUp(Int(w[1])!)
                    case "claude": deck.connections.claude(w[1], w[2] == "on")
                    case "addon": if w.count > 3 { deck.connections.addon(w[1], option: w[2], w[3] == "on") } else { deck.connections.addon(w[1], w[2] == "on") }       // the switch of an add-on, or what can be chosen: addon axolotl stay on
                    case "check": deck.connections.check = w[1] == "on"
                    case "wave": deck.connections.useWave = w[1] == "on"
                    case "songs": if w[1] == "music" { deck.connections.useMusic = w[2] == "on" } else { deck.connections.useCider = w[2] == "on" }
                    case "token": deck.connections.ciderToken = w.count > 1 ? w[1] : ""
                    case "players": let c = deck.connections; print("PLAYERS music=\(c.music) cider=\(c.cider)")
                    case "levels": deck.connections.levels = w[1] == "on"
                    case "channels": let c = deck.connections; print("CHANNELS \(c.wave) " + c.channels.map(\.name).joined(separator: ","))
                    case "knob": if w[2] == "wave" { studio.setWaveDial(Int(w[1])!) } else { studio.setDial(Int(w[1])!, w[2], name: w.count > 3 ? w[3...].joined(separator: " ") : nil) }
                    case "hear": deck.connections.send("neoHear", ["text": w[1...].map { $0 == "-" ? "" : $0 }.joined(separator: "\t")])       // what another program on this Mac would say to an add-on: hear sample one
                    case "connected": let c = deck.connections; print("CONNECTED spotify=\(c.spotify) usage=\(c.usage) messages=\(c.messages) addons=\(c.addons.filter { $0.value.on }.keys.sorted().joined(separator: ",")) error=\(c.error)")
                    case "dress": let l = (try? JSONDecoder().decode(KnobLook.self, from: Data(w[2...].joined(separator: " ").utf8))) ?? KnobLook(); studio.dress(dial: w[1] == "all" ? 0 : Int(w[1])!, everywhere: w[1] == "all") { $0 = l }          // dress 0 {"bar":"big"}
                    case "fit": let q = w.dropFirst().map { Double($0)! }, r = { (n: Int) in CGRect(x: q[n], y: q[n + 1], width: q[n + 2], height: q[n + 3]) }, o = Screens.fit(r(0), r(4), r(8)); print("FIT \(Int(o.minX)),\(Int(o.minY)) \(Int(o.width))x\(Int(o.height))")          // a window, the room it is in, the new room
                    case "goal": let l = [("a", 0.0, 1000.0), ("b", 1000, 1500), ("c", -800, 800)].map { Screens.Place(id: $0.0, name: "", frame: CGRect(x: $0.1, y: 0, width: $0.2, height: 900), room: .zero) }; print("GOAL " + (Screens.goal(CGRect(x: Double(w[1])!, y: 100, width: 400, height: 300), l, w[2]).map { $0.from.id + ">" + $0.to.id } ?? "-"))
                    case "opt": let i = Int(w[1])!; studio.editKey(i) { $0.opts = ($0.opts ?? [:]).merging([w[2]: w[3...].joined(separator: " ")]) { $1 } }
                    case "handed": Apps.shared.test(handed: w[1] == "none" ? nil : w[1], w.count > 2 ? w[2] : "")
                    case "wall": studio.edit { $0.wall = w[1] }
                    case "ownsun": studio.ownSun()
                    case "motion": let m = Motion.shared, t = m.times.sorted(); print("MOTION wall=\(m.wall ?? "none") frames=\(m.frames) held=\(m.held) draw median=\(t.isEmpty ? 0 : Int(t[t.count / 2])) max=\(Int(t.last ?? 0)) ms room median=\(room.map { r in let x = r.times.sorted(); return x.isEmpty ? 0 : Int(x[x.count / 2] * 1000) } ?? -1) ms")
                    case "skies":          // the Living Sky through a day in one picture
                        let sky = LivingSky(), states: [(Double, Bool, Double)] = [(-14.0, true, 0.0), (-3, true, 0.02), (14, true, 0.2), (55, true, 0.5), (12, false, 0.82), (1, false, 0.97)]
                        let fs = states.map { sky.frame(.neo, k: Motion.k, at: 30, LivingSky.State(height: $0.0, morning: $0.1, across: $0.2)) }
                        let fw = fs[0].width, fh = fs[0].height, g = Glass.context(fw * 2, fh * 3)
                        for (n, f) in fs.enumerated() { g.draw(f, in: CGRect(x: n % 2 * fw, y: (2 - n / 2) * fh, width: fw, height: fh)) }
                        Glass.save(g.makeImage()!, w[1]); print("SKIES")
                    case "walls": print("WALLS \(Walls.builtIn.map(\.0) + studio.photos) folder=\(Walls.folder(studio.page.wall))")
                    case "sun": let f = ISO8601DateFormatter(); Walls.place = [Double(w[1])!, Double(w[2])!]; print("SUN", w[3], Walls.phase(f.date(from: w[3])!)); Walls.place = layout.layout.place
                    case "photo": let t = Date(); studio.use(photo: URL(fileURLWithPath: w[1...].joined(separator: " "))) { [self] in print("PHOTO \($0 ?? "nothing") moves=\($0.map { Walls.moving($0) != nil } ?? false) clip=\($0.flatMap(Walls.clip).map { "\(Int($0.fps)) \(Int($0.light)) \($0.fade)" } ?? "-") all=\(studio.photos.count) in \(Int(-t.timeIntervalSinceNow * 1000)) ms"); if let id = $0 { studio.edit { $0.wall = id } } }
                    case "page": deck.go(to: Int(w[1])!)
                    case "pick": studio.pick = w[1] == "bar" ? .bar : w[1] == "touch" ? .touch : w[1] == "page" ? .page : w[1] == "dial" ? .dial(Int(w[2])!) : .key(Int(w[1])!); studio.tab = w.count > 2 ? Int(w[2])! : 0
                    case "key": let i = Int(w[1])!, d = Data(w[2...].joined(separator: " ").utf8); studio.edit { $0.slots[i] = try? JSONDecoder().decode(Key.self, from: d) }
                    case "picture": let i = Int(w[1])!; if let p = Pictures.add(URL(fileURLWithPath: w[2])) { studio.editKey(i) { $0.icon = p; $0.original = w.count > 3 ? true : nil }; print("PICTURE \(i) glass=\(Pictures.glass(p) != nil)") } else { print("PICTURE \(i) unreadable") }
                    case "plugin": let r = plugins.install(URL(fileURLWithPath: w[1]), ask: false); print("PLUGIN \(r?.uuid ?? "none") actions=\(r?.actions.count ?? 0) locked=\(plugins.locked)")
                    case "manifest": let p = Plugin.read(w[1...].joined(separator: " ")); print("MANIFEST \(p?.uuid ?? "none") code=\(p.map { ($0.code as NSString?)?.lastPathComponent ?? "-" } ?? "-") html=\(p?.html ?? false) actions=\(p?.actions.map(\.name).joined(separator: "|") ?? "")")
                    case "faces": print("FACES " + (0..<Board.now.keys).compactMap { i in deck.now.key(i).flatMap { k in k.kind == "plugin" ? "\(i):" + (plugins.face("p\(deck.now.id)-\(i)", k).title ?? "-") : nil } }.joined(separator: " "))
                    case "settings": print("SETTINGS " + (deck.now.key(Int(w[1])!)?.opts?["settings"] ?? "-"))
                    case "import": studio.importElgato(URL(fileURLWithPath: w[1...].joined(separator: " ")))
                    case "icon": icon(Array(w.dropFirst()))
                    case "hit": let v = window!.contentView!, h = v.superview!.hitTest(NSPoint(x: Double(w[1])!, y: v.bounds.height - Double(w[2])!)); var c: NSView? = h, o: [String] = []; while let x = c { o.append(NSStringFromClass(type(of: x)).suffix(60) + "\(Int(x.frame.width))x\(Int(x.frame.height))"); c = x.superview }; print("HIT", o.joined(separator: " < "))
                    case "quit": NSApp.terminate(nil)
                    default: print("?", line)
                    }
                }
            }
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}

Board.now = .of(FAKE != nil ? ENV["NEO_BOARD"] : UserDefaults.standard.string(forKey: "board"))        // the last one used
let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
