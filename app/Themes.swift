// Themes: a whole page in one look. Wallpaper, glass, icons, names, dials and lights change together, in one step to undo.
import SwiftUI

struct Theme: Identifiable {
    let id, name, wall: String
    let glass: GlassLook
    let icons: [String]                                       // from the top row to the bottom one
    let bars: [String]                                        // of the dials, from the left to the right; the first one is the level of the volume too
    let sound: String
    var tintless: Bool { glass.tint == nil }                  // the volume stays white then, with a dark symbol on it
    private static func make(_ tint: String?, _ amount: Double, _ f: (inout GlassLook) -> Void) -> GlassLook { var g = GlassLook(); g.tint = tint; g.tintAmount = amount; f(&g); return g }
    static let all = [
        Theme(id: "sunset", name: "Neon Sunset", wall: "live-sunset", glass: make("#ff2d8a", 0.28) { $0.bend = 0.5; $0.light = 1.6; $0.lightWidth = 1.3; $0.color = 1.3; $0.shadow = 0.4; $0.glow = 0.3 },
              icons: ["#ffe6f3", "#ffe9e2", "#fff0d8", "#fff3cf"], bars: ["#ff2d8a", "#ff5c7a", "#ff8a5c", "#ffb04a"], sound: "#ffe3a0"),
        Theme(id: "ultra", name: "Ultraviolet", wall: "std-violet", glass: make("#7a3cff", 0.34) { $0.light = 1.5; $0.lightWidth = 1.2; $0.color = 1.35; $0.prism = 0.5; $0.glow = 0.35 },
              icons: ["#f1e6ff", "#e6dcff"], bars: ["#a24dff", "#7f5bff", "#5b7cff", "#3fb8ff"], sound: "#ff7adf"),
        Theme(id: "midnight", name: "Midnight", wall: "std-night", glass: make("#0b1a4a", 0.45) { $0.light = 1.2; $0.color = 1.15; $0.shadow = 0.6; $0.glow = 0.1 },
              icons: ["#d6e6ff", "#a9c8ff"], bars: ["#4f8cff", "#5aa2ff", "#6fbaff", "#8ad0ff"], sound: "#e6f2ff"),
        Theme(id: "rose", name: "Rose", wall: "std-dawn", glass: make("#ffb3c7", 0.30) { $0.type = "regular"; $0.frost = 0.3; $0.light = 1.3; $0.shadow = 0.25 },
              icons: ["#ffffff", "#fff1f4"], bars: ["#ff7a9c", "#ff93a6", "#ffab9e", "#ffc49a"], sound: "#fff0c2"),
        Theme(id: "meadow", name: "Meadow", wall: "std-day", glass: make("#1fae7a", 0.24) { $0.light = 1.3; $0.color = 1.2; $0.shadow = 0.3 },
              icons: ["#ffffff", "#eafff4"], bars: ["#2fd08a", "#4fd6a8", "#5cc8d6", "#5aaeff"], sound: "#fff3a8"),
        Theme(id: "graphite", name: "Graphite", wall: "std-graphite", glass: make(nil, 0.6) { $0.type = "dark"; $0.light = 1.1; $0.color = 0.6; $0.shadow = 0.55 },
              icons: ["#ffffff", "#c9cdd4"], bars: ["#f2f2f5", "#d3d6dc", "#b4b9c2", "#959ba6"], sound: "#0a84ff")]
    /// one of a list for place i of n
    static func pick(_ l: [String], _ i: Int, _ n: Int) -> String { l[n < 2 ? 0 : min(l.count - 1, i * (l.count - 1) / (n - 1))] }

    static func of(_ id: String?) -> Theme? { all.first { $0.id == id } }

    // ---------- one button ----------
    /// what you made yourself stays: name, actions, pictures and own icons. How it looked before is kept
    static func dress(_ k: inout Key, _ t: Theme, _ i: Int) {
        k.bare = KeyBare(theme: t.id, color: k.color, labelColor: k.labelColor, tint: k.tint, glass: k.glass, appLook: k.appLook); k.glass = nil
        if Kind.of(k).tall { k.tint = t.tintless ? nil : t.bars[0]; return }
        let c = pick(t.icons, i / Board.now.cols, Board.now.rows); k.color = c; k.labelColor = c; k.tint = nil
        if Apps.path(k) != nil { k.appLook = Looks.work ? AppLook(style: "clear") : nil }
    }
    /// as it was before its theme. Colors you chose since then stay
    static func plain(_ k: inout Key) {
        guard let o = k.bare else { return }
        let t = of(o.theme)
        func ours(_ c: String?, _ l: [String]?) -> Bool { c.map { l?.contains($0) == true } ?? true }
        if ours(k.color, t?.icons) { k.color = o.color }; if ours(k.labelColor, t?.icons) { k.labelColor = o.labelColor }; if ours(k.tint, t?.bars) { k.tint = o.tint }
        if k.glass == nil { k.glass = o.glass }; if k.appLook == nil || k.appLook?.style == "clear" { k.appLook = o.appLook }
        k.bare = nil
    }
    /// a button that comes to a page looks like the others there, unless it has a look of its own
    static func fit(_ k: Key, _ p: Page, _ i: Int) -> Key {
        if k.bare != nil, k.bare?.theme == p.bare?.theme { return k }
        var k = k; plain(&k)
        if let t = of(p.bare?.theme), k.color == nil, k.labelColor == nil, k.tint == nil, k.glass == nil, k.appLook == nil { dress(&k, t, i) }
        return k
    }

