// Right side of the window: everything you can change about the thing you clicked.
import SwiftUI

struct Inspector: View {
    @ObservedObject var s: Studio
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                switch s.pick {
                case .key(let i): if let k = s.page.own(i) { KeyPanel(s: s, i: i, key: k).id("\(s.page.id)-\(i)") }
                case .bar: BarPanel(s: s)
                case .touch: TouchPanel(s: s)
                case .dial(let i): if i < Board.now.dials { DialPanel(s: s, c: s.deck.connections, i: i).id("\(s.page.id)-\(i)") }
                case .page: PagePanel(s: s).id(s.page.id)
                }
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
        }.scrollIndicators(.never).font(.system(size: 13))
    }
}
struct Head<L: View>: View {
    let title: String, detail: String
    @ViewBuilder var lead: L
    var body: some View {
        HStack(spacing: 12) {
            lead
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                Text(detail).foregroundStyle(.white.opacity(0.62)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
struct Row<C: View>: View {
    let name: String
    @ViewBuilder var content: C
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(.white.opacity(0.1)).frame(height: 1)
            HStack(spacing: 10) { Text(name).fixedSize(); Spacer(minLength: 6); content }.frame(minHeight: 42)
        }
    }
}
struct Field: View {
    let hint: String
    @Binding var text: String
    var body: some View { TextField(hint, text: $text).textFieldStyle(.plain).padding(.horizontal, 10).frame(height: 28).background(.white.opacity(0.12), in: .rect(cornerRadius: 9, style: .continuous)) }
}
struct Menu1<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var value: T
    var body: some View { Picker("", selection: $value) { ForEach(options, id: \.0) { Text($0.1).tag($0.0) } }.labelsHidden().buttonStyle(.automatic).fixedSize() }          // automatic: in a Card, whose buttons are plain, it would lose its arrow and look like text
}

struct Swatches: View {
    let first: String                    // name of "no colour"
    let clear: Bool, value: String?
    let set: (String?) -> Void
    var body: some View {
        HStack(spacing: 0) {
            dot(nil, first); ForEach(PALETTE, id: \.1) { Spacer(minLength: 0); dot($0.1, $0.0) }
            Spacer(minLength: 0)
            let own = value != nil && !PALETTE.contains { $0.1 == value }
            Button { ColorPanel.shared.open(value ?? "#ffffff", set) } label: {
                Circle().fill(own ? AnyShapeStyle(Color(hex: value!)) : AnyShapeStyle(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center)))
                    .frame(width: 22, height: 22).overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1)).padding(3).overlay(Circle().strokeBorder(.white, lineWidth: 2).opacity(own ? 1 : 0))
            }.buttonStyle(.plain).help("Any color").accessibilityLabel("Any color").onDisappear { ColorPanel.shared.close() }
        }
    }
    func dot(_ c: String?, _ n: String) -> some View {
        Button { set(c) } label: {
            Circle().fill(c.map { AnyShapeStyle(Color(hex: $0)) } ?? (clear ? AnyShapeStyle(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(.white)))
                .frame(width: 22, height: 22).overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1))
                .padding(3).overlay(Circle().strokeBorder(.white, lineWidth: 2).opacity(value == c ? 1 : 0))
        }.buttonStyle(.plain).help(n).accessibilityLabel(n)
    }
}

