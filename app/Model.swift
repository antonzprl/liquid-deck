// What is on the deck: pages, buttons, actions. Saved in layout.json, edited in the window, shown by Deck.
import AppKit

/// something a press can do; kind "default" = what the button does by itself
struct Act: Codable, Equatable {
    var kind = "none", value = "", name = "", code = 0, mods: UInt = 0
    var steps: [Act]?
    var body: String?                                         // web request: what is sent with POST and PUT
}
struct Key: Codable, Equatable {
    var kind: String
    var icon, color, tint, label: String?
    var press, hold, double: Act?
    var opts: [String: String]?
    var glass: GlassLook?                                     // own glass; nil = like the page
    var labelAt, labelColor: String?                          // name: "top", "middle" (only the name), "none" (a button of Wave Link without the name of its channel) or nil = bottom; its colour
    var labelSize: Double?                                    // points on a 144 px key; nil = 17
    var ofWave: Bool { kind == "wave" || kind == "waveapp" }   // belongs to a channel of Wave Link
    var original: Bool?                                       // your own picture as it is, filling the key; nil = on glass. A button that opens an app: false = no app icon as the key
    var appLook: AppLook?                                     // that app icon as Dark, Clear or Tinted; nil = as this Mac shows it
    var bare: KeyBare?                                       // how it looked before its page got a theme
}
struct Bar: Codable, Equatable { var show = "auto", dictation = true, volume = true, text: String? }
struct Touch: Codable, Equatable { var left: Act?, right: Act?, color = "red", rec = true
    var still: Bool?                                          // no longer used (the lights stopped drifting in 2.12.2), kept so old files load
    var flat: Bool?                                           // with color "match": true = one color per light instead of a gradient along it
}
struct Page: Codable, Equatable, Identifiable {
    var id: Int, name: String, wall: String
    var slots: [Key?] = Array(repeating: nil, count: Board.now.keys)       // row by row; the volume sits in the upper key of a pair and covers the one below
    var bar = Bar(), touch = Touch()
    var glass: GlassLook?                                     // nil = like everything else
    var dials: [Knob]?                                        // what the dials do; nil = the standard ones
    var app: String?, appName: String?                        // opens by itself with this app (bundle id)
    var practice: Bool?                                      // the page of the tutorial: it only stays if you keep it
    var bare: PageBare?                                      // the theme it got, and how it looked before

