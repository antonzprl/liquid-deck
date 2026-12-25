// What makes working with buttons quick: copy and paste, the keyboard, moving them to other pages, dropping things onto keys, and what a button still needs.
import SwiftUI
import UniformTypeIdentifiers
import WebKit

/// is a file still there?
enum Exists {
    private static var seen: [String: (Bool, Date)] = [:]
    /// asked with every picture of a key, so the disk is only asked every 3 seconds. Main thread only
    static func at(_ p: String) -> Bool {
        if let x = seen[p], -x.1.timeIntervalSinceNow < 3 { return x.0 }
        let v = FileManager.default.fileExists(atPath: p); if seen.count > 200 { seen = [:] }; seen[p] = (v, Date()); return v
    }
}
/// one button on the clipboard, for this Mac only: the settings of a plugin can hold a login
enum Clip {
    private static let type = NSPasteboard.PasteboardType("dev.liquiddeck.button")
    private static let board = FAKE == nil ? NSPasteboard.general : NSPasteboard(name: .init("liquiddeck-test-\(getpid())"))          // a test leaves your clipboard alone
    static func put(_ k: Key) {
        guard let d = try? JSONEncoder().encode(k) else { return }
        board.prepareForNewContents(with: .currentHostOnly)
        board.setData(d, forType: type); board.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))          // clipboard managers don't keep it
    }
    static var key: Key? { board.data(forType: type).flatMap { try? JSONDecoder().decode(Key.self, from: $0) }.flatMap { Kind.all[$0.kind] == nil ? nil : $0 } }
}

extension Studio {
    /// the button you clicked last
    var chosen: Int? { if case .key(let i) = pick, page.own(i) != nil { return i }; return nil }

    // ---------- copy, paste, duplicate ----------
    func copy() { if let i = chosen, let k = page.own(i) { Clip.put(k) } }
    func cut() { if let i = chosen { copy(); remove(i) } }
    /// never over another button: at the key you name, or at the next free one
    func paste(at i: Int? = nil) { if let k = Clip.key { put(k, at: i) } }
    var canPaste: Bool { Clip.key.map { !blocked($0, page) } ?? false }
    func duplicate(_ at: Int? = nil) { if let i = at ?? chosen, let k = page.own(i) { put(k, at: nil, after: i) } }
    func canDuplicate(_ i: Int) -> Bool { page.own(i).map { !blocked($0, page) } ?? false }
    /// some exist once per page, and a page can be full
    func blocked(_ k: Key, _ p: Page) -> Bool { let kind = Kind.of(k); return !kind.many && p.has(k.kind) || p.free(tall: kind.tall) == nil }
    private func put(_ k: Key, at i: Int?, after: Int? = nil) {
        let kind = Kind.of(k)
        if !kind.many, let had = page.slots.firstIndex(where: { $0?.kind == k.kind }) { NSSound.beep(); pick = .key(had); return }
        let there = i.flatMap { i in page.key(i) != nil ? nil : kind.tall ? Board.now.pair(i).flatMap { page.free(tall: true, from: $0) == $0 ? $0 : nil } : i }
        guard let to = there ?? page.free(tall: kind.tall, from: after ?? chosen ?? 0) else { NSSound.beep(); return }
        place(k, from: nil, to: to)
    }

    // ---------- other pages ----------
    func takes(_ d: Drag, _ j: Int) -> Bool { let l = store.layout.pages; return l.indices.contains(j) && j != pageIndex && !blocked(d.key, l[j]) }
    /// a button you let go over another page
    func send(_ d: Drag, to j: Int) {
        guard takes(d, j) else { if j != pageIndex { NSSound.beep() }; if let f = d.from { landed = (f, d.at) }; return }
        move(d.key, from: d.from, to: j); if d.from == nil { note(d.key) }
    }
    func move(_ k: Key, from i: Int?, to j: Int) {
        guard let at = store.layout.pages[j].free(tall: Kind.of(k).tall) else { return }
        let here = pageIndex
        store.edit { if let i { $0.pages[here].slots[i] = nil }; $0.pages[j].slots[at] = Theme.fit(k, $0.pages[j], at) }
        pick = .page
    }

    // ---------- the picker at an empty key ----------
    /// takes this kind the key? The volume needs the one above or below too
    func fits(_ k: Kind, _ i: Int) -> Bool {
        if !k.many && page.has(k.id) { return false }
        return !k.tall || Board.now.pair(i).map { page.key($0) == nil && page.key($0 + Board.now.cols) == nil } == true
    }
    func fill(_ i: Int, _ k: Key) { guard page.key(i) == nil, fits(Kind.of(k), i) else { NSSound.beep(); return }; place(k, from: nil, to: i); note(k) }
    /// remembered for Recent
    func note(_ k: Key) {
        guard let id = k.kind == "plugin" ? k.opts?["action"].map({ "plugin:" + $0 }) : k.kind else { return }
        let l = [id] + Prefs.shared.recent.filter { $0 != id }; if l != Prefs.shared.recent { Prefs.shared.recent = Array(l.prefix(12)) }
    }

