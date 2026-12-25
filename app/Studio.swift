// What the window knows and can do. The views only show this.
import SwiftUI
import UniformTypeIdentifiers

enum Pick: Equatable { case page, key(Int), bar, touch, dial(Int) }
struct Drag { var key: Key, from: Int?, at: CGPoint }
extension Animation { static let pop = Animation.spring(response: 0.34, dampingFraction: 0.68) }

/// "page-slot" -> newest picture from the engine. Apart from the rest, so an animation only redraws the keys
final class Faces: ObservableObject {
    @Published var now: [String: Face] = [:]
    func set(_ p: Int, _ i: Int, _ f: (inout Face) -> Void) { f(&now["\(p)-\(i)", default: Face()]) }
    /// buttons that changed places keep their picture until the engine sends the new one
    func follow(_ a: Page, _ b: Page) {
        let old = now, from = a.items(), to = b.items()
        let n = Board.now
        for i in 0..<n.keys { now["\(b.id)-\(i)"] = nil }
        for t in to { if let f = from.first(where: { $0.id == t.id }) { for r in [0, n.cols] where r == 0 || Kind.of(t.key).tall { now["\(b.id)-\(t.slot + r)"] = old["\(a.id)-\(f.slot + r)"] } } }
    }
}
struct Item: Identifiable { let id: String, slot: Int, key: Key }
extension Page {
    /// the buttons with a name that stays the same when they move
    func items() -> [Item] {
        var n: [String: Int] = [:]
        return slots.enumerated().compactMap { i, k in k.map { Item(id: "\(id)/\(name($0, &n))", slot: i, key: $0) } }
    }
    private func name(_ k: Key, _ n: inout [String: Int]) -> String {
        var s = k.kind; if Kind.of(k).many { s += "\(k.icon ?? "")\(k.label ?? "")\(k.press?.value ?? "")\(k.press?.name ?? "")\(k.ofWave ? k.opts?["channel"] ?? "" : "")" }
        n[s, default: 0] += 1; return "\(s)#\(n[s]!)"
    }
}
/// contents of a key, and the glass below them; without glass the picture is the whole key
struct Face { var image: CGImage?, glass: Pane?, guest = false }          // guest: an add-on lays something over a key that has no picture of its own
/// size and light of the glass, in the engine's units: s in 144ths of a key; the volume's w, h, cy in 288ths, level 0...1
struct Pane: Equatable {
    var s = 118.08, lit = 0.0, on = false, tint = "", k = 1.0, lift = 0.0, w = 154.9, h = 510.4, cy = 338.0, level = 0.5
    init() {}
    init(_ d: [String: Any]) {
        func n(_ k: String, _ v: Double) -> Double { (d[k] as? NSNumber)?.doubleValue ?? v }
        s = n("s", s); lit = n("lit", 0); on = n("on", 0) > 0; k = n("k", 1); lift = n("p", 0); tint = d["tn"] as? String ?? ""; w = n("w", w); h = n("h", h); cy = n("cy", cy); level = n("lv", level)
    }
}