    /// the button that starts at this key; nil too for keys only the previous model had, the window may still ask for them once
    func own(_ i: Int) -> Key? { slots.indices.contains(i) ? slots[i] : nil }
    func top(_ i: Int) -> Int { let n = Board.now.cols; return i >= n && i < slots.count && slots[i - n].map { Kind.of($0).tall } == true ? i - n : i }
    func key(_ i: Int) -> Key? { slots.indices.contains(i) ? slots[top(i)] : nil }
    /// the next free place, looking on from i and then from the start. A tall one needs two keys below each other
    func free(tall: Bool = false, from i: Int = 0) -> Int? {
        let b = Board.now, all = tall ? b.pairs.filter { key($0) == nil && key($0 + b.cols) == nil } : (0..<b.keys).filter { key($0) == nil }
        return all.first { $0 >= i } ?? all.first
    }
    func has(_ kind: String) -> Bool { slots.contains { $0?.kind == kind } }
}
struct Layout: Codable, Equatable {
    var pages: [Page]
    var glass: GlassLook?                                     // the glass of everything
    var bare: LayoutBare?                                    // the glass of everything before a theme for all pages
    var lights: Double?                                       // brightness of the touch lights, 0...1
    var suns: [SunSet]?                                       // your own sets of wallpapers that follow the sun
    var place: [Double]?                                      // latitude and longitude for the sun; nil = the place of your time zone
    static let lights = 0.7
    /// works on every Mac without setting anything up
    static var standard: Layout {
        func app(_ n: String, _ path: String) -> Key { Key(kind: "app", press: Act(kind: "app", value: path, name: n)) }
        let vol = Key(kind: "vol"), light = Touch(color: "match")
        let shot = Key(kind: "keys", icon: "camera.viewfinder", press: Act(kind: "hotkey", name: "⇧⌘5", code: 23, mods: NSEvent.ModifierFlags([.shift, .command]).rawValue))
        if Board.now.dials > 0 {        // volume, music, timer and pages are on the dials
            func page(_ id: Int, _ name: String, _ wall: String, _ keys: [Key]) -> Page { var p = Page(id: id, name: name, wall: wall); for (i, k) in keys.enumerated() { p.slots[i] = k }; return p }
            let safari = app("Safari", "/Applications/Safari.app"), calendar = app("Calendar", "/System/Applications/Calendar.app"), mail = app("Mail", "/System/Applications/Mail.app")
            let notes = app("Notes", "/System/Applications/Notes.app"), todo = app("Reminders", "/System/Applications/Reminders.app"), chat = app("Messages", "/System/Applications/Messages.app")
            return Layout(pages: [page(0, "Home", "sun-std", [safari, mail, calendar, notes, todo, chat, shot, Kind.all["folder"]!.make()]), page(1, "Work", "std-violet", [calendar, notes, todo, mail])])
        }
        if Board.now !== Board.neo {
            func page(_ id: Int, _ name: String, _ wall: String, _ keys: [Key?]) -> Page {
                var p = Page(id: id, name: name, wall: wall)
                var rest = keys[...]
                for i in 0..<p.slots.count - 1 where i != Board.now.cols { p.slots[i] = rest.popFirst() ?? nil }          // the volume covers the key below the first
                p.slots[p.slots.count - 1] = Kind.all["folder"]!.make()        // no touch points: this is the way to the other page
                return p
            }
            let safari = app("Safari", "/Applications/Safari.app"), calendar = app("Calendar", "/System/Applications/Calendar.app")
            let mail = app("Mail", "/System/Applications/Mail.app"), notes = app("Notes", "/System/Applications/Notes.app")
            return Layout(pages: [
                page(0, "Home", "sun-std", [vol, Kind.all["play"]!.make(), Kind.all["skip"]!.make(), Key(kind: "spotify"), Key(kind: "focus"), safari, mail, calendar,
                                           notes, app("Reminders", "/System/Applications/Reminders.app"), app("Messages", "/System/Applications/Messages.app"), shot]),
                page(1, "Work", "std-violet", [vol, safari, mail, calendar, notes])])
        }
        return Layout(pages: [
            Page(id: 0, name: "Home", wall: "sun-std", slots: [vol, Kind.all["play"]!.make(), Kind.all["skip"]!.make(), Key(kind: "focus"), nil, app("Safari", "/Applications/Safari.app"), shot, Kind.all["folder"]!.make()], touch: light),
            Page(id: 1, name: "Work", wall: "std-violet", slots: [vol, app("Calendar", "/System/Applications/Calendar.app"), app("Notes", "/System/Applications/Notes.app"), app("Reminders", "/System/Applications/Reminders.app"), nil, nil, nil, Kind.all["folder"]!.make()], touch: light)])
    }
    /// without wallpapers that don't exist for this model
    func fitted() -> Layout {
        var l = self
        l.suns = l.suns?.filter { Walls.fits($0) }; if l.suns?.isEmpty == true { l.suns = nil }
        let gone = Set((suns ?? []).map(\.id)).subtracting((l.suns ?? []).map(\.id))
        for i in l.pages.indices where gone.contains(l.pages[i].wall) || !Walls.fits(l.pages[i].wall) { l.pages[i].wall = Walls.standardSun.id }
        for i in l.pages.indices { if let w = l.pages[i].bare?.wall, gone.contains(w) || !Walls.fits(w) { l.pages[i].bare!.wall = Walls.standardSun.id } }
        return l
    }
    /// the practice page becomes a normal one, or goes. The last page always stays
    func practiced(keep: Bool) -> Layout {
        var l = self
        if !keep, l.pages.contains(where: { $0.practice != true }) { l.pages.removeAll { $0.practice == true } }
        for i in l.pages.indices where l.pages[i].practice == true { l.pages[i].practice = nil; if l.pages[i].glass == l.glass ?? GlassLook() { l.pages[i].glass = nil } }
        return l
    }
    /// never trust a file: the right number of slots, no unknown buttons, nothing under the volume
    func checked() -> Layout? {
        var l = self, seen = Set<Int>(), seen2 = Set([Walls.standardSun.id])
        l.pages = l.pages.filter { seen.insert($0.id).inserted }
        for i in l.pages.indices {
            let b = Board.now
            var s = l.pages[i].slots.prefix(b.keys).map { $0.flatMap { Kind.all[$0.kind] == nil ? nil : $0 } }
            while s.count < b.keys { s.append(nil) }
            for k in 0..<b.keys where s[k].map({ Kind.of($0).tall }) == true { if b.pair(k) == k { s[k + b.cols] = nil } else { s[k] = nil } }
            l.pages[i].slots = s
        }
        l.suns = l.suns.map { s in s.filter { seen2.insert($0.id).inserted && $0.id.hasPrefix("sun-") } }
        return l.pages.isEmpty ? nil : l.practiced(keep: false)          // the app went away in the middle of the tutorial
    }
}