    // ---------- things from Finder and browsers ----------
    /// an app, a file, a folder, a picture or a link that was dropped on a key. A profile, a plugin or an icon pack of Elgato's app can land anywhere
    @discardableResult func receive(_ u: URL, at i: Int?) -> Bool {
        let ext = u.pathExtension.lowercased()
        if u.isFileURL {
            if ["streamdeckprofile", "sdprofile"].contains(ext) { importElgato(u); return true }
            if ["streamdeckplugin", "sdplugin"].contains(ext) { installPlugin(u); return true }
            if PackDrop.takes(u) { addPack(u); return true }
        }
        guard let i else { return false }
        let name = String(FileManager.default.displayName(atPath: u.path).replacingOccurrences(of: ".app", with: ""))
        if !u.isFileURL {
            guard ["http", "https"].contains(u.scheme?.lowercased() ?? ""), let host = u.host else { return false }
            place(Key(kind: "web", label: String(host.replacingOccurrences(of: "www.", with: "").prefix(24)), press: Act(kind: "web", value: u.absoluteString)), from: nil, to: i); return true
        }
        if ext == "app" { place(Kind.app(name, u.path), from: nil, to: i); return true }
        if UTType(filenameExtension: ext)?.conforms(to: .image) == true { picture(u, at: i); return true }
        var folder: ObjCBool = false; guard FileManager.default.fileExists(atPath: u.path, isDirectory: &folder) else { return false }
        place(Key(kind: "blank", icon: folder.boolValue ? "folder.fill" : "doc.text.fill", label: String((name as NSString).deletingPathExtension.prefix(24)), press: Act(kind: "open", value: u.path, name: name)), from: nil, to: i)
        return true
    }
    /// several at once: the first at the key you chose, the others at the next free ones. false: something had no place
    func receive(_ l: [URL], at i: Int?) -> Bool {
        var next = i, ok = !l.isEmpty, used = Set<Int>()
        for u in l {
            if !receive(u, at: next) { ok = false }
            if let n = next { used.insert(n) }
            let free = (0..<Board.now.keys).filter { page.key($0) == nil && !used.contains($0) }          // a picture lands a moment later
            next = i.flatMap { i in free.first { $0 > i } ?? free.first }
        }
        return ok
    }
    /// a button that is there wears it, an empty key gets a new button with it
    private func picture(_ u: URL, at i: Int) {
        let id = page.id
        DispatchQueue.global(qos: .userInitiated).async { let p = Pictures.add(u); DispatchQueue.main.async { [self] in
            guard let p, page.id == id else { NSSound.beep(); return }
            let t = page.top(i)
            if let k = page.own(t), !Kind.of(k).tall { editKey(t) { $0.icon = p; $0.original = nil }; pick = .key(t) }
            else { place(Key(kind: "blank", icon: p, press: Act()), from: nil, to: i) }
        } }
    }