final class Studio: ObservableObject {
    let store: Store
    unowned let deck: Deck
    @Published var pick = Pick.page { didSet { if pick != oldValue { if pick == .bar { shelf = 1 } else if case .key = pick { shelf = 0 } } } }
    @Published var tab = 0                                    // right side: 0 what it is, 1 its style
    @Published var query = ""
    @Published var status = ""
    @Published var connected = false
    @Published var drag: Drag?
    @Published var desk: IconDesk?                            // the icon editor is open
    @Published var hot: Int?
    @Published var incoming = false                           // something from Finder or a browser is over the deck
    @Published var filling: Int?                              // the empty key whose picker is open
    @Published var over: Int?                                 // the page a dragged button is over
    @Published var naming: Int?                               // id of the page that gets a new name right now
    @Published var topic = Topic.general                      // open in the settings window
    @Published var welcome: Int?                              // the step of the welcome, nil: not open
    var covered: Bool { welcome != nil || Updates.tells && desk == nil }          // the welcome or the news lie over the page: nothing below may change
    @Published var tour: Int?                                 // the step of the tutorial, -1: it only asks, nil: not open
    var tourFrom: Int?, tourWas = TourStep.Was()              // the page you came from, and how things were when the step began
    @Published var asked = ""                                 // the help page: what is searched
    @Published var widely = false                             // a theme for all pages
    @Published var answer: String?                            // and which answer is open
    var fresh = false                                         // the very first start: the welcome may replace the standard pages
    var tabs: [Int: CGRect] = [:]                             // the pages below the deck, by their id
    var strip = CGRect.zero                                   // what you see of them: with many pages some lie outside, below the panels
    @Published var said: Said?                                // the short message with Undo above the pages
    @Published var refused = false                            // macOS said no to Open at Login
    @Published var search = 0                                 // goes up when the search of the library should have the cursor
    var openSettings: (Topic) -> Void = { _ in }, raise: () -> Void = {}, still: () -> Void = {}          // still: no text field has the keyboard
    @Published var barDrag: (kind: String, at: CGPoint)?      // an Infobar from the library
    @Published var shelf = 0                                  // library: 0 buttons, 1 Infobars
    @Published var pageIndex = 0
    let faces: Faces, alive: Alive, photosNow = Photos()      // photosNow: what the Neo shows right now
    @Published var shortcuts: [String] = []
    @Published var photos: [String] = Walls.myPhotos()
    @Published var busyPhoto = false
    @Published var badPhoto: String?                       // why the last file could not be added
    var plugins: PluginHost?
    @Published var trusted = AXIsProcessTrusted()
    @Published var brightness: Double
    @Published var settling: Int?                        // and stays above the case until it is there
    @Published var landed: (slot: Int, at: CGPoint)? { didSet { if let l = landed { settling = l.slot; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { if self.landed == nil { self.settling = nil } } } } }     // button that was just let go: it springs from there into its slot
    var neo = CGRect.zero                                // the deck inside the window
    var setBrightness: (Int) -> Void = { _ in }, restartEngine: () -> Void = {}, preview: (Bool) -> Void = { _ in }, report: () -> Void = {}

    // ---------- which Stream Deck ----------
    @Published var boards: [Board] = [.now]              // the ones you added or connected once
    @Published var here: [Board] = []                    // plugged in right now
    var choose: (Board) -> Void = { _ in }, forget: (Board) -> Void = { _ in }

