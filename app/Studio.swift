// What the window knows and can do. The views only show this.
import SwiftUI
import UniformTypeIdentifiers

enum Pick: Equatable { case page, key(Int), bar, touch, connections }
struct Drag { var key: Key, from: Int?, at: CGPoint }
extension Animation { static let pop = Animation.spring(response: 0.34, dampingFraction: 0.68) }

/// "page-slot" -> newest picture from the engine. Apart from the rest, so an animation only redraws the keys
final class Faces: ObservableObject {
    @Published var now: [String: Face] = [:]
    func set(_ p: Int, _ i: Int, _ f: (inout Face) -> Void) { f(&now["\(p)-\(i)", default: Face()]) }
    /// buttons that changed places keep their picture until the engine sends the new one
    func follow(_ a: Page, _ b: Page) {
        let old = now, from = a.items(), to = b.items()
        for i in 0..<8 { now["\(b.id)-\(i)"] = nil }
        for t in to { if let f = from.first(where: { $0.id == t.id }) { for r in [0, 4] where r == 0 || Kind.of(t.key).tall { now["\(b.id)-\(t.slot + r)"] = old["\(a.id)-\(f.slot + r)"] } } }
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
        var s = k.kind; if Kind.of(k).many { s += "\(k.icon ?? "")\(k.label ?? "")\(k.press?.value ?? "")\(k.press?.name ?? "")" }
        n[s, default: 0] += 1; return "\(s)#\(n[s]!)"
    }
}
/// contents of a key, and the glass below them; without glass the picture is the whole key
struct Face { var image: CGImage?, glass: Pane? }
/// size and light of the glass, in the engine's units: s in 144ths of a key; the volume's w, h, cy in 288ths, level 0...1
struct Pane: Equatable {
    var s = 118.08, lit = 0.0, tint = "", k = 1.0, lift = 0.0, w = 154.9, h = 510.4, cy = 338.0, level = 0.5
    init() {}
    init(_ d: [String: Any]) {
        func n(_ k: String, _ v: Double) -> Double { (d[k] as? NSNumber)?.doubleValue ?? v }
        s = n("s", s); lit = n("lit", 0); k = n("k", 1); lift = n("p", 0); tint = d["tn"] as? String ?? ""; w = n("w", w); h = n("h", h); cy = n("cy", cy); level = n("lv", level)
    }
}

final class Studio: ObservableObject {
    let store: Store
    unowned let deck: Deck
    @Published var pick = Pick.page { didSet { if pick != oldValue { if pick == .bar { shelf = 1 } else if case .key = pick { shelf = 0 } } } }
    @Published var tab = 0
    @Published var query = ""
    @Published var status = ""
    @Published var connected = false
    @Published var drag: Drag?
    @Published var hot: Int?
    @Published var barDrag: (kind: String, at: CGPoint)?      // an Infobar from the library
    @Published var shelf = 0                                  // library: 0 buttons, 1 Infobars
    @Published var pageIndex = 0
    let faces: Faces, alive: Alive
    @Published var shortcuts: [String] = []
    @Published var photos: [String] = Walls.myPhotos()
    @Published var busyPhoto = false
    @Published var trusted = AXIsProcessTrusted()
    @Published var brightness: Double
    @Published var landed: (slot: Int, at: CGPoint)?     // button that was just let go: it springs from there into its slot
    var neo = CGRect.zero                                // the Neo inside the window
    var setBrightness: (Int) -> Void = { _ in }
    private var bag: [Any] = []

    init(store: Store, deck: Deck, faces: Faces, alive: Alive, brightness: Int?) {
        self.faces = faces; self.alive = alive
        self.store = store; self.deck = deck; self.brightness = Double(brightness ?? 75)
        pageIndex = deck.page
        bag.append(store.objectWillChange.sink { [weak self] in self?.objectWillChange.send() })
    }
    var page: Page { store.layout.pages[min(pageIndex, store.layout.pages.count - 1)] }
    func pageMoved() {
        guard pageIndex != deck.page else { return }
        pageIndex = deck.page; drag = nil; hot = nil
        if pick != .bar && pick != .touch && pick != .connections { pick = .page }
    }
    func edit(_ k: String = "", _ f: (inout Page) -> Void) {
        let i = min(pageIndex, store.layout.pages.count - 1)
        store.edit(k.isEmpty ? "" : "\(page.id)-\(k)") { f(&$0.pages[i]) }
    }
    func editKey(_ slot: Int, _ k: String = "", _ f: (inout Key) -> Void) { edit(k.isEmpty ? "" : "\(slot)-\(k)") { p in if var b = p.slots[slot] { f(&b); p.slots[slot] = b } } }
    func undo() {
        store.undo()
        if case .key(let i) = pick, page.slots[i] == nil { pick = .page }
    }
    /// opens the place where this button can be set up
    func setUp(_ i: Int) {
        guard let k = page.slots[page.top(i)] else { return }
        if k.kind == "u5" || k.kind == "u7" { pick = .connections } else { pick = .key(page.top(i)); tab = 1 }
    }
    func refresh() {
        trusted = AXIsProcessTrusted()
        Actions.shortcuts { [weak self] in self?.shortcuts = $0 }
    }