    // ---------- what is not set up yet ----------
    /// what a button still needs before it does something, nil: nothing
    func missing(_ k: Key) -> String? {
        if k.kind == "cider", deck.connections.cider == "token" { return "Cider asks for a token." }
        if k.kind == "music", deck.connections.music == "denied" { return "macOS doesn’t let Liquid Deck control Music." }
        if deck.needsSetup(k) {
            switch k.kind {
            case "lamp": return "Choose the Shortcut that switches your light."
            case "dictate": return "Record the shortcut you use for dictation in the Claude app."
            case "u5", "u7": return "Connect Claude, so it can show your usage."
            case "plugin": return "Install the plugin this button belongs to."
            default: return deck.connections.useWave ? "Choose a channel of Wave Link." : "Connect Wave Link first."
            }
        }
        if let n = deck.connections.needs(k.kind) { return n.text }
        guard Kind.of(k).engine == "custom", k.kind != "plugin", let a = k.press else { return nil }
        let gone = !a.value.isEmpty && ["app", "open", "sound"].contains(a.kind) && !Exists.at(a.value)
        switch a.kind {
        case "app": return a.value.isEmpty ? "Choose the app it opens." : gone ? "The app was moved or removed. Choose it again." : nil
        case "shortcut": return a.value.isEmpty ? "Choose the Shortcut it runs." : nil
        case "web": return Actions.url(a.value) == nil ? "Type the address it opens." : nil
        case "hotkey": return a.name.isEmpty ? "Record the hotkey it presses." : nil
        case "text": return a.value.isEmpty ? "Type the text it writes." : nil
        case "open", "sound": return a.value.isEmpty ? "Choose the file it opens or plays." : gone ? "The file was moved or removed. Choose it again." : nil
        case "saver": return Prefs.shared.saver == nil ? "Choose a screensaver in the settings." : nil
        case "page": return ["next", "prev"].contains(a.value) || store.layout.pages.contains { String($0.id) == a.value } ? nil : "The page it opens was deleted. Choose another one."
        default: return nil
        }
    }
    /// the button that opens the right place for it, nil: the fields are in the panel already
    func helper(_ k: Key) -> Helper? {
        if k.kind == "app", k.press?.kind == "app" {
            return Helper(name: "Choose App…") { [weak self] in
                guard let self, let i = chosen else { return }; let id = page.id
                Studio.chooseApp { p, n in if self.page.id == id { self.editKey(i) { $0.press?.value = p; $0.press?.name = n } } }
            }
        }
        if k.kind == "cider", deck.connections.cider == "token" { return Helper(name: "Add Token…") { [weak self] in self?.openSettings(.connections) } }
        if k.kind == "music", deck.connections.music == "denied" { return Helper(name: "Open System Settings…") { Connections.allowMusic() } }
        if let n = deck.connections.needs(k.kind), let name = n.name { return Helper(name: name) { [weak self] in self?.deck.connections.addon(n.id, true) } }
        if k.press?.kind == "saver", Prefs.shared.saver == nil { return Helper(name: "Choose Screensaver…") { [weak self] in self?.openSettings(.saver) } }
        guard deck.needsSetup(k) else { return nil }
        switch k.kind {
        case "u5", "u7": return Helper(name: "Connect Claude…") { [weak self] in self?.openSettings(.connections) }
        case "wave", "waveapp":
            if deck.connections.useWave { return nil }
            return Helper(name: "Connect Wave Link…") { [weak self] in self?.openSettings(.connections) }
        case "plugin": return Helper(name: "Install Plugin…") { [weak self] in self?.choosePlugin() }
        default: return nil
        }
    }
    struct Helper { let name: String, run: () -> Void }
    var unfinished: [(Int, Key, String)] { page.slots.enumerated().compactMap { i, k in k.flatMap { k in missing(k).map { (i, k, $0) } } } }

    // ---------- the real deck ----------
    var canHold: Bool { !trying && desk == nil && !covered && drag == nil }
    /// a key of the deck was held while the window is in front: its button is chosen, an empty key gets the picker
    func held(_ i: Int) {
        still(); let t = page.top(i)
        if page.own(t) != nil { filling = nil; pick = .key(t); tab = 0 } else { pick = .page; filling = i }
    }

    // ---------- a word about what is gone, and Undo ----------
    struct Said: Equatable { let id = UUID(); let text: String, layout: Layout }
    var saying: Said? { said.flatMap { $0.layout == store.layout ? $0 : nil } }
    static func name(_ k: Key) -> String { [k.label, k.press?.name].compactMap { $0 }.first { !$0.isEmpty } ?? Kind.of(k).name }
    /// stays 6 seconds, or until something else changes: Undo must take back exactly this
    func say(_ text: String) {
        let n = Said(text: text, layout: store.layout); said = n
        AccessibilityNotification.Announcement(text).post()
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in if self?.said == n { self?.said = nil } }
    }

    // ---------- the keyboard ----------
    /// Delete removes the chosen button, the arrows go to the next one, Escape lets go. false: not for us
    func typed(_ code: UInt16) -> Bool {
        guard desk == nil, !covered else { return false }
        if trying { if code == 53 { trying = false; return true }; return false }
        switch code {
        case 51, 117: guard let i = chosen else { return false }; remove(i)
        case 53: if naming != nil { naming = nil } else if pick != .page { pick = .page } else { return false }
        case 123, 124, 125, 126:
            guard case .key(let i) = pick, !NSApp.isFullKeyboardAccessEnabled else { return false }          // there the arrows move sliders
            let b = Board.now, tall = page.own(i).map { Kind.of($0).tall } == true
            var c = b.col(i), r = b.row(i) + (code == 125 && tall ? 1 : 0)
            while true {
                switch code { case 123: c -= 1; case 124: c += 1; case 125: r += 1; default: r -= 1 }
                guard (0..<b.cols).contains(c), (0..<b.rows).contains(r) else { return true }
                let n = page.top(r * b.cols + c); if n != i, page.own(n) != nil { pick = .key(n); return true }
            }
        default: return false
        }
        return true
    }
}
extension NSWindow {
    /// the keyboard belongs to a text field or a plugin's settings page
    var typing: Bool {
        if firstResponder is NSText { return true }
        var v = firstResponder as? NSView; while let x = v { if x is WKWebView { return true }; v = x.superview }
        return false
    }
}
extension Kind {
    static func app(_ name: String, _ path: String) -> Key { Key(kind: "app", press: Act(kind: "app", value: path, name: name)) }
}