    // ---------- trying buttons out ----------
    /// clicks on the deck press its buttons instead of selecting them
    @Published var savers = OwnSavers.all()                // your own screensavers
    @Published var busySaver = false                       // one is being read
    @Published var badSaver = false                        // the last file could not be read
    @Published var adjusting = false                       // the settings of a screensaver are open
    @Published var saving = false                       // the screensaver lies over the buttons
    @Published var stuck = false                        // the deck refuses to change its brightness
    @Published var trying = false { didSet { if trying != oldValue { deck.releaseAll(); filling = nil; naming = nil; if trying { pick = .page } } } }
    func press(_ i: Int, _ on: Bool) { deck.byMouse = true; deck.input(i, on) }
    /// key or touch point under a point of the window
    func spot(at p: CGPoint) -> Int? {
        let b = Board.now, k = neo.width / b.face.width
        var p = p
        if trying, Tilt.works, k > 0 { let q = Tilt.flat(CGPoint(x: (p.x - neo.minX) / k, y: (p.y - neo.minY) / k), b); p = CGPoint(x: neo.minX + q.x * k, y: neo.minY + q.y * k) }
        if b.touch, k > 0 { for i in 0..<2 { if CGRect(x: neo.minX + (b.pad.x + (i == 0 ? 3 : 381)) * k, y: neo.minY + (b.pad.y + 272) * k, width: 96 * k, height: 38 * k).contains(p) { return b.keys + i } } }
        return slot(at: p)
    }
    // ---------- dials ----------
    /// point of the window -> key units on the deck, and back. z: how high it is in space, in mm above the face
    private func deck(_ p: CGPoint, _ z: Double) -> CGPoint { let b = Board.now, k = neo.width / b.face.width, q = CGPoint(x: (p.x - neo.minX) / k, y: (p.y - neo.minY) / k); return trying && Tilt.works ? Tilt.flat(q, b, z: z) : q }
    /// middle of a dial's top in the window
    func middle(of i: Int) -> CGPoint {
        let b = Board.now, k = neo.width / b.face.width, p = trying && Tilt.works ? Tilt.shown(b.knob(i), b, z: Solid.dialTop) : b.knob(i)
        return CGPoint(x: neo.minX + p.x * k, y: neo.minY + p.y * k)
    }
    func onStrip(_ p: CGPoint) -> Bool { Board.now.dials > 0 && Studio.rect(Board.now.bar).contains(deck(p, 0)) }
    /// the dial under a point of the window, or the one whose field on the strip is there
    func knob(at p: CGPoint) -> Int? {
        let b = Board.now
        guard b.dials > 0, neo.width > 0 else { return nil }
        if onStrip(p) {
            let z = b.strip.height / 80, f = StripLayer.fields(deck.knobs.faces(store.layout, page).map(\.grow)), x = deck(p, 0).x - Studio.rect(b.bar).minX
            return f.firstIndex { x < ($0.maxX + 5) * z } ?? b.dials - 1
        }
        // in space its side counts too: the same point at three heights
        for z in trying && Tilt.works ? [Solid.dialTop, 6, 0] : [0] { let q = deck(p, z); if let i = (0..<b.dials).first(where: { hypot(q.x - b.knob($0).x, q.y - b.knob($0).y) < Solid.dial * b.mm * 1.1 }) { return i } }
        return nil
    }
    /// one that another dial of the page already has changes places
    func setDial(_ i: Int, _ kind: String, name: String? = nil) {
        let p = page, had = p.dials ?? []
        var l = p.knobs.enumerated().map { n, k in Knob(kind: k, name: had.indices.contains(n) ? had[n].name : nil, look: had.indices.contains(n) ? had[n].look : nil) }; guard l.indices.contains(i) else { return }
        if kind != "none", let o = l.firstIndex(where: { $0.kind == kind }) { l[o].kind = l[i].kind; l[o].name = l[i].name }          // how a field looks stays with its place
        l[i] = Knob(kind: kind, name: name, look: l[i].look)
        edit { $0.dials = l }
    }
    /// how the field of a dial looks. everywhere: all dials of the page like this one
    func dress(dial i: Int, _ key: String = "", everywhere: Bool = false, _ f: (inout KnobLook) -> Void) {
        let had = page.dials ?? []; var l = page.knobs.enumerated().map { n, k in had.indices.contains(n) ? had[n] : Knob(kind: k) }; guard l.indices.contains(i) else { return }
        var look = l[i].look ?? KnobLook(); f(&look); let new = look == KnobLook() ? nil : look
        for n in l.indices where n == i || everywhere { l[n].look = new }
        edit(key.isEmpty ? "" : "dial\(i)\(key)") { $0.dials = l }
    }
    /// a dial for Wave Link starts with a channel no other dial has
    func setWaveDial(_ i: Int) {
        let l = deck.connections.channels, c = l.first { !page.knobs.contains(Knob.wave + $0.id) } ?? l.first
        setDial(i, Knob.wave + (c?.id ?? ""), name: c?.name)
    }
    private var bag: [Any] = []