/// an app's icon as Dark, Clear or Tinted, each one shown with the real icon
struct LookPicker: View {
    let s: Studio, i: Int, key: Key, app: String
    var body: some View {
        let l = key.appLook ?? AppLook()
        VStack(alignment: .leading, spacing: 9) {
            Text("Icon").title()
            HStack(spacing: 0) {
                ForEach(Icon.Style.allCases, id: \.self) { t in
                    let on = l.worn == t
                    Button { set { $0.style = t.rawValue } } label: {
                        VStack(spacing: 5) {
                            ZStack {
                                if t == .clear { RoundedRectangle(cornerRadius: 13, style: .continuous).fill(LinearGradient(colors: [.white.opacity(0.32), .white.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 48, height: 48) }
                                if let f = Apps.shared.face(app, AppLook(style: t.rawValue, tint: l.tint, bright: l.bright)) { Image(decorative: f.image, scale: 1).resizable().interpolation(.high).frame(width: 48 / Apps.body, height: 48 / Apps.body) }
                            }.frame(width: 48, height: 48).padding(4).overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white, lineWidth: 2.5).opacity(on ? 1 : 0))
                            Text(t.name).font(.system(size: 11)).foregroundStyle(.white.opacity(on ? 1 : 0.62))
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).frame(maxWidth: .infinity).accessibilityLabel(t.name).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            if l.worn == .tinted {
                Swatches(first: "White", clear: false, value: l.color == "#ffffff" ? nil : l.color) { c in set("appLook") { $0.tint = c ?? "#ffffff" } }
                Row(name: "Color") { Menu1(options: [(false, "On the Icon"), (true, "On the Background")], value: Binding(get: { l.bright == true }, set: { v in set { $0.bright = v ? true : nil } })) }
            }
        }.padding(.top, 5)
    }
    func set(_ what: String = "", _ f: @escaping (inout AppLook) -> Void) { s.editKey(i, what) { var l = $0.appLook ?? AppLook(); f(&l); $0.appLook = l == AppLook() ? nil : l } }
}
/// the Mac's own color panel, for any color you like
final class ColorPanel: NSObject {
    static let shared = ColorPanel()
    private var set: ((String?) -> Void)?
    func open(_ c: String, _ f: @escaping (String?) -> Void) {
        let p = NSColorPanel.shared
        set = nil; p.showsAlpha = false; p.isContinuous = true; p.color = NSColor(Color(hex: c))
        p.setTarget(self); p.setAction(#selector(changed)); p.orderFront(nil)
        DispatchQueue.main.async { self.set = f }        // not for the color just put in
    }
    @objc func changed() { set?(Color(nsColor: NSColorPanel.shared.color).hex) }
    func close() { if set != nil { set = nil; NSColorPanel.shared.orderOut(nil) } }
}
struct KeyPanel: View {
    @ObservedObject var s: Studio
    let i: Int, key: Key
    @ObservedObject private var packs = Packs.shared
    @State private var more = false
    @State private var every = false                          // all of your own icons
    var body: some View {
        let kind = Kind.of(key)
        let plugin = key.kind == "plugin" ? (s.plugins?.action(key)?.name ?? key.opts?["name"]).flatMap { $0.isEmpty ? nil : $0 } : nil
        Head(title: key.label?.isEmpty == false ? key.label! : plugin ?? (kind.id == "app" && key.press?.name.isEmpty == false ? key.press!.name : kind.name), detail: key.kind == "plugin" ? (s.plugins?.plugin(key)?.name ?? key.opts?["pluginName"] ?? key.opts?["plugin"] ?? "") : kind.detail) {
            ZStack { Slice(wall: s.page.wall, i: i); if kind.tall { Tall(key: key, k: 0.31) } else { Chip(key: key, size: 52) } }.frame(width: 62, height: 62).clipShape(.rect(cornerRadius: 15, style: .continuous))
        }
        if let t = s.missing(key) { SetupCard(s: s, key: key, text: t) }
        Picker("", selection: $s.tab) { Text("Button").tag(0); Text("Style").tag(1) }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("Settings of this button")
        if s.tab == 0 { actions(kind); face(kind) } else { dress(kind) }
        Button("Remove from Page", role: .destructive) { s.remove(i) }.buttonStyle(.plain).foregroundStyle(Color(hex: "#ff6961")).fontWeight(.medium)
    }
    /// name and icon: what you see on the key
    @ViewBuilder func face(_ kind: Kind) -> some View {
        if !kind.tall && !kind.engine.hasPrefix("usage") {
            VStack(spacing: 9) { Text("Name").title()
                if key.labelAt != "none" { Field(hint: key.ofWave ? key.opts?["channelName"] ?? "None" : "None", text: Binding(get: { key.label ?? "" }, set: { v in s.editKey(i, "label") { $0.label = v.isEmpty ? nil : String(v.prefix(24)) } })) }
                if key.ofWave { Switch("Show on the Button", key.labelAt != "none") { on in s.editKey(i) { $0.labelAt = on ? nil : "none" } } } }
            if !AddOn.ownFace(kind) { VStack(spacing: 9) {
                HStack { Text("Icon").title()
                    Button("Picture…") { Studio.choosePicture { p in s.editKey(i) { $0.icon = p; $0.original = nil } } }.buttonStyle(.plain).foregroundStyle(blue).padding(.trailing, 8).help("Your own picture: PNG, JPEG, HEIC, SVG or GIF. You can also drop one on the key")
                    Button("All…") { more = true }.buttonStyle(.plain).foregroundStyle(blue).help("Search all icons, or type letters or an emoji").popover(isPresented: $more, arrowEdge: .leading) { IconPicker(key: key, s: s, slot: i) { symbol($0) } }
                        .onAppear { if packs.fresh { packs.fresh = false; more = true } }.onChange(of: packs.fresh) { _, v in if v { packs.fresh = false; more = true } } }
                if let a = Apps.opens(key), Apps.shared.image(a) != nil {
                    Row(name: "Show") { Menu1(options: (worn == nil ? [] : [("own", "My Icon")]) + [("app", "App Icon"), ("symbol", "Symbol on Glass")] + (key.kind == "claudeapp" ? [] : [("small", "Small Icon on Glass")]), value: Binding(get: { style }, set: { show($0, a) })) }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 6), spacing: 5) {
                    ForEach(icons(kind), id: \.self) { n in IconCell(name: n, on: !isApp && (worn == nil ? key.icon.flatMap { Icons.worn(key) == nil ? $0 : nil } ?? kind.icon : "") == n, size: 37) { symbol(n) } }
                }
                Note("Your own picture can be PNG, JPEG, HEIC, SVG or GIF.")
                if key.kind == "plugin" || (key.icon.map(Pictures.isOwn) ?? false) {
                    Row(name: "Picture") { Menu1(options: [(false, key.icon.map { Pictures.isOwn($0) && Pictures.glass($0) == nil } == true ? "Small, on Glass" : "Symbol on Glass"), (true, "Fill the Key")], value: Binding(get: { key.original == true }, set: { v in s.editKey(i) { $0.original = v ? true : nil } })) }
                }
            }
            VStack(spacing: 9) {
                let all = Icons.shared.all
                HStack(spacing: 14) { Text("My Icons").title(); if all.count > 5 { Button(every ? "Show Less" : "Show All") { every.toggle() }.buttonStyle(.plain).foregroundStyle(blue) }; if let w = worn { Button("Edit…") { s.openIcon(w, slot: i) }.buttonStyle(.plain).foregroundStyle(blue) } }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 6), spacing: 7) {
                    ForEach(shown(all)) { n in OwnCell(s: s, icon: n, on: worn?.id == n.id, size: 39) { s.editKey(i) { $0.icon = Icons.mark + n.id; $0.original = nil; if $0.labelAt == "middle" { $0.labelAt = nil } } } }
                    Button { s.openIcon(nil, slot: i) } label: { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.09)).frame(height: 37).overlay(Image(systemName: "plus").fontWeight(.medium)) }.buttonStyle(.plain).help("Make a new icon with layers of Liquid Glass").accessibilityLabel("New icon")
                }
            } }
            if ["spotify", "music", "cider"].contains(kind.id) { Note("While music plays, the album cover takes the place of icon and name.") }
        }
    }
    /// the first ones, and always the one it wears
    private func shown(_ all: [Icon]) -> [Icon] {
        if every || all.count <= 5 { return all }
        let l = Array(all.prefix(5)); if let w = worn, !l.contains(where: { $0.id == w.id }) { return Array(l.prefix(4)) + [w] }; return l
    }
    /// colors and glass
    @ViewBuilder func dress(_ kind: Kind) -> some View {
        if kind.tall {
            VStack(spacing: 9) { Text("Level Color").title(); Swatches(first: "White", clear: false, value: key.tint) { c in s.editKey(i, "tint") { $0.tint = c } } }
        } else {
            if !kind.engine.hasPrefix("usage"), !AddOn.ownFace(kind) {
                if let a = Apps.opens(key), Apps.shared.image(a) != nil, isApp, Looks.work { LookPicker(s: s, i: i, key: key, app: a) }
                if !isApp && worn == nil && !(key.icon?.hasPrefix("/") ?? false) && style != "small" { VStack(spacing: 9) { Text("Icon Color").title(); Swatches(first: "White", clear: false, value: key.color) { c in s.editKey(i, "color") { $0.color = c } } } }
            }
            if Apps.face(key).map(\.glass) ?? true && (Icons.face(key).map { $0.glass && $0.icon.look == nil } ?? true) { VStack(spacing: 9) { Text("Glass Tint").title(); Swatches(first: "Clear", clear: true, value: key.tint) { c in s.editKey(i, "tint") { $0.tint = c } } } }
            if key.label?.isEmpty == false || key.ofWave, key.labelAt != "none", !kind.engine.hasPrefix("usage") {
                VStack(spacing: 9) { Text("Name Color").title(); Swatches(first: "White", clear: false, value: key.labelColor) { c in s.editKey(i, "labelColor") { $0.labelColor = c } } }
                VStack(spacing: 0) {
                    Row(name: "Name") { Menu1(options: [("", "Below the Icon"), ("top", "Above the Icon")] + (key.ofWave ? [] : [("middle", "Only the Name")]), value: Binding(get: { key.labelAt ?? "" }, set: { v in s.editKey(i) { $0.labelAt = v.isEmpty ? nil : v } })) }
                    Row(name: "Name Size") { Menu1(options: [(0.0, "Standard"), (13, "Small"), (22, "Large"), (30, "Very Large")], value: Binding(get: { key.labelSize ?? 0 }, set: { v in s.editKey(i) { $0.labelSize = v == 0 ? nil : v } })) }
                }
            }
        }
        if GlassLayer.works { VStack(alignment: .leading, spacing: 12) { Text("Glass").title(); GlassPanel(s: s, slot: i) } }
        if key.icon != nil || key.color != nil || key.tint != nil || key.label != nil || key.original != nil || key.appLook != nil {
            Button("Reset Look") { s.editKey(i) { $0.icon = nil; $0.color = nil; $0.tint = nil; $0.label = nil; $0.labelAt = nil; $0.labelSize = nil; $0.labelColor = nil; $0.original = nil; $0.appLook = nil } }.buttonStyle(.plain).foregroundStyle(blue).help("Standard icon and colors, no name")
        }
    }
    private var blue: Color { Color(hex: "#64b5ff") }
    // ---------- a button that opens an app ----------
    var isApp: Bool { Apps.path(key) != nil }
    /// one of your own icons
    var worn: Icon? { Icons.worn(key).flatMap(Icons.shared.icon) }
    var style: String { worn != nil ? "own" : isApp ? "app" : key.kind != "claudeapp" && key.original == false ? "small" : "symbol" }
    func show(_ v: String, _ app: String) { if v == "own" { return }; s.editKey(i) { k in
        k.icon = v == "symbol" ? Apps.symbol(app) : k.kind == "app" || k.kind == "claudeapp" ? nil : Apps.shared.file(app); k.original = v == "small" ? false : nil
        if v == "app", k.labelAt == "middle" { k.labelAt = nil }
    } }
    /// nil = the standard icon, which for an app is its own
    func symbol(_ n: String) { let k = Kind.of(key), std = n == k.icon && Apps.opens(key) == nil; s.editKey(i) { $0.icon = std ? nil : n; $0.original = nil } }
    func icons(_ kind: Kind) -> [String] {
        var l = Array(Symbols.common.prefix(12))          // the one it wears and its standard one are always among them
        for n in [key.icon.flatMap { Apps.made($0) || $0.hasPrefix(Icons.mark) ? nil : $0 }, kind.icon].compactMap({ $0 }) where !l.contains(n) { l.insert(n, at: 0) }
        return Array(l.prefix(12))
    }
    /// "54,61" as people say it
    static func held(_ codes: String) -> String { let n = ["54": "⌘", "61": "⌥", "62": "⌃", "60": "⇧", "63": "fn"]; return (codes == "63" ? "" : "Right ") + codes.split(separator: ",").map { n[String($0)] ?? "?" }.joined(separator: " and ") }
    @ViewBuilder func actions(_ kind: Kind) -> some View {
        if kind.tall {
            VStack(spacing: 0) {
                Row(name: "Controls") { Menu1(options: [("", "Automatic"), ("mac", "This Mac")], value: opt("out")) }
                Row(name: "Step") { Menu1(options: [("", "Like Mac Keys"), ("fine", "Fine")], value: opt("step")) }
            }
            if key.opts?["out"] != "mac" { Text("Automatic also controls the speaker or phone Spotify is playing on.").foregroundStyle(.white.opacity(0.6)) }
        } else if let std = kind.held {
            Row(name: "Claude’s Keys") { Menu1(options: [("", KeyPanel.held(std))] + ["54", "61", "62", "60", "63", "54,61", "62,60"].filter { $0 != std }.map { ($0, KeyPanel.held($0)) }, value: opt("keys")) }
            if kind.id == "ask" {
                Row(name: "Insert Right Away") { Toggle("", isOn: Binding(get: { key.opts?["insert"] != nil }, set: { opt("insert").wrappedValue = $0 ? "1" : "" })).toggleStyle(.switch).labelsHidden().accessibilityLabel("Insert Right Away") }
                Text("Claude shows longer texts and changes before it inserts them. This inserts them without asking. ⌘Z undoes it in most apps.").foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
            }
            Text(kind.id == "ask" ? "Hold the button and say what you want, for example “reply that Thursday works”. Claude writes it where the cursor is." : "Hold the button and speak. Claude types your words where the cursor is, in nearly any app.").foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
            Text("First switch on Dictate anywhere in the Claude app, under Settings, Desktop app. Change the keys here only if you changed them there.").foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                if kind.id == "lamp" {
                    Row(name: "Shortcut") { ShortcutMenu(s: s, value: opt("shortcut")) }
                    Row(name: "Shows If It’s On") { ShortcutMenu(s: s, value: opt("status"), none: true) }
                    Text("Make a Shortcut in Apple’s Shortcuts app that switches your light. The second one is optional: it should return On or Off.").foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true).padding(.bottom, 10)
                }
                if key.ofWave { WaveSection(s: s, c: s.deck.connections, i: i, key: key) }
                if kind.id == "dictate" {
                    Row(name: "Claude’s Hotkey") { Recorder(name: key.opts?["hotkeyName"] ?? "") { e in s.editKey(i) { $0.opts = ($0.opts ?? [:]).merging(["hotkey": "\(e.keyCode),\(e.modifierFlags.intersection(.deviceIndependentFlagsMask).rawValue)", "hotkeyName": Actions.hotkeyName(e)]) { $1 } } } }
                    Text("The keyboard shortcut for dictation from the Claude app’s settings. This button presses it, waits until you are done and sends the text.").foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true).padding(.bottom, 10)
                }
                if kind.engine.hasPrefix("addon:") { AddOnSection(c: s.deck.connections, kind: kind.id) }
                if kind.id == "focus" { FocusRow(s: s) }
                if kind.id == "plugin" { PluginSection(s: s, i: i, key: key).padding(.bottom, 10) }
                ActRow(s: s, name: "Press", standard: kind.press, act: key.press, icon: icon) { a in s.editKey(i, "press") { $0.press = a } }
                ActRow(s: s, name: "Hold", standard: kind.hold, act: key.hold) { a in s.editKey(i, "hold") { $0.hold = a } }
                ActRow(s: s, name: "Press Twice", standard: nil, act: key.double) { a in s.editKey(i, "double") { $0.double = a } }
            }
            if key.double != nil { Text("A single press now reacts a little later, because the key waits for a second one.").foregroundStyle(.white.opacity(0.6)) }
        }
    }
    /// choosing an app also gives the button the app's icon, unless you picked one yourself
    func icon(_ path: String) { if key.icon.map(Apps.made) ?? true, Kind.of(key).engine == "custom", let p = Walls.icon(ofApp: path) { s.editKey(i, "press") { $0.icon = $0.kind == "app" ? nil : p } } }
    func opt(_ n: String) -> Binding<String> { Binding(get: { key.opts?[n] ?? "" }, set: { v in s.editKey(i) { var o = $0.opts ?? [:]; o[n] = v.isEmpty ? nil : v; $0.opts = o.isEmpty ? nil : o } }) }
}
/// the channel of Wave Link a button mutes or puts apps into
struct WaveSection: View {
    let s: Studio
    @ObservedObject var c: Connections
    let i: Int, key: Key
    var body: some View {
        if c.useWave {
            Row(name: "Channel") { ChannelMenu(c: c, id: key.opts?["channel"] ?? "", name: key.opts?["channelName"]) { n in s.editKey(i) { $0.opts = ["channel": n.id, "channelName": n.name] } } }
        }
    }
}
struct ChannelMenu: View {
    @ObservedObject var c: Connections
    let id: String, name: String?, set: (Connections.Channel) -> Void
    var body: some View {
        // one that isn't there right now stays chosen
        let l = c.channels.contains { $0.id == id } || id.isEmpty ? c.channels : [.init(id: id, name: name ?? "Channel")] + c.channels
        if l.isEmpty { Text("Open Wave Link").foregroundStyle(.white.opacity(0.6)) }
        else { Picker("", selection: Binding(get: { id }, set: { v in if let n = l.first(where: { $0.id == v }) { set(n) } })) { if id.isEmpty { Text("Choose…").tag("") }; ForEach(l, id: \.id) { Text($0.name).tag($0.id) } }.labelsHidden().frame(maxWidth: 170) }
    }
}
struct FocusRow: View {
    let s: Studio
    @State private var min = 25
    var body: some View {
        Row(name: "Length") { Menu1(options: Set([5, 15, 25, 50, min]).sorted().map { ($0, "\($0) min") }, value: Binding(get: { min }, set: { min = $0; s.deck.focus(minutes: $0) })) }
            .onAppear { min = Int((try? String(contentsOfFile: BASE + "/focus-minutes.txt", encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 25 }
            .help("Changes while the timer isn’t running")
    }
}
struct IconCell: View {
    let name: String, on: Bool, size: CGFloat, tap: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: tap) {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? Color(hex: "#0a84ff") : .white.opacity(over ? 0.16 : 0.07)).frame(height: size).overlay(Glyph(name: name, size: size * 0.42))
        }.buttonStyle(.plain).onHover { over = $0 }.help(name.hasPrefix("/") ? "App icon" : name).accessibilityLabel(name)
    }
}
struct IconPicker: View {
    let key: Key
    var letters = true
    var s: Studio?, slot = 0                                  // with them it also shows icon packs, whose icons are pictures
    @State var q = ""
    let set: (String) -> Void
    @ObservedObject private var packs = Packs.shared
    @State private var found: [String] = []
    @State private var own = ""
    var body: some View {
        VStack(spacing: 10) {
            let p = s == nil ? nil : packs.all.first { $0.id == packs.tab }
            if s != nil && !packs.all.isEmpty { PackTabs(packs: packs) }
            if p?.locked != true { Field(hint: p.map { "Search \($0.name)" } ?? "Search icons, for example “light” or “car”", text: $q) }
            if let s, let p { PackView(s: s, packs: packs, pack: p, key: key, slot: slot, q: q).id(p.id) } else { ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(42), spacing: 5), count: 8), spacing: 5) { ForEach(found, id: \.self) { n in IconCell(name: n, on: key.icon == n, size: 42) { set(n) } } }
                if found.isEmpty && !q.isEmpty { Text("No icon found").foregroundStyle(.secondary).padding(30) }
            }.frame(height: 300) }
            if letters && p == nil { HStack { Text("Or an emoji or letters"); Field(hint: "🚀", text: $own).frame(width: 90).onChange(of: own) { _, v in if !v.isEmpty { set("text:" + v.prefix(3)) } }; Spacer() } }
            if let s {
                Rectangle().fill(.white.opacity(0.1)).frame(height: 1)
                HStack(spacing: 12) { Text("Icon packs from Elgato’s Marketplace appear here once Elgato’s app has installed them.").font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true); Spacer(minLength: 0)
                    Button("Add Pack…") { s.choosePack() }.buttonStyle(.plain).foregroundStyle(Color(hex: "#64b5ff")).fixedSize().help("A .streamDeckIconPack file or an .sdIconPack folder. You can also drop one on the window") }
            }
        }.padding(14).frame(width: 400).font(.system(size: 13)).onAppear { if s != nil { packs.load() } }.task(id: q) {
            let w = q; if !w.isEmpty { try? await Task.sleep(for: .milliseconds(150)) }
            if Task.isCancelled { return }
            let r = await Task.detached { Symbols.find(w) }.value
            if !Task.isCancelled { found = r }
        }
    }
}