/// takes what is dragged over the deck from outside
struct KeyDrop: DropDelegate {
    let s: Studio
    private func slot(_ i: DropInfo) -> Int? { s.slot(at: CGPoint(x: s.neo.minX + i.location.x, y: s.neo.minY + i.location.y)) }
    func validateDrop(info: DropInfo) -> Bool { !s.trying && s.desk == nil && !s.covered && info.hasItemsConforming(to: [.fileURL, .url]) }
    func dropEntered(info: DropInfo) { s.incoming = true; s.filling = nil }
    func dropUpdated(info: DropInfo) -> DropProposal? { let i = slot(info); if s.hot != i { s.hot = i }; return DropProposal(operation: .copy) }
    func dropExited(info: DropInfo) { s.incoming = false; s.hot = nil }
    func performDrop(info: DropInfo) -> Bool {
        let i = slot(info); s.incoming = false; s.hot = nil
        let l = info.itemProviders(for: [.fileURL, .url]); guard !l.isEmpty else { return false }
        var got = [URL?](repeating: nil, count: l.count); let all = DispatchGroup()
        for (n, p) in l.enumerated() { all.enter(); _ = p.loadObject(ofClass: URL.self) { u, _ in DispatchQueue.main.async { got[n] = u; all.leave() } } }
        all.notify(queue: .main) { if !s.receive(got.compactMap { $0 }, at: i) { NSSound.beep() } }
        return true
    }
}

/// lies on the gap between the deck and the pages
struct SaidView: View {
    @ObservedObject var s: Studio
    var body: some View {
        let t = s.saying
        ZStack {
            if let t {
                HStack(spacing: 11) {
                    Text(t.text).lineLimit(1).truncationMode(.middle).frame(maxWidth: 260).fixedSize()
                    Button("Undo") { s.said = nil; s.undo() }.buttonStyle(.plain).foregroundStyle(Color(hex: "#64b5ff")).fontWeight(.semibold)
                }.font(.system(size: 13, weight: .medium)).padding(.horizontal, 15).frame(height: 32)
                    .glassEffect(.regular.tint(.black.opacity(0.45)).interactive(), in: .capsule).shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                    .transition(.opacity.combined(with: .offset(y: 6))).id(t.id)
            }
        }.animation(.easeOut(duration: 0.2), value: t?.id)
    }
}

/// at the top of a button that doesn't do anything yet
struct SetupCard: View {
    let s: Studio, key: Key, text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Finish Setting Up", systemImage: "exclamationmark.circle.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(hex: "#ff9f0a"))
            Text(text).fixedSize(horizontal: false, vertical: true)
            if let h = s.helper(key) { Button(action: h.run) { Text(h.name).fontWeight(.medium).frame(maxWidth: .infinity).frame(height: 30).background(Color(hex: "#ff9f0a").opacity(0.3), in: .rect(cornerRadius: 9, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain) }
        }.padding(13).frame(maxWidth: .infinity, alignment: .leading).background(Color(hex: "#ff9f0a").opacity(0.14), in: .rect(cornerRadius: 16, style: .continuous))
    }
}
/// on the page: every button that still needs something
struct TodoCard: View {
    @ObservedObject var s: Studio
    var body: some View {
        let l = s.unfinished
        if !l.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                Label(l.count == 1 ? "One Button Isn’t Set Up" : "\(l.count) Buttons Aren’t Set Up", systemImage: "exclamationmark.circle.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(hex: "#ff9f0a"))
                ForEach(l.prefix(4), id: \.0) { i, k, t in
                    Button { s.trying = false; s.pick = .key(i); s.tab = 0 } label: {
                        HStack(spacing: 9) {
                            Glyph(name: Icons.glyph(k) ?? Kind.of(k).icon, size: 13).frame(width: 22)
                            VStack(alignment: .leading, spacing: 1) { Text(k.label?.isEmpty == false ? k.label! : Kind.of(k).name).fontWeight(.medium); Text(t).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true) }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                if l.count > 4 { Note("And \(l.count - 4) more.") }
            }.padding(13).frame(maxWidth: .infinity, alignment: .leading).background(Color(hex: "#ff9f0a").opacity(0.14), in: .rect(cornerRadius: 16, style: .continuous))
        }
    }
}