    init(store: Store, deck: Deck, faces: Faces, alive: Alive, brightness: Int?) {
        self.faces = faces; self.alive = alive
        self.store = store; self.deck = deck; self.brightness = Double(brightness ?? 75)
        pageIndex = deck.page
        for o in [store.objectWillChange, Power.shared.objectWillChange, Prefs.shared.objectWillChange] { bag.append(o.sink { [weak self] in self?.objectWillChange.send() }) }
        deck.connections.onReady = { [weak self] in self?.objectWillChange.send() }
    }
    var page: Page { store.layout.pages[min(pageIndex, store.layout.pages.count - 1)] }
    func pageMoved() {
        if pinned { if let at = practiceAt { if deck.page != at { deck.go(to: at) } } else { endTour(keep: true) } }
        guard pageIndex != deck.page else { return }
        pageIndex = deck.page; drag = nil; hot = nil; over = nil; filling = nil
        if pick != .bar && pick != .touch { pick = .page }
    }
    /// another model was plugged in, with its own pages
    func boardChanged() { closeIcon(keep: false); pageIndex = deck.page; drag = nil; hot = nil; over = nil; filling = nil; naming = nil; tabs = [:]; barDrag = nil; landed = nil; shelf = 0; pick = .page; photos = Walls.myPhotos() }
    func edit(_ k: String = "", _ f: (inout Page) -> Void) {
        let i = min(pageIndex, store.layout.pages.count - 1)
        store.edit(k.isEmpty ? "" : "\(page.id)-\(k)") { f(&$0.pages[i]) }
    }
    func editKey(_ slot: Int, _ k: String = "", _ f: (inout Key) -> Void) { edit(k.isEmpty ? "" : "\(slot)-\(k)") { p in if var b = p.own(slot) { f(&b); p.slots[slot] = b } } }
    func undo() {
        if let desk { desk.undo(); return }
        step(store.undo)
    }
    func redo() {
        if let desk { desk.redo(); return }
        step(store.redo)
    }
    /// shows the page something changed on, or you would not see what undo did. The page you look at stays, also at another place
    private func step(_ f: () -> Void) {
        let old = Dictionary(store.layout.pages.map { ($0.id, $0) }) { a, _ in a }, stay = page.id, at = pageIndex
        f()
        let l = store.layout.pages, new = l.filter { old[$0.id] != $0 }.map(\.id), to = new.isEmpty || new.contains(stay) ? stay : new[0]
        let i = l.firstIndex { $0.id == to } ?? min(at, l.count - 1)
        deck.go(to: i); pageIndex = deck.page          // the tutorial may have stayed on its page
        if page.id != stay { pick = .page }
        settle()
    }
    private func settle() { if case .key(let i) = pick, page.own(i) == nil { pick = .page } }
    /// opens the place where this button can be set up
    func setUp(_ i: Int) {
        guard let k = page.slots[page.top(i)] else { return }
        if k.kind == "u5" || k.kind == "u7" || k.kind == "cider" && deck.connections.cider == "token" || k.ofWave && !deck.connections.useWave { openSettings(.connections) } else { pick = .key(page.top(i)); tab = 0 }
    }
    func refresh() {
        trusted = AXIsProcessTrusted()
        Actions.shortcuts { [weak self] in self?.shortcuts = $0 }
    }

    // ---------- Infobar ----------
    /// the display of the Infobar as it lies behind the window in the case. The case hides 1 of its pixels on the left and 7 on the right (measured on a
    /// real Neo, Painter.barPicture centers for that), so its middle is 3 pixels right of the window's. The shader has the same numbers
    static var barShown: (CGRect, CGFloat) {
        let r = barRect, k = Board.now.art == nil ? 1 : 0.96; return (CGRect(x: r.midX - (k < 1 ? 121 : 124) * k, y: r.midY - 29 * k, width: 248 * k, height: 58 * k), k)
    }
    static var barRect: CGRect { let b = Board.now; return b.place(b.bar).offsetBy(dx: b.pad.x, dy: b.pad.y) }
    var overBar: Bool { barDrag.map { d in let k = neo.width / Board.now.face.width, r = Studio.barRect; return Board.now.infobar && CGRect(x: neo.minX + r.minX * k, y: neo.minY + r.minY * k, width: r.width * k, height: r.height * k).insetBy(dx: -24, dy: -24).contains(d.at) } ?? false }
    func setBar(_ id: String) { edit { $0.bar.show = id }; pick = .bar }
    func dropBar() { if let d = barDrag, overBar { setBar(d.kind) }; barDrag = nil }