    // ---------- one page ----------
    /// on a page without a theme. all: the glass comes from the layout, unless this page reacts to other things
    static func dress(_ p: inout Page, _ t: Theme, _ l: Layout, all: Bool) {
        let b = Board.now, glass = t.glass.alive(p.glass ?? l.glass)
        p.bare = PageBare(theme: t.id, wall: p.wall, touch: p.touch.color, glass: p.glass, dials: p.dials)
        p.wall = t.wall; p.glass = all && glass == t.glass.alive(l.glass) ? nil : glass
        if p.touch.color != "off" { p.touch.color = "match" }
        for i in 0..<b.keys where p.slots.indices.contains(i) && p.slots[i] != nil { plain(&p.slots[i]!); dress(&p.slots[i]!, t, i) }
        guard b.dials > 0 else { return }
        let had = p.dials ?? []
        p.dials = p.knobs.enumerated().map { n, kind in
            var d = had.indices.contains(n) ? had[n] : Knob(kind: kind), l = d.look ?? KnobLook()
            l.fill = pick(t.bars, n, b.dials); l.sound = t.sound; l.ink = t.icons.last!; d.look = l; return d
        }
    }
    /// everything looks as it did before the theme. What you chose yourself since then stays: other colors, another wallpaper, other jobs for the dials
    static func undress(_ p: inout Page, _ l: Layout) {
        for i in p.slots.indices where p.slots[i]?.bare != nil { plain(&p.slots[i]!) }
        guard let w = p.bare else { return }
        let t = of(w.theme)
        p.bare = nil
        if p.wall == t?.wall { p.wall = w.wall }
        if p.touch.color == "match" { p.touch.color = w.touch }
        if let now = p.glass {          // what it reacts to is your choice, also since then
            let old = w.glass ?? l.glass ?? GlassLook(), g = old.alive(now); p.glass = w.glass == nil && g == old ? nil : g
        } else { p.glass = w.glass }
        guard let d = p.dials else { return }
        let jobs = p.knobs
        p.dials = d.enumerated().map { n, d in
            var d = d, l = d.look ?? KnobLook(); let o = w.dials.flatMap { $0.indices.contains(n) ? $0[n].look : nil } ?? KnobLook()
            if l.fill.map({ t?.bars.contains($0) == true }) ?? true { l.fill = o.fill }; if l.sound == t?.sound { l.sound = o.sound }; if l.ink == t?.icons.last { l.ink = o.ink }
            d.look = l == KnobLook() ? nil : l; return d
        }
        if w.dials == nil { var q = p; q.dials = nil; if q.knobs == jobs, p.dials!.allSatisfy({ $0.look == nil }) { p.dials = nil } }          // it never chose any
    }

    // ---------- all pages ----------
    /// the glass of all pages is yours again. keep: the pages that wear the theme get its glass as their own first
    static func release(_ l: inout Layout, keep: Bool) {
        guard let b = l.bare else { return }
        if keep { for n in l.pages.indices where l.pages[n].bare != nil && l.pages[n].glass == nil { l.pages[n].glass = l.glass } }
        let old = b.glass ?? GlassLook(), g = old.alive(l.glass); l.glass = b.glass == nil && g == old ? nil : g; l.bare = nil
    }
    /// page nil: all of them. theme nil: only takes the old one off
    static func wear(_ l: inout Layout, _ t: Theme?, page: Int?) {
        release(&l, keep: page != nil)
        let those = page.map { [$0] } ?? Array(l.pages.indices), was = l
        for n in those { undress(&l.pages[n], was); if let t { dress(&l.pages[n], t, was, all: page == nil) } }
        if page == nil, let t { l.bare = LayoutBare(glass: l.glass); l.glass = t.glass.alive(l.glass) }
    }
    /// the one a page wears, as long as nobody changed its glass or wallpaper
    static func worn(_ p: Page, _ l: Layout) -> Theme? { all.first { t in p.bare?.theme == t.id && t.wall == p.wall && (p.glass ?? l.glass).map { $0 == t.glass.alive($0) } == true } }
}
/// how things looked before a theme. All optional in the file, so older versions and older files get along
struct KeyBare: Codable, Equatable { var theme: String, color, labelColor, tint: String?, glass: GlassLook?, appLook: AppLook? }
struct PageBare: Codable, Equatable { var theme: String, wall: String, touch: String, glass: GlassLook?, dials: [Knob]? }
struct LayoutBare: Codable, Equatable { var glass: GlassLook? }
extension GlassLook {
    /// what this glass reacts to (Comes Alive) is no question of the look: it stays as it was
    func alive(_ o: GlassLook?) -> GlassLook { var g = self; if let o { g.sun = o.sun; g.album = o.album; g.voice = o.voice; g.merge = o.merge }; return g }
}
extension Studio {
    /// nil takes the theme away again
    func wear(_ t: Theme?, everywhere: Bool) {
        let i = min(pageIndex, store.layout.pages.count - 1)
        store.edit { Theme.wear(&$0, t, page: everywhere ? nil : i) }
        say(t.map { "\($0.name) on \(everywhere ? "all pages" : "this page")" } ?? "Theme removed")
    }
    func wears(everywhere: Bool) -> Bool { everywhere ? store.layout.bare != nil || store.layout.pages.contains { $0.bare != nil } : page.bare != nil }
}