    // ---------- Infobar ----------
    static let barRect = CGRect(x: 140, y: 286, width: 248, height: 58)
    var overBar: Bool { barDrag.map { d in let k = neo.width / 528, r = Studio.barRect; return CGRect(x: neo.minX + r.minX * k, y: neo.minY + r.minY * k, width: r.width * k, height: r.height * k).insetBy(dx: -24, dy: -24).contains(d.at) } ?? false }
    func setBar(_ id: String) { edit { $0.bar.show = id }; pick = .bar }
    func dropBar() { if let d = barDrag, overBar { setBar(d.kind) }; barDrag = nil }

    // ---------- placing buttons ----------
    static func rect(_ i: Int) -> CGRect { CGRect(x: 24 + 3 + 126 * (i % 4), y: 24 + 9 + 126 * (i / 4), width: 96, height: 96) }
    /// key under a point of the window; the gaps belong to the nearest key
    func slot(at p: CGPoint) -> Int? {
        guard neo.width > 0, neo.contains(p) else { return nil }
        let k = neo.width / 528, x = (p.x - neo.minX) / k, y = (p.y - neo.minY) / k
        return (0..<8).first { Studio.rect($0).insetBy(dx: -15, dy: -15).contains(CGPoint(x: x, y: y)) }
    }
    func covers(_ i: Int) -> Bool {
        guard let h = hot, let d = drag else { return false }
        return i == h || (tall(d.key) && i % 4 == h % 4)
    }
    /// the volume lies in this column (and is not being dragged away): both keys look like one
    func whole(_ c: Int) -> Bool { tall(page.slots[c]) && drag?.from != c && !(drag != nil && hot.map { $0 % 4 == c } == true) }
    private func tall(_ k: Key?) -> Bool { k.map { Kind.of($0).tall } ?? false }
    func drop() {
        guard let d = drag else { return }
        let to = slot(at: d.at)
        if let to, to != d.from { place(d.key, from: d.from, to: to, at: d.at) }
        else if let f = d.from {
            if to == nil && !neo.contains(d.at) { remove(f) } else { landed = (f, d.at) }
        }
        drag = nil; hot = nil
        DispatchQueue.main.async { withAnimation(.pop) { self.landed = nil } }
    }
    func place(_ k: Key, from: Int?, to: Int, at point: CGPoint? = nil) {
        let col = to % 4, before = page
        var at = to
        edit { p in
            let target = p.top(to)
            if let f = from {
                if self.tall(k) || self.tall(p.slots[target]) {         // the volume takes the whole column along
                    let a = f % 4
                    guard a != col else { return }
                    for r in [0, 4] { p.slots.swapAt(a + r, col + r) }
                    at = self.tall(k) ? col : f / 4 * 4 + col
                } else { p.slots.swapAt(f, to) }
            } else if self.tall(k) {
                p.slots[col] = k; p.slots[col + 4] = nil; at = col
            } else {
                if self.tall(p.slots[target]) { p.slots[target] = nil }
                p.slots[to] = k
            }
        }
        pick = .key(at); tab = k.press != nil && from == nil ? 1 : 0
        faces.follow(before, page)
        if let point { landed = (at, point) }
    }
    func used(_ k: Kind) -> Bool { !k.many && page.slots.contains { $0?.kind == k.id } }
    /// a click in the library: next free place. One of a kind per page, so it just gets selected if it is there already
    func add(_ k: Kind) {
        let p = page
        if !k.many, let i = p.slots.firstIndex(where: { $0?.kind == k.id }) { pick = .key(i); return }
        let free = k.tall ? (0..<4).first { p.slots[$0] == nil && p.slots[$0 + 4] == nil } : (0..<8).first { p.key($0) == nil }
        if let free { place(k.make(), from: nil, to: free) } else { NSSound.beep() }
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
    }
    func remove(_ i: Int) { edit { $0.slots[$0.top(i)] = nil }; if pick != .bar && pick != .touch && pick != .connections { pick = .page } }