    // ---------- placing buttons ----------
    static func rect(_ i: Int) -> CGRect { let b = Board.now; return b.place(i).offsetBy(dx: b.pad.x, dy: b.pad.y) }
    /// key under a point of the window; the gaps belong to the nearest key
    func slot(at p: CGPoint) -> Int? {
        guard neo.width > 0, neo.contains(p) else { return nil }
        let k = neo.width / Board.now.face.width, x = (p.x - neo.minX) / k, y = (p.y - neo.minY) / k
        return (0..<Board.now.keys).first { Studio.rect($0).insetBy(dx: -15, dy: -15).contains(CGPoint(x: x, y: y)) }
    }
    func covers(_ i: Int) -> Bool {
        if incoming { return hot.map(page.top) == page.top(i) }
        guard let h = hot, let d = drag else { return false }
        return i == h || (tall(d.key) && Board.now.pair(i) != nil && Board.now.pair(i) == Board.now.pair(h))
    }
    /// the volume lies in this pair of keys (and is not being dragged away): both keys look like one
    func whole(_ i: Int) -> Bool { guard let c = Board.now.pair(i) else { return false }; return tall(page.slots[c]) && drag?.from != c && !(drag != nil && hot.map { Board.now.pair($0) == c } == true) }
    private func tall(_ k: Key?) -> Bool { k.map { Kind.of($0).tall } ?? false }
    func drop() {
        guard let d = drag else { return }
        let to = slot(at: d.at)
        if let to, to != d.from { place(d.key, from: d.from, to: to, at: d.at); if d.from == nil { note(d.key) } }
        else if let j = over { send(d, to: j) }
        else if let f = d.from {
            if leaving { remove(f) } else { landed = (f, d.at) }
        }
        drag = nil; hot = nil; over = nil
        DispatchQueue.main.async { withAnimation(.pop) { self.landed = nil } }
    }
    /// letting go now takes the button off the page
    var leaving: Bool { guard let d = drag, d.from != nil, hot == nil, over == nil else { return false }; return !neo.contains(d.at) && !strip.insetBy(dx: 0, dy: -12).contains(d.at) }          // next to a page is a near miss
    func place(_ k: Key, from: Int?, to: Int, at point: CGPoint? = nil) {
        // the volume needs two keys: it goes to the pair around this one
        let b = Board.now, before = page, big = tall(k) || (from != nil && tall(page.slots[page.top(to)]))
        guard !big || (b.pair(to) != nil && from.map { b.pair($0) != nil } != false) else { NSSound.beep(); if let from, let point { landed = (from, point) }; return }
        let col = b.pair(to) ?? to, k = from == nil ? Theme.fit(k, page, to) : k
        var at = to
        edit { p in
            let target = p.top(to)
            if let f = from {
                if self.tall(k) || self.tall(p.slots[target]) {         // the volume takes both keys along
                    let a = b.pair(f)!
                    guard a != col else { return }
                    for r in [0, b.cols] { p.slots.swapAt(a + r, col + r) }
                    at = self.tall(k) ? col : f - a + col
                } else { p.slots.swapAt(f, to) }
            } else if self.tall(k) {
                p.slots[col] = k; p.slots[col + b.cols] = nil; at = col
            } else {
                if self.tall(p.slots[target]) { p.slots[target] = nil }
                p.slots[to] = k
            }
        }
        pick = .key(at); tab = 0; filling = nil
        faces.follow(before, page)
        if let point { landed = (at, point) }
    }
    func used(_ k: Kind) -> Bool { !k.many && page.slots.contains { $0?.kind == k.id } }
    /// a click in the library: next free place. One of a kind per page, so it just gets selected if it is there already
    func add(_ k: Kind) {
        if !k.many, let i = page.slots.firstIndex(where: { $0?.kind == k.id }) { pick = .key(i); return }
        if let free = page.free(tall: k.tall) { place(k.make(), from: nil, to: free); note(k.make()) } else { NSSound.beep() }
    }
    func startDrag(_ k: Kind, at: CGPoint) {
        // dragging a button that is already on the page moves it
        if !k.many, let i = page.slots.firstIndex(where: { $0?.kind == k.id }) { drag = Drag(key: page.slots[i]!, from: i, at: at) }
        else { drag = Drag(key: k.make(), from: nil, at: at) }
    }
    func move(_ at: CGPoint) {
        drag?.at = at
        let s = slot(at: at)
        if s != hot { hot = s }
        let j = s != nil || neo.contains(at) || !strip.contains(at) ? nil : store.layout.pages.firstIndex { tabs[$0.id]?.insetBy(dx: -5, dy: -8).contains(at) == true }
        if j != over { over = j }
    }
    func remove(_ i: Int) { let was = page.key(i); edit { $0.slots[$0.top(i)] = nil }; if let was { say("“\(Studio.name(was))” removed") }; if pick != .bar && pick != .touch { pick = .page } }