// ---------- actions ----------
struct ShortcutMenu: View {
    @ObservedObject var s: Studio
    @Binding var value: String
    var none = false
    var body: some View {
        let l = s.shortcuts.contains(value) || value.isEmpty ? s.shortcuts : [value] + s.shortcuts
        Picker("", selection: $value) { if none { Text("None").tag("") } else if value.isEmpty { Text("Choose…").tag("") }; ForEach(l, id: \.self) { Text($0).tag($0) } }.labelsHidden().frame(maxWidth: 150)
    }
}
/// standard: what the button does by itself (nil = nothing). act nil means exactly that
struct ActRow: View {
    @ObservedObject var s: Studio
    let name: String, standard: String?, act: Act?
    var icon: (String) -> Void = { _ in }
    let set: (Act?) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(.white.opacity(0.1)).frame(height: 1)
            HStack {
                Text(name).fixedSize(); Spacer(minLength: 6)
                Picker("", selection: Binding(get: { act?.kind ?? (standard == nil ? "none" : "default") }, set: { k in
                    switch k {
                    case "default": set(nil)
                    case "none": set(standard == nil ? nil : Act())
                    case "page": set(Act(kind: k, value: "next"))
                    case "media": set(Act(kind: k, value: "play"))
                    case "window": set(Act(kind: k, value: "next"))
                    case "steps": set(Act(kind: k, steps: act.flatMap { ["none", "default", "steps"].contains($0.kind) ? nil : [$0] } ?? []))
                    default: set(Act(kind: k))
                    }
                })) {
                    if let standard { Text(standard).tag("default") }
                    Text("Nothing").tag("none")
                    Divider()
                    ForEach(Actions.names, id: \.0) { Text($0.1).tag($0.0) }
                }.labelsHidden().fixedSize()
            }.frame(minHeight: 30)
            if let a = act {
                if a.kind == "steps" { Steps(s: s, act: a, set: set) } else { ActDetail(s: s, act: a, icon: icon, set: set) }
                if needsKeys(a) && !s.trusted {
                    Button("Allow Liquid Deck under Accessibility…") { Access.ask("Accessibility") }.buttonStyle(.plain).foregroundStyle(Color(hex: "#ff9f0a"))
                }
            }
        }.padding(.bottom, 8)
    }
    func needsKeys(_ a: Act) -> Bool { ["hotkey", "text", "media", "window"].contains(a.kind) || (a.steps ?? []).contains(where: needsKeys) }
}
struct ActDetail: View {
    @ObservedObject var s: Studio
    let act: Act
    var icon: (String) -> Void = { _ in }
    let set: (Act?) -> Void
    func with(_ f: (inout Act) -> Void) { var a = act; f(&a); set(a) }
    var body: some View {
        let text = Binding(get: { act.value }, set: { v in with { $0.value = v } })
        HStack(spacing: 8) {
            switch act.kind {
            case "app":
                if !act.value.isEmpty { Image(nsImage: NSWorkspace.shared.icon(forFile: act.value)).resizable().frame(width: 24, height: 24); Text(act.name).lineLimit(1) }
                Spacer(minLength: 0)
                Button(act.value.isEmpty ? "Choose App…" : "Change…") { Studio.chooseApp { p, n in with { $0.value = p; $0.name = n }; icon(p) } }
            case "shortcut": Spacer(minLength: 0); ShortcutMenu(s: s, value: text)
            case "web": Field(hint: "example.com", text: text)
            case "text":
                VStack(alignment: .trailing, spacing: 6) {
                    Field(hint: "Text to type", text: text)
                    Toggle("Press Return Afterwards", isOn: Binding(get: { act.code == 36 }, set: { v in with { $0.code = v ? 36 : 0 } })).toggleStyle(.switch).controlSize(.small)
                }
            case "open", "sound":
                if !act.value.isEmpty { Image(nsImage: NSWorkspace.shared.icon(forFile: act.value)).resizable().frame(width: 24, height: 24); Text((act.value as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle) }
                Spacer(minLength: 0)
                Button(act.value.isEmpty ? (act.kind == "open" ? "Choose…" : "Choose Sound…") : "Change…") {
                    let o = NSOpenPanel(); o.prompt = "Choose"
                    if act.kind == "open" { o.canChooseDirectories = true } else { o.allowedContentTypes = [.audio] }
                    o.begin { r in if r == .OK, let u = o.url { with { $0.value = u.path; $0.name = FileManager.default.displayName(atPath: u.path) } } }
                }
            case "request":
                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 6) {
                        Menu1(options: [("GET", "GET"), ("POST", "POST"), ("PUT", "PUT"), ("DELETE", "DELETE")], value: Binding(get: { act.name.isEmpty ? "GET" : act.name }, set: { v in with { $0.name = v } }))
                        Field(hint: "https://example.com/hook", text: text)
                    }
                    if !["", "GET"].contains(act.name) { Field(hint: "What to send, for example {\"on\": true}", text: Binding(get: { act.body ?? "" }, set: { v in with { $0.body = v.isEmpty ? nil : v } })) }
                }
            case "wait": Text("Wait"); Field(hint: "1", text: text).frame(width: 52); Text("seconds"); Spacer(minLength: 0)
            case "hotkey": Spacer(minLength: 0); Recorder(name: act.name) { e in with { $0.name = Actions.hotkeyName(e); $0.code = Int(e.keyCode); $0.mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask).rawValue } }
            case "page": Spacer(minLength: 0); Menu1(options: [("next", "Next Page"), ("prev", "Previous Page")] + s.store.layout.pages.map { (String($0.id), $0.name) } + (["next", "prev"].contains(act.value) || s.store.layout.pages.contains { String($0.id) == act.value } ? [] : [(act.value, "Deleted Page")]), value: text)
            case "media": Spacer(minLength: 0); Menu1(options: Actions.media.map { ($0.0, $0.1) }, value: text)
            case "window":
                let l = Screens.all()
                Spacer(minLength: 0); Menu1(options: [("next", "Next Display"), ("prev", "Previous Display")] + l.map { ($0.id, $0.name) } + (["next", "prev", ""].contains(act.value) || l.contains { $0.id == act.value } ? [] : [(act.value, act.name.isEmpty ? "Not Connected" : act.name)]),
                                              value: Binding(get: { act.value.isEmpty ? "next" : act.value }, set: { v in with { $0.value = v; $0.name = l.first { $0.id == v }?.name ?? "" } }))
            case "ipad":
                let l = Sidecar.devices()
                Spacer(minLength: 0); Menu1(options: [("", "Any iPad Nearby")] + l + (act.value.isEmpty || l.contains { $0.0 == act.value } ? [] : [(act.value, act.name.isEmpty ? "Not Nearby" : act.name)]),
                                              value: Binding(get: { act.value }, set: { v in with { $0.value = v; $0.name = l.first { $0.0 == v }?.1 ?? "" } }))
            default: EmptyView()
            }
        }
    }
}
struct Recorder: View {
    let name: String, done: (NSEvent) -> Void
    @State private var watch: Any?
    var body: some View {
        Button(watch != nil ? "Press the keys now…" : name.isEmpty ? "Record Hotkey" : name) { watch == nil ? start() : stop() }.onDisappear { stop() }.help("Click, then press the keys")
    }
    func start() { watch = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in stop(); done(e); return nil } }
    func stop() { if let w = watch { NSEvent.removeMonitor(w); watch = nil } }
}
struct Steps: View {
    @ObservedObject var s: Studio
    let act: Act, set: (Act?) -> Void
    func change(_ f: (inout [Act]) -> Void) { var a = act, l = act.steps ?? []; f(&l); a.steps = l; set(a) }
    var body: some View {
        let l = act.steps ?? []
        VStack(spacing: 6) {
            ForEach(l.indices, id: \.self) { i in
                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        Text("\(i + 1)").monospacedDigit().foregroundStyle(.white.opacity(0.6))
                        Text(l[i].kind == "wait" ? "Wait" : Actions.names.first { $0.0 == l[i].kind }?.1 ?? "").fontWeight(.medium)
                        Spacer(minLength: 0)
                        small("chevron.up", "Move up", i > 0) { change { $0.swapAt(i, i - 1) } }
                        small("chevron.down", "Move down", i < l.count - 1) { change { $0.swapAt(i, i + 1) } }
                        small("xmark", "Remove step", true) { change { $0.remove(at: i) } }
                    }
                    ActDetail(s: s, act: l[i]) { a in change { if let a, $0.indices.contains(i) { $0[i] = a } } }
                }.padding(10).background(.white.opacity(0.07), in: .rect(cornerRadius: 12, style: .continuous))
            }
            Menu(l.isEmpty ? "Add First Step" : "Add Step") {
                ForEach(Actions.names.filter { $0.0 != "steps" }, id: \.0) { n in Button(n.1) { change { $0.append(Act(kind: n.0, value: ["page", "window"].contains(n.0) ? "next" : n.0 == "media" ? "play" : "")) } } }
                Button("Wait") { change { $0.append(Act(kind: "wait", value: "1")) } }
            }.frame(maxWidth: .infinity)
        }
    }
    func small(_ i: String, _ n: String, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Image(systemName: i).font(.system(size: 11, weight: .semibold)).frame(width: 20, height: 20).contentShape(Rectangle()) }.buttonStyle(.plain).disabled(!on).opacity(on ? 0.8 : 0.25).help(n).accessibilityLabel(n)
    }
}