/// at the top of the page settings: opens the gallery
struct ThemeRow: View {
    @ObservedObject var s: Studio
    @State private var open = false
    var body: some View {
        let w = Theme.worn(s.page, s.store.layout)
        Button { open.toggle() } label: {
            HStack(spacing: 11) {
                HStack(spacing: -9) { ForEach(["#ff2d8a", "#7a3cff", "#4f8cff", "#2fd08a"], id: \.self) { Circle().fill(Color(hex: $0).gradient).frame(width: 20, height: 20).overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1)) } }
                VStack(alignment: .leading, spacing: 1) { Text("Themes").fontWeight(.semibold); Text(w?.name ?? "One look for the page").font(.system(size: 11)).foregroundStyle(.white.opacity(0.62)) }
                Spacer(minLength: 0); Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
            }.padding(11).background(.white.opacity(0.09), in: .rect(cornerRadius: 14, style: .continuous)).contentShape(Rectangle())
        }.buttonStyle(.plain).popover(isPresented: $open, arrowEdge: .leading) { ThemeGallery(s: s) }.accessibilityLabel("Themes").accessibilityValue(w?.name ?? "None")
    }
}
struct ThemeGallery: View {
    @ObservedObject var s: Studio
    var body: some View {
        let on = Theme.worn(s.page, s.store.layout)
        VStack(alignment: .leading, spacing: 13) {
            VStack(alignment: .leading, spacing: 3) { Text("Themes").font(.system(size: 17, weight: .bold)); Text("Wallpaper, glass, icons, dials and lights in one look. Your buttons, names and own icons stay.").foregroundStyle(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true) }
            Picker("", selection: $s.widely) { Text("This Page").tag(false); Text("All Pages").tag(true) }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("Where a theme is used")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 11), count: 2), spacing: 12) {
                ForEach(Theme.all) { t in
                    Button { s.wear(t, everywhere: s.widely) } label: { VStack(spacing: 6) { sample(t).overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(.white, lineWidth: 2.5).opacity(on?.id == t.id ? 1 : 0)); Text(t.name).fontWeight(on?.id == t.id ? .semibold : .regular) }.contentShape(Rectangle()) }
                        .buttonStyle(.plain).accessibilityLabel(t.name).accessibilityAddTraits(on?.id == t.id ? .isSelected : [])
                }
            }
            HStack { Button("Remove Theme") { s.wear(nil, everywhere: s.widely) }.help("Brings back how it looked before").disabled(!s.wears(everywhere: s.widely)).opacity(s.wears(everywhere: s.widely) ? 1 : 0.4); Spacer(); Text("⌘Z takes it back").foregroundStyle(.white.opacity(0.55)) }.buttonStyle(.plain).foregroundStyle(Color(hex: "#64b5ff"))
        }.padding(16).frame(width: 380).font(.system(size: 13)).foregroundStyle(.white).environment(\.colorScheme, .dark)
    }
    /// two keys and a bar on its wallpaper
    private func sample(_ t: Theme) -> some View {
        RoundedRectangle(cornerRadius: 15, style: .continuous).fill(.black).frame(height: 92)
            .overlay { if let i = Walls.whole(t.wall) { Image(nsImage: i).resizable().aspectRatio(contentMode: .fill) } }
            .overlay {
                HStack(spacing: 9) { ForEach(Array(["play.fill", "timer", "folder.fill"].enumerated()), id: \.offset) { n, icon in
                    let round = RoundedRectangle(cornerRadius: 11, style: .continuous)
                    round.fill(Color(hex: t.glass.tint ?? "#1c1c1e").opacity(t.glass.tint == nil ? 0.45 : t.glass.tintAmount)).frame(width: 40, height: 40)
                        .overlay(round.strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.12), .white.opacity(0.4)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
                        .overlay(Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color(hex: Theme.pick(t.icons, n, 3))))
                } }.offset(y: -8)
            }
            .overlay(alignment: .bottom) { HStack(spacing: 4) { ForEach(t.bars, id: \.self) { Capsule().fill(Color(hex: $0)).frame(height: 5) } }.frame(width: 138).padding(.bottom, 11) }
            .overlay(alignment: .topTrailing) { if Walls.moving(t.wall) != nil { Badge("play.fill").padding(6) } }
            .clipShape(.rect(cornerRadius: 15, style: .continuous))
    }
}