    // ---------- pages ----------
    func show(_ i: Int) { deck.go(to: i); pick = .page }
    func addPage(_ starter: Starter) {
        let id = (store.layout.pages.map(\.id).max() ?? 0) + 1
        store.edit { $0.pages.append(starter.page(id, link: true)) }
        show(store.layout.pages.count - 1)
    }
    func addPage() {
        let id = (store.layout.pages.map(\.id).max() ?? 0) + 1, walls = ["std-dusk", "std-graphite", "std-violet", "std-dawn", "std-night"]
        var p = Page(id: id, name: "Page \(store.layout.pages.count + 1)", wall: walls[store.layout.pages.count % walls.count])
        if !Board.now.touch && Board.now.dials == 0 { p.slots[p.slots.count - 1] = Kind.all["folder"]!.make() }         // without touch points there would be no way back
        p.touch.color = "match"
        store.edit { $0.pages.append(p) }
        show(store.layout.pages.count - 1)
    }
    func copyPage(_ at: Int? = nil) {
        let id = (store.layout.pages.map(\.id).max() ?? 0) + 1, i = at ?? pageIndex
        store.edit { var p = $0.pages[i]; p.id = id; p.name += " Copy"; p.practice = nil; p.app = nil; p.appName = nil; $0.pages.insert(p, at: i + 1) }
        show(i + 1)
    }
    func deletePage(_ at: Int? = nil) {
        guard store.layout.pages.count > 1 else { return }
        if store.layout.pages[at ?? pageIndex].practice == true { endTour(keep: false); return }
        let i = at ?? pageIndex, stay = page.id, name = store.layout.pages[i].name
        defer { say("“\(name.isEmpty ? "Page" : name)” deleted") }
        if i != pageIndex {          // another one than you look at
            store.edit { $0.pages.remove(at: i) }
            if let n = store.layout.pages.firstIndex(where: { $0.id == stay }) { deck.go(to: n); pageIndex = n }
            return
        }
        if i > 0 { deck.go(to: i - 1) } else { deck.go(to: 1) }
        store.edit { $0.pages.remove(at: i) }
        if i == 0 { deck.go(to: 0) }
        pageIndex = deck.page; pick = .page
    }
    /// the page you look at stays the one you look at
    func movePage(_ i: Int, to j: Int) {
        let n = store.layout.pages.indices, stay = page.id
        guard i != j, n.contains(i), n.contains(j) else { return }
        store.edit { let p = $0.pages.remove(at: i); $0.pages.insert(p, at: j) }
        if let k = store.layout.pages.firstIndex(where: { $0.id == stay }) { deck.go(to: k); pageIndex = k }
    }
    func rename(_ id: Int, _ name: String) {
        let n = String(name.trimmingCharacters(in: .whitespaces).prefix(20)); naming = nil
        guard !n.isEmpty else { return }
        store.edit { l in if let i = l.pages.firstIndex(where: { $0.id == id }) { l.pages[i].name = n } }
    }