struct Kind: Identifiable {
    let id, name, icon, detail: String
    var engine = "custom", press: String?, hold: String?, first: Act?, tall = false, many = false
    var held: String?                                         // the keys Claude listens to, held down as long as the button: their codes
    var opts: [String: String]?                               // an action of an installed plugin: which one
    static let list: [(String, [Kind])] = [
        ("Make Your Own", [
            Kind(id: "blank", name: "Your Own", icon: "sparkles", detail: "You decide what it does", first: Act(), many: true),
            Kind(id: "app", name: "App", icon: "app.fill", detail: "Opens an app", first: Act(kind: "app"), many: true),
            Kind(id: "short", name: "Shortcut", icon: "square.stack.3d.up.fill", detail: "Runs an Apple Shortcut", first: Act(kind: "shortcut"), many: true),
            Kind(id: "web", name: "Website", icon: "globe", detail: "Opens a web page", first: Act(kind: "web"), many: true),
            Kind(id: "keys", name: "Hotkey", icon: "command", detail: "Presses a keyboard shortcut", first: Act(kind: "hotkey"), many: true),
            Kind(id: "folder", name: "Page Link", icon: "folder.fill", detail: "Jumps to another page", first: Act(kind: "page", value: "next"), many: true),
            Kind(id: "window", name: "Move Window", icon: "rectangle.on.rectangle", detail: "Moves the window in front to another display", first: Act(kind: "window", value: "next"), many: true)]
            + (Sidecar.works ? [Kind(id: "ipad", name: "iPad Display", icon: "macbook.and.ipad", detail: "Connects an iPad as a display, and disconnects it again", first: Act(kind: "ipad"), many: true)] : [])),
        ("Media", [
            Kind(id: "vol", name: "Volume", icon: "speaker.wave.2.fill", detail: "One slider across two keys", engine: "vol", tall: true),
            Kind(id: "spotify", name: "Spotify", icon: "music.note", detail: "Album cover and playback", engine: "spotify", press: "Play or Pause", hold: "Next Track"),
            Kind(id: "music", name: "Apple Music", icon: "music.quarternote.3", detail: "Album cover and playback", engine: "music", press: "Play or Pause", hold: "Next Track"),
            Kind(id: "cider", name: "Cider", icon: "music.note.list", detail: "Album cover and playback of Cider, a player for Apple Music", engine: "cider", press: "Play or Pause", hold: "Next Track"),
            Kind(id: "wave", name: "Wave Link", icon: "speaker.wave.2.fill", detail: "Mutes a channel and shows if it's muted", engine: "wave", press: "Mute or Unmute", many: true),
            Kind(id: "waveapp", name: "App to Channel", icon: "arrow.down.app", detail: "Adds the app you are using to a channel of Wave Link", engine: "waveapp", press: "Add the App in Front", many: true),
            Kind(id: "play", name: "Play/Pause", icon: "playpause.fill", detail: "Works with any player", first: Act(kind: "media", value: "play"), many: true),
            Kind(id: "skip", name: "Next Track", icon: "forward.fill", detail: "Works with any player", first: Act(kind: "media", value: "next"), many: true)]),
        ("Home and Focus", [
            Kind(id: "lamp", name: "Light", icon: "lightbulb", detail: "Runs a Shortcut and shows if it's on", engine: "lamp", press: "Turn On or Off"),
            Kind(id: "focus", name: "Focus Timer", icon: "timer", detail: "Hold while idle to change the length", engine: "focus", press: "Start or Pause", hold: "Reset or Change Length"),
            Kind(id: "saver", name: "Screensaver", icon: "sparkles.tv", detail: "Starts the screensaver you chose in the settings", first: Act(kind: "saver"))]),
        ("Claude", [
            Kind(id: "dictate", name: "Dictate", icon: "mic", detail: "Starts and stops Claude voice", engine: "dictate", press: "Start or Stop Dictation", hold: "Dictate Without Sending"),
            Kind(id: "anywhere", name: "Dictate Anywhere", icon: "character.cursor.ibeam", detail: "Hold it and speak: Claude types your words in any app", engine: "dictate", held: "54"),
            Kind(id: "ask", name: "Ask Anywhere", icon: "wand.and.sparkles", detail: "Hold it and say what Claude should write or change, in any app", engine: "dictate", held: "54,61"),
            Kind(id: "newchat", name: "New Chat", icon: "square.and.pencil", detail: "Opens a new Claude chat", engine: "newchat", press: "New Claude Chat"),
            Kind(id: "claudeapp", name: "Open Claude", icon: "claude", detail: "Brings Claude to the front", engine: "claudeapp", press: "Open Claude"),
            Kind(id: "u5", name: "5-Hour Usage", icon: "clock", detail: "How much of the 5-hour limit is used", engine: "usage5h", press: "Refresh"),
            Kind(id: "u7", name: "Weekly Usage", icon: "calendar", detail: "How much of the weekly limit is used", engine: "usage7d", press: "Refresh")] + AddOn.builtIn.flatMap(\.kinds))] + (AddOn.own.isEmpty ? [] : [("Add-Ons", AddOn.own.flatMap(\.kinds))])
    /// what people also type when they look for it
    static let words = [
        "blank": "custom text type write sound file folder document multi action request toggle", "app": "program open launch start", "short": "automation siri", "web": "url link internet browser address",
        "keys": "keyboard shortcut keys command press", "folder": "folder next previous back switch", "window": "display screen monitor second app next", "ipad": "sidecar second screen monitor connect", "vol": "sound loud quiet mute speaker audio", "spotify": "music song album playlist", "music": "itunes song album playlist player", "cider": "music song album playlist player",
        "wave": "elgato audio microphone mic mute sound", "waveapp": "elgato audio sound", "play": "music song media stop start", "skip": "music song media forward", "lamp": "lamp bulb home homekit switch",
        "saver": "screen saver clock dark away break lock", "focus": "pomodoro clock countdown concentrate", "dictate": "microphone mic voice speech speak talk", "anywhere": "microphone mic voice speech talk write", "ask": "microphone mic voice ai rewrite",
        "newchat": "ai message conversation", "claudeapp": "ai launch", "u5": "limit tokens claude", "u7": "limit tokens claude"]
    /// not in the library: an action of an Elgato plugin, opts say which (plugin, action, name, settings as JSON)
    static let plugin = Kind(id: "plugin", name: "Plugin", icon: "puzzlepiece.extension.fill", detail: "An action of an Elgato plugin", press: "What the Plugin Does", many: true)
    static let all = Dictionary((list.flatMap { $0.1 } + [plugin]).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })          // an add-on never takes the place of one of ours
    static func of(_ k: Key) -> Kind { all[k.kind] ?? list[0].1[0] }
    func make() -> Key { opts != nil ? Key(kind: "plugin", opts: opts) : Key(kind: id, press: first) }
    /// the actions of installed plugins, for the library
    static func plugins(_ h: PluginHost?) -> [Kind] {
        (h?.installed.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } ?? []).flatMap { p in
            p.actions.map { a in Kind(id: "plugin:" + a.uuid, name: a.name, icon: h?.icon(a) ?? "puzzlepiece.extension.fill", detail: a.tooltip.isEmpty ? "From \(p.name)" : a.tooltip, many: true,
                                      opts: ["plugin": p.uuid, "action": a.uuid, "name": a.name]) }
        }
    }
}