    // ---------- pages ----------
    func show(_ i: Int) { deck.go(to: i); pick = .page }
    func addPage() {
        let id = (store.layout.pages.map(\.id).max() ?? 0) + 1, walls = ["std-dusk", "std-graphite", "std-violet", "std-dawn", "std-night"]
        store.edit { $0.pages.append(Page(id: id, name: "Page \($0.pages.count + 1)", wall: walls[$0.pages.count % walls.count])) }
        show(store.layout.pages.count - 1)
    }
    func copyPage() {
        let id = (store.layout.pages.map(\.id).max() ?? 0) + 1, i = pageIndex
        store.edit { var p = $0.pages[i]; p.id = id; p.name += " Copy"; p.app = nil; p.appName = nil; $0.pages.insert(p, at: i + 1) }
        show(i + 1)
    }
    func deletePage() {
        guard store.layout.pages.count > 1 else { return }
        let i = pageIndex
        if i > 0 { deck.go(to: i - 1) } else { deck.go(to: 1) }
        store.edit { $0.pages.remove(at: i) }
        if i == 0 { deck.go(to: 0) }
        pageIndex = deck.page; pick = .page
    }
    func movePage(_ by: Int) {
        let i = pageIndex, j = i + by
        guard store.layout.pages.indices.contains(j) else { return }
        store.edit { $0.pages.swapAt(i, j) }
        deck.go(to: j)
    }

    // ---------- choosing files ----------
    func choosePhoto() {
        let o = NSOpenPanel(); o.allowedContentTypes = [.image]; o.prompt = "Use Photo"
        o.begin { [weak self] r in if r == .OK, let u = o.url { self?.use(photo: u) } }
    }
    func use(photo u: URL, then: ((String) -> Void)? = nil) {
        let id = page.id
        busyPhoto = true
        DispatchQueue.global(qos: .userInitiated).async {
            let w = Walls.add(photo: u)
            DispatchQueue.main.async {
                self.busyPhoto = false
                guard let w else { NSSound.beep(); return }
                self.photos = Walls.myPhotos()
                if let then { then(w); return }
                self.store.edit { if let i = $0.pages.firstIndex(where: { $0.id == id }) { $0.pages[i].wall = w } }
            }
        }
    }
    /// a set of your own: starts as a copy of the built-in one, this page shows it right away
    func ownSun() {
        var n = Walls.standardSun; n.id = "sun-\(Int(Date().timeIntervalSince1970))"; n.name = "My Sun Set"
        let i = min(pageIndex, store.layout.pages.count - 1)
        store.edit { $0.suns = ($0.suns ?? []) + [n]; $0.pages[i].wall = n.id }
    }
    func editSun(_ id: String, _ k: String = "", _ f: (inout SunSet) -> Void) { store.edit(k.isEmpty ? "" : id + k) { l in if let i = l.suns?.firstIndex(where: { $0.id == id }) { f(&l.suns![i]) } } }
    func deleteSun(_ id: String) { store.edit { l in l.suns?.removeAll { $0.id == id }; if l.suns?.isEmpty == true { l.suns = nil }; for i in l.pages.indices where l.pages[i].wall == id { l.pages[i].wall = Walls.standardSun.id } } }
    func choosePhoto(for id: String, _ phase: String) {
        let o = NSOpenPanel(); o.allowedContentTypes = [.image]; o.prompt = "Use Photo"
        o.begin { [weak self] r in if r == .OK, let u = o.url { self?.use(photo: u) { w in self?.editSun(id) { $0[phase] = w } } } }
    }
    func forget(photo w: String) {          // to the Trash, so it can come back
        guard !store.layout.pages.contains(where: { $0.wall == w }), !(store.layout.suns ?? []).contains(where: { s in SunSet.phases.contains { s[$0.0] == w } }) else { NSSound.beep(); return }
        try? FileManager.default.trashItem(at: URL(fileURLWithPath: Walls.photos + "/" + w), resultingItemURL: nil)
        photos = Walls.myPhotos()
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