    // ---------- choosing files ----------
    func choosePhoto() {
        let o = NSOpenPanel(); o.allowedContentTypes = [.image, .movie]; o.prompt = "Use"
        o.begin { [weak self] r in if r == .OK, let u = o.url { self?.use(photo: u) } }
    }
    func use(photo u: URL, then: ((String?) -> Void)? = nil) {
        let id = page.id, b = Board.now
        busyPhoto = true; badPhoto = nil
        Task.detached(priority: .userInitiated) {
            let w = await Walls.add(u)
            await MainActor.run {
                self.busyPhoto = false; self.badPhoto = w == nil ? Walls.trouble() : nil; self.photos = Walls.myPhotos()
                guard b === Board.now else { return }          // another model meanwhile: its pages are others, the wallpaper is in the list
                if let then { then(w); return }
                guard let w else { return }
                self.store.edit { if let i = $0.pages.firstIndex(where: { $0.id == id }) { $0.pages[i].wall = w } }
            }
        }
    }
    func chooseSaver() {
        let o = NSOpenPanel(); o.allowedContentTypes = [.image, .movie]; o.prompt = "Use"
        o.begin { [weak self] r in if r == .OK, let u = o.url { self?.use(saver: u) } }
    }
    func use(saver u: URL, then: ((String?) -> Void)? = nil) {
        busySaver = true; badSaver = false
        Task.detached(priority: .userInitiated) {
            let k = await OwnSavers.add(u)
            await MainActor.run {
                self.busySaver = false; self.badSaver = k == nil; self.savers = OwnSavers.all()
                if let k { Prefs.shared.saver = k; if self.saving { self.preview(true) } }
                then?(k)
            }
        }
    }
    func forget(saver k: String) {
        if Prefs.shared.saver == k { if saving { preview(false) }; Prefs.shared.saver = nil }
        OwnSavers.forget(k); savers = OwnSavers.all()
    }
    /// a set of your own: starts as a copy of the built-in one, this page shows it right away
    func ownSun() {
        var n = Walls.standardSun; n.id = "sun-\(Int(Date().timeIntervalSince1970))"; n.name = "My Sun Set"
        let i = min(pageIndex, store.layout.pages.count - 1)
        store.edit { $0.suns = ($0.suns ?? []) + [n]; $0.pages[i].wall = n.id }
    }
    func editSun(_ id: String, _ k: String = "", _ f: (inout SunSet) -> Void) { store.edit(k.isEmpty ? "" : id + k) { l in if let i = l.suns?.firstIndex(where: { $0.id == id }) { f(&l.suns![i]) } } }
    func deleteSun(_ id: String) { store.edit { l in l.suns?.removeAll { $0.id == id }; if l.suns?.isEmpty == true { l.suns = nil }; for i in l.pages.indices where l.pages[i].wall == id { l.pages[i].wall = Walls.standardSun.id }; for i in l.pages.indices where l.pages[i].bare?.wall == id { l.pages[i].bare!.wall = Walls.standardSun.id } } }
    func choosePhoto(for id: String, _ phase: String) {
        let o = NSOpenPanel(); o.allowedContentTypes = [.image, .movie]; o.prompt = "Use"
        o.begin { [weak self] r in if r == .OK, let u = o.url { self?.use(photo: u) { w in if let w { self?.editSun(id) { $0[phase] = w } } } } }
    }
    func forget(photo w: String) {          // to the Trash, so it can come back
        guard !store.layout.pages.contains(where: { $0.wall == w || $0.bare?.wall == w }), !(store.layout.suns ?? []).contains(where: { s in SunSet.phases.contains { s[$0.0] == w } }) else { NSSound.beep(); return }
        try? FileManager.default.trashItem(at: URL(fileURLWithPath: Walls.photos + "/" + w), resultingItemURL: nil)
        for b in Board.all { try? FileManager.default.trashItem(at: URL(fileURLWithPath: "\(b.cuts)/\(w)"), resultingItemURL: nil) }
        Walls.forgetClips(); photos = Walls.myPhotos()
    }
    // ---------- Elgato ----------
    /// starts where Elgato's app keeps its profiles, if it was ever installed
    func chooseElgatoProfile() {
        let o = NSOpenPanel(); o.canChooseDirectories = true; o.treatsFilePackagesAsDirectories = false; o.prompt = "Import"
        o.message = "Choose an exported .streamDeckProfile, a Stream Deck backup, or a profile from Elgato’s ProfilesV3 folder"
        let v3 = ElgatoImport.elgatoFolder + "/ProfilesV3"
        if FileManager.default.fileExists(atPath: v3) { o.directoryURL = URL(fileURLWithPath: v3) }
        o.begin { [weak self] r in if r == .OK, let u = o.url { self?.importElgato(u) } }
    }
    func importElgato(_ u: URL) {
        let first = (store.layout.pages.map(\.id).max() ?? 0) + 1
        DispatchQueue.global(qos: .userInitiated).async {
            let r = ElgatoImport.read(u, firstId: first)
            DispatchQueue.main.async { [self] in
                guard let r else { log("import: nothing found"); if FAKE != nil { print("IMPORT none") } else { say("No Stream Deck profile found", "Choose an exported .streamDeckProfile file, a Stream Deck backup, or an .sdProfile folder.") }; return }
                let at = store.layout.pages.count
                store.edit { $0.pages += r.pages }
                deck.go(to: at); pick = .page
                var lines = r.notes
                if !r.plugins.isEmpty { lines.insert("Buttons of these plugins work once you install them: " + r.plugins.values.sorted().joined(separator: ", "), at: 0) }
                if !r.dials.isEmpty {                      // first, so the limit below never hides it
                    let more = r.dials.count - 8
                    lines.insert("Dials can’t be imported yet. Left out:\n" + r.dials.prefix(8).joined(separator: "\n") + (more > 0 ? "\nand on \(more) more page\(more == 1 ? "" : "s")" : ""), at: 0)
                }
                log("import: \(r.pages.count) pages, \(r.notes.count) notes, \(r.plugins.count) plugins, \(r.dials.count) dials left out")
                if FAKE != nil { print("IMPORT pages=\(r.pages.count) plugins=\(r.plugins.keys.sorted().joined(separator: ",")) notes=\(r.notes.count) dials=\(r.dials.joined(separator: "; "))"); return }
                say("Imported \(r.pages.count) page\(r.pages.count == 1 ? "" : "s")", lines.isEmpty ? "Everything came across." : lines.prefix(8).joined(separator: "\n\n"))
            }
        }
    }
    /// starts where Elgato's app keeps its plugins, if it was ever installed
    func choosePlugin(then: ((Plugin) -> Void)? = nil) {
        let o = NSOpenPanel(); o.canChooseDirectories = true; o.treatsFilePackagesAsDirectories = false; o.prompt = "Install"
        o.message = "Choose a .streamDeckPlugin file or an .sdPlugin folder"
        let mine = ElgatoImport.elgatoFolder + "/Plugins"
        if FileManager.default.fileExists(atPath: mine) { o.directoryURL = URL(fileURLWithPath: mine) }
        o.begin { [weak self] r in if r == .OK, let u = o.url { self?.installPlugin(u, then: then) } }
    }
    func installPlugin(_ u: URL, then: ((Plugin) -> Void)? = nil) {
            if let p = self.plugins?.install(u) { then?(p) } else if self.plugins?.locked == true { self.say("This plugin is locked to Elgato’s app", "Plugins from Elgato’s Marketplace are encrypted so that only Elgato’s app can run them. Many plugins are also published openly, for example on GitHub: those work in Liquid Deck.") }
            else if self.plugins?.unreadable == true { self.say("This is not a plugin Liquid Deck can read", "Choose a .streamDeckPlugin file or an .sdPlugin folder.") }
    }
    func removePlugin(_ uuid: String) {
        guard let p = plugins?.installed[uuid] else { return }
        let a = NSAlert(); a.messageText = "Remove “\(p.name)”?"; a.informativeText = "The plugin goes to the Trash. Its buttons stay on your pages and work again if you install it again."
        a.addButton(withTitle: "Remove"); a.addButton(withTitle: "Cancel")
        if a.runModal() == .alertFirstButtonReturn { plugins?.remove(uuid) }
    }
    func say(_ title: String, _ text: String) { let a = NSAlert(); a.messageText = title; a.informativeText = text; a.runModal() }
    static func choosePicture(_ done: @escaping (String) -> Void) {
        let o = NSOpenPanel(); o.allowedContentTypes = [.image]; o.prompt = "Use Picture"
        o.begin { r in
            guard r == .OK, let u = o.url else { return }
            DispatchQueue.global(qos: .userInitiated).async { let p = Pictures.add(u); DispatchQueue.main.async { if let p { done(p) } else { NSSound.beep() } } }
        }
    }
    static func chooseApp(_ done: @escaping (String, String) -> Void) {
        let o = NSOpenPanel(); o.allowedContentTypes = [.application]; o.directoryURL = URL(fileURLWithPath: "/Applications"); o.prompt = "Choose"
        o.begin { r in if r == .OK, let u = o.url { done(u.path, FileManager.default.displayName(atPath: u.path).replacingOccurrences(of: ".app", with: "")) } }
    }
}