let PALETTE: [(String, String)] = [("Red", "#ff453a"), ("Orange", "#ff9f0a"), ("Yellow", "#ffd60a"), ("Green", "#30d158"), ("Blue", "#0a84ff"), ("Purple", "#bf5af2")]
/// touch lights are LEDs behind plastic: pure colours, screen colours look washed out there
let LEDS: [String: [UInt8]] = ["off": [0, 0, 0], "red": [255, 0, 0], "orange": [255, 90, 0], "yellow": [255, 170, 0], "green": [0, 255, 40], "blue": [0, 60, 255], "purple": [150, 0, 255]]

/// the layout, its file and undo
final class Store: ObservableObject {
    @Published private(set) var layout: Layout
    @Published private(set) var past: [Layout] = []
    @Published private(set) var future: [Layout] = []         // what was undone
    var onChange: (() -> Void)?
    private var path: String
    private var lastEdit = ("", Date.distantPast), saving: DispatchWorkItem?

    init(path: String) {
        self.path = path
        layout = (Store.read(path) ?? .standard).fitted()
        Walls.suns = layout.suns ?? []; Walls.place = layout.place
    }
    /// the layout of another model; its first one keeps your glass and your sun sets
    func open(_ new: String) {
        save()
        let old = layout
        path = new; past = []; future = []; held = nil; lastEdit = ("", .distantPast); state = .saved; last = nil
        var l = Store.read(new) ?? .standard
        if !FileManager.default.fileExists(atPath: new) { l.glass = old.bare.map(\.glass) ?? old.glass; l.suns = old.suns; l.place = old.place; l.lights = old.lights }
        layout = l.fitted()
        Walls.suns = layout.suns ?? []; Walls.place = layout.place
    }
    private static func read(_ path: String) -> Layout? {
        let d = FileManager.default.contents(atPath: path)
        let l = d.flatMap { try? JSONDecoder().decode(Layout.self, from: $0) }?.checked()
        let spare = path + ".backup"
        if l != nil { try? d!.write(to: URL(fileURLWithPath: spare), options: .atomic) }       // the last one that worked
        let old = l == nil ? FileManager.default.contents(atPath: spare).flatMap { try? JSONDecoder().decode(Layout.self, from: $0) }?.checked() : nil
        if d != nil && l == nil {       // keep an unreadable file for a look, never overwrite it
            try? FileManager.default.moveItem(atPath: path, toPath: path + ".broken-\(Int(Date().timeIntervalSince1970))")
            log("\((path as NSString).lastPathComponent) was unreadable, kept a copy and went back to \(old == nil ? "the standard layout" : "the backup")")
        }
        return l ?? old
    }
    /// same key shortly after another = one undo step (typing a name, dragging a slider)
    func edit(_ key: String = "", _ change: (inout Layout) -> Void) {
        var l = layout
        change(&l)
        guard l != layout else { return }
        if key.isEmpty || lastEdit.0 != key || Date().timeIntervalSince(lastEdit.1) > 2 { past.append(layout); if past.count > 100 { past.removeFirst() } }
        lastEdit = (key, Date()); future = []
        layout = l; changed()
    }
    /// a change nobody made by hand (a plugin keeping its settings): saved, but not a step of undo
    func quietly(_ change: (inout Layout) -> Void) { var l = layout; change(&l); guard l != layout else { return }; layout = l; changed() }
    // ---------- the tutorial ----------
    private var held: (past: [Layout], future: [Layout], at: Layout)?
    /// the practice page is no step to undo, and what you did before the tutorial is out of reach of undo until it ends
    func beginPractice(_ p: Page) {
        held = (past, future, layout); past = []; future = []; lastEdit = ("", .distantPast)
        layout.pages.append(p); changed()
    }
    /// what you did on the way can be undone afterwards, also that the page is gone. Without any change it is as if nothing had been
    func endPractice(keep: Bool) {
        guard let h = held else { return }
        held = nil; lastEdit = ("", .distantPast)
        let all = layout.practiced(keep: true), l = keep ? all : layout.practiced(keep: false)
        if past.isEmpty, !keep { past = h.past; future = h.future }
        else { past = Array((h.past + [h.at] + past.map { $0.practiced(keep: true) } + (keep ? [] : [all])).suffix(100)); future = keep ? future.map { $0.practiced(keep: true) } : [] }
        layout = l; changed()
    }
    func undo() { guard let l = past.popLast() else { return }; lastEdit = ("", .distantPast); future.append(layout); layout = l; changed() }
    func redo() { guard let l = future.popLast() else { return }; lastEdit = ("", .distantPast); past.append(layout); layout = l; changed() }
    private func changed() {
        Walls.suns = layout.suns ?? []; Walls.place = layout.place
        onChange?(); state = .saving
        saving?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.save() }
        saving = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: w)
    }
    enum State { case saved, saving, failed }
    @Published private(set) var state = State.saved
    @Published private(set) var count = 0                     // how often it was saved
    private(set) var last: Date?
    func save() { if saving != nil || state == .failed { saveNow() } }
    func saveNow() {
        saving?.cancel(); saving = nil
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        do { try e.encode(layout).write(to: URL(fileURLWithPath: path), options: .atomic); state = .saved; last = Date(); count += 1 }
        catch { state = .failed; log("layout.json: \(error.localizedDescription)") }
    }
}