// ---------- Infobar, touch points, page ----------
struct BarPanel: View {
    @ObservedObject var s: Studio
    var body: some View {
        let b = s.page.bar
        Head(title: "Infobar", detail: "The small screen under the keys") { EmptyView() }
        VStack(spacing: 0) {
            Row(name: "Shows") { Menu1(options: BarKind.all.map { ($0.id, $0.name) }, value: Binding(get: { b.show }, set: { v in s.edit { $0.bar.show = v } })) }
            if b.show == "text" { Row(name: "Text") { Field(hint: "Your text", text: Binding(get: { b.text ?? "" }, set: { v in s.edit("bartext") { $0.bar.text = v.isEmpty ? nil : String(v.prefix(36)) } })).frame(width: 170) } }
            Row(name: "Show When Dictating") { Toggle("", isOn: Binding(get: { b.dictation }, set: { v in s.edit { $0.bar.dictation = v } })).toggleStyle(.switch).labelsHidden() }
            Row(name: "Show Volume Changes") { Toggle("", isOn: Binding(get: { b.volume }, set: { v in s.edit { $0.bar.volume = v } })).toggleStyle(.switch).labelsHidden() }
        }
        Text(BarKind.of(b.show).detail + " Short messages, like a connected speaker, still appear for a moment.")
            .foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
    }
}
struct TouchPanel: View {
    @ObservedObject var s: Studio
    var body: some View {
        let t = s.page.touch
        Head(title: "Touch Points", detail: "Left and right of the Infobar") { EmptyView() }
        VStack(spacing: 9) {
            Text("Light").title()
            HStack(spacing: 0) {
                ForEach([("off", "Off", "#3a3a3e")] + PALETTE.map { ($0.0.lowercased(), $0.0, $0.1) }, id: \.0) { c in
                    Button { s.edit { $0.touch.color = c.0 } } label: {
                        Circle().fill(Color(hex: c.2)).frame(width: 24, height: 24).overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1)).padding(3).overlay(Circle().strokeBorder(.white, lineWidth: 2).opacity(t.color == c.0 ? 1 : 0))
                    }.buttonStyle(.plain).help(c.1).accessibilityLabel(c.1)
                    Spacer(minLength: 0)
                }
                let p = Walls.palette(s.page.wall).flatMap { $0 }.map { Color(.sRGB, red: $0[0], green: $0[1], blue: $0[2]) }
                Button { s.edit { $0.touch.color = "match" } } label: {
                    Circle().fill(AngularGradient(colors: p + [p[0]], center: .center)).frame(width: 24, height: 24).overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1)).padding(3).overlay(Circle().strokeBorder(.white, lineWidth: 2).opacity(t.color == "match" ? 1 : 0))
                }.buttonStyle(.plain).help("Match Wallpaper").accessibilityLabel("Match Wallpaper")
            }
            if t.color != "off" { Dial(name: "Brightness", value: Binding(get: { s.store.layout.lights ?? Layout.lights }, set: { v in s.store.edit("lights") { $0.lights = v } }), range: 0.1...1).help("For all pages") }
            if t.color == "match" {
                Text(t.flat == true || !Board.now.touch ? "Each light takes the color of the wallpaper behind it." : "Each light shows the wallpaper behind it, as if it were clear glass.")
                    .foregroundStyle(.white.opacity(0.6)).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                Row(name: "Gradient") { Toggle("", isOn: Binding(get: { t.flat != true }, set: { v in s.edit { $0.touch.flat = v ? nil : true } })).toggleStyle(.switch).labelsHidden() }
            }
        }
        VStack(alignment: .leading, spacing: 0) {
            ActRow(s: s, name: "Left", standard: "Previous Page", act: t.left) { a in s.edit("left") { $0.touch.left = a } }
            ActRow(s: s, name: "Right", standard: "Next Page", act: t.right) { a in s.edit("right") { $0.touch.right = a } }
            Row(name: "Bright Red While Dictating") { Toggle("", isOn: Binding(get: { t.rec }, set: { v in s.edit { $0.touch.rec = v } })).toggleStyle(.switch).labelsHidden() }
        }
    }
}
struct DialPanel: View {
    @ObservedObject var s: Studio
    @ObservedObject var c: Connections
    let i: Int
    var body: some View {
        let now = s.page.knob(i), job = Knob.of(now).id
        Head(title: "Dial \(i + 1)", detail: "What turning and pressing it does on this page") { EmptyView() }
        VStack(spacing: 7) {
            ForEach(Knob.all) { k in
                Button { if k.id == "wave" { s.setWaveDial(i) } else { s.setDial(i, k.id) } } label: {
                    HStack(spacing: 11) {
                        Image(systemName: k.icon).font(.system(size: 16, weight: .semibold)).frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(k.name).fontWeight(.medium)
                            if !k.press.isEmpty { Text("Turn: \(k.turn)\nPress: \(k.press)").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true) }
                        }
                        Spacer(minLength: 0)
                        if job == k.id { Image(systemName: "checkmark").fontWeight(.semibold) }
                    }.padding(9).frame(maxWidth: .infinity, alignment: .leading).background(.white.opacity(job == k.id ? 0.16 : 0.06), in: .rect(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
        if job == "wave" {
            if c.useWave { Row(name: "Channel") { ChannelMenu(c: c, id: String(now.dropFirst(Knob.wave.count)), name: s.page.dials.flatMap { $0.indices.contains(i) ? $0[i].name : nil }) { s.setDial(i, Knob.wave + $0.id, name: $0.name) } } }
            else { Button("Connect Wave Link…") { s.openSettings(.connections) }.buttonStyle(.plain).foregroundStyle(Color(hex: "#64b5ff")) }
        }
        if job != "none" { DialLook(s: s, i: i, job: job) }
        Text("A tap on its field presses it too. Swiping over the strip changes the page.").foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
    }
}
/// the field of a dial on the touch strip: its bar, colors and text
struct DialLook: View {
    @ObservedObject var s: Studio
    let i: Int, job: String
    var body: some View {
        let l = s.page.knobLook(i), bar = ["vol", "focus", "light", "wave"].contains(job)
        VStack(alignment: .leading, spacing: 12) {
            Text("Look").title()
            if bar {
                Picker("", selection: Binding(get: { l.bar ?? "" }, set: { v in s.dress(dial: i) { $0.bar = v.isEmpty ? nil : v } })) { Text("Slim").tag(""); Text("Big").tag("big"); Text("Whole Field").tag("full") }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("Bar")
                color("Bar Color", "Standard", l.fill) { $0.fill = $1 }
                if job == "wave" { color("Sound Level Color", "Green", l.sound) { $0.sound = $1 } }
            }
            color("Text Color", "Standard", l.ink) { $0.ink = $1 }
            VStack(spacing: 2) {
                Dial(name: "Text Size", value: Binding(get: { l.size ?? 1 }, set: { v in s.dress(dial: i, "size") { $0.size = abs(v - 1) < 0.01 ? nil : v } }), range: 0.6...1.2, step: 0.05, home: 1)
                Row(name: "Moving Text") { Menu1(options: KnobLook.moves, value: Binding(get: { l.move ?? "" }, set: { v in s.dress(dial: i) { $0.move = v.isEmpty ? nil : v } })) }
            }
            if l.move != nil { Note("Just for fun. It keeps your Mac a little busy all the time and holds still in Low Power.") }
            HStack(spacing: 16) {
                Button("Use for All Dials") { s.dress(dial: i, everywhere: true) { _ in } }
                if l != KnobLook() { Button("Reset Look") { s.dress(dial: i) { $0 = KnobLook() } } }
            }.buttonStyle(.plain).foregroundStyle(Color(hex: "#64b5ff"))
        }
    }
    private func color(_ name: String, _ first: String, _ now: String?, _ f: @escaping (inout KnobLook, String?) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 7) { Text(name).fontWeight(.medium); Swatches(first: first, clear: false, value: now) { c in s.dress(dial: i, name) { f(&$0, c) } } }
    }
}
struct PagePanel: View {
    @ObservedObject var s: Studio
    var body: some View {
        let p = s.page, n = s.store.layout.pages.count
        Head(title: p.name.isEmpty ? "Page" : p.name, detail: s.trying ? "Click a button to press it. It really does what it says" : p.slots.allSatisfy { $0 == nil } ? "Click a + to add a button, or drop an app or a file on it" : s.connected ? "Click anything to change it, or hold its key on your Stream Deck" : "Click anything on the Stream Deck to change it") { EmptyView() }
        TodoCard(s: s)
        if GlassLayer.works { Picker("", selection: $s.tab) { Text("Page").tag(0); Text("Glass").tag(1) }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("Settings of this page") }
        if s.tab == 1 && GlassLayer.works { GlassPanel(s: s, slot: nil) } else { settings(p, n) }
    }
    @ViewBuilder func settings(_ p: Page, _ n: Int) -> some View {
        ThemeRow(s: s)
        VStack(spacing: 9) {
            Text("Wallpaper").title()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 10) {
                ForEach(([Walls.standardSun] + (s.store.layout.suns ?? [])).map { ($0.id, $0.name) } + Walls.builtIn + s.photos.map { ($0, Walls.name($0)) }, id: \.0) { w in
                    Button { s.edit { $0.wall = w.0 } } label: {
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.clear).frame(height: 46).overlay { if let i = Walls.whole(w.0) { Image(nsImage: i).resizable().aspectRatio(contentMode: .fill) } }.clipShape(.rect(cornerRadius: 11, style: .continuous))
                                .overlay(alignment: .topTrailing) { HStack(spacing: 3) { if Walls.sun(w.0) != nil { Badge("sun.horizon.fill") }; if Walls.moving(w.0) != nil { Badge("play.fill") } }.padding(4) }
                                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(.white, lineWidth: 2.5).opacity(p.wall == w.0 ? 1 : 0))
                            Text(w.1).font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.85).foregroundStyle(.white.opacity(p.wall == w.0 ? 1 : 0.62))
                        }
                    }.buttonStyle(.plain).help(Walls.moving(w.0) == nil ? w.1 : "\(w.1), moves").accessibilityLabel(Walls.moving(w.0) == nil ? w.1 : "\(w.1), moves").accessibilityAddTraits(p.wall == w.0 ? .isSelected : [])
                        .contextMenu { if w.0.hasPrefix("photo-") { Button("Move to Trash") { s.forget(photo: w.0) } } }
                }
                Button { s.choosePhoto() } label: {
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.white.opacity(0.09)).frame(height: 46).overlay { if s.busyPhoto { ProgressView().controlSize(.small) } else { Image(systemName: "photo.badge.plus").font(.system(size: 16)) } }
                        Text("Add…").font(.system(size: 11)).foregroundStyle(.white.opacity(0.62))
                    }
                }.buttonStyle(.plain).disabled(s.busyPhoto).help("A picture, an animated GIF or a video")
            }
            if s.busyPhoto { Note("Getting it ready. A long video can take a minute.") }
            else if let bad = s.badPhoto { Note(bad) }
            if Walls.moving(p.wall) != nil { MovingNote() }
            Note("Your own can be a picture (JPEG, PNG, HEIC), an animated GIF or a video (MP4, MOV).")
        }
        if let sun = Walls.sun(p.wall) { SunPanel(s: s, sun: sun) }
        VStack(spacing: 0) {
            Row(name: "Name") { Field(hint: "Page", text: Binding(get: { p.name }, set: { v in s.edit("name") { $0.name = String(v.prefix(20)) } })).frame(width: 150) }
            Row(name: "Open with App") {
                Menu(p.appName ?? "Never") {
                    Button("Choose App…") { Studio.chooseApp { path, name in if let id = Bundle(path: path)?.bundleIdentifier { let pid = p.id; s.store.edit { l in for i in l.pages.indices { if l.pages[i].id == pid { l.pages[i].app = id; l.pages[i].appName = name } else if l.pages[i].app == id { l.pages[i].app = nil; l.pages[i].appName = nil } } } } } }
                    if p.app != nil { Button("Never") { s.edit { $0.app = nil; $0.appName = nil } } }
                }.fixedSize()
            }
        }
        if p.app != nil { Text("This page appears when you switch to \(p.appName ?? "the app"), and the last one comes back when you leave it.").foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true) }
        HStack(spacing: 16) {
            Button("Duplicate") { s.copyPage() }.foregroundStyle(Color(hex: "#64b5ff"))
            Spacer()
            if n > 1 { Button("Delete Page") { s.deletePage() }.foregroundStyle(Color(hex: "#ff6961")) }
        }.buttonStyle(.plain).fontWeight(.medium)
        Button("Import Elgato Profile…") { s.chooseElgatoProfile() }.buttonStyle(.plain).foregroundStyle(Color(hex: "#64b5ff")).fontWeight(.medium)
            .help("Brings the pages of a Stream Deck profile in as new pages")
    }
}
/// a small mark in the corner of a wallpaper: it moves, or it follows the sun
struct Badge: View {
    let symbol: String
    init(_ s: String) { symbol = s }
    var body: some View { Image(systemName: symbol).font(.system(size: 8, weight: .bold)).foregroundStyle(.white).frame(width: 17, height: 17).background(.black.opacity(0.45), in: .circle).overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 0.5)) }
}
/// below the wallpapers while one is chosen that moves
struct MovingNote: View {
    @ObservedObject private var power = Power.shared
    var body: some View { Note(power.why == nil ? "This wallpaper moves, which keeps your Mac a little busy. It stops when nobody has used the Mac or the Stream Deck for 5 minutes, and in Low Power." : "This wallpaper moves, but holds still now because of Low Power.") }
}
/// which wallpaper at which time of day
struct SunPanel: View {
    @ObservedObject var s: Studio
    let sun: SunSet
    @State private var spot = ""
    var body: some View {
        if sun.id == Walls.standardSun.id {
            Button("Use My Own Pictures…") { s.ownSun() }.buttonStyle(.plain).foregroundStyle(Color(hex: "#64b5ff"))
        } else {
            VStack(spacing: 9) {
                Text("Follows the Sun").title()
                HStack(spacing: 8) {
                    ForEach(SunSet.phases, id: \.0) { ph in
                        Menu {
                            Button("Choose Your Own…") { s.choosePhoto(for: sun.id, ph.0) }
                            Divider()
                            ForEach(s.photos.map { ($0, Walls.name($0)) } + Walls.builtIn, id: \.0) { w in Button { s.editSun(sun.id) { $0[ph.0] = w.0 } } label: { if Walls.moving(w.0) != nil { Label(w.1, systemImage: "play.fill") } else { Text(w.1) } } }
                        } label: {
                            VStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.09)).frame(height: 42).overlay { if let i = Walls.whole(sun[ph.0]) { Image(nsImage: i).resizable().aspectRatio(contentMode: .fill) } }.clipShape(.rect(cornerRadius: 10, style: .continuous))
                                    .overlay { Image(systemName: ph.2).font(.system(size: 13, weight: .semibold)).shadow(radius: 3) }
                                    .overlay(alignment: .topTrailing) { if Walls.moving(sun[ph.0]) != nil { Badge("play.fill").padding(3) } }
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white, lineWidth: 2).opacity(Walls.phase() == ph.0 ? 1 : 0))
                                Text(ph.1).font(.system(size: 11)).foregroundStyle(.white.opacity(0.62))
                            }.contentShape(Rectangle())
                        }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).help("Choose the wallpaper for \(ph.1.lowercased())").accessibilityLabel(ph.1)
                    }
                }
            }
            VStack(spacing: 0) {
                Row(name: "Set Name") { Field(hint: "My Sun Set", text: Binding(get: { sun.name }, set: { v in s.editSun(sun.id, "name") { $0.name = String(v.prefix(20)) } })).frame(width: 150) }
                Row(name: "Sunrise For") { Field(hint: "Your time zone", text: $spot).frame(width: 150).help("Latitude, longitude. Empty: the place of your time zone, which can be off by half an hour") }
            }.onAppear { spot = (s.store.layout.place ?? []).map { String($0) }.joined(separator: ", ") }
                .onChange(of: spot) { _, v in
                    let n = v.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
                    if v.isEmpty { s.store.edit("place") { $0.place = nil } } else if n.count == 2, abs(n[0]) <= 90, abs(n[1]) <= 180 { s.store.edit("place") { $0.place = n } }
                }
            Button("Delete This Set") { s.deleteSun(sun.id) }.buttonStyle(.plain).foregroundStyle(Color(hex: "#ff6961"))
        }
    }
}