/// all symbols macOS has, in Apple's order, with Apple's search words
enum Symbols {
    static let common = ["claude", "mic", "square.and.pencil", "sparkles", "lightbulb", "timer", "clock", "calendar", "bell.fill", "moon.fill", "sun.max.fill", "bolt.fill",
                         "house.fill", "folder.fill", "doc.text.fill", "book.fill", "graduationcap.fill", "pencil", "checklist", "envelope.fill", "message.fill", "phone.fill", "video.fill", "camera.fill",
                         "music.note", "playpause.fill", "forward.fill", "headphones", "speaker.wave.2.fill", "globe", "link", "magnifyingglass", "gamecontroller.fill", "terminal.fill", "lock.fill", "heart.fill"]
    private static let dir = "/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/"
    private static func plist(_ n: String) -> Any? { FileManager.default.contents(atPath: dir + n).flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) } }
    static let all: [String] = {
        let scripts = Set(["ar", "hi", "he", "zh", "ja", "ko", "th", "bn", "my", "km", "gu", "kn", "ml", "mr", "or", "pa", "si", "ta", "te", "sat", "mni", "el", "ru", "rtl"])
        return ((plist("symbol_order.plist") as? [String]) ?? common).filter { !scripts.contains($0.components(separatedBy: ".").last!) && !$0.hasPrefix("apple.") && NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil }
    }()
    static let words = (plist("symbol_search.plist") as? [String: [String]]) ?? [:]
    static func find(_ q: String) -> [String] {
        let t = q.lowercased().split(separator: " ").map(String.init)
        if t.isEmpty { return all }
        return all.filter { n in t.allSatisfy { w in n.contains(w) || (words[n] ?? []).contains { $0.lowercased().hasPrefix(w) } } }
    }
}
