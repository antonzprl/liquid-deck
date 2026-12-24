// The icon editor: takes the place of library, deck and settings while you make an icon. Laid out like Apple's Icon Composer.
import SwiftUI

struct IconEditor: View {
    @ObservedObject var s: Studio
    @ObservedObject var d: IconDesk
    var body: some View {
        HStack(spacing: 10) {
            LayerList(s: s, d: d).frame(width: 238).panel()
            VStack(spacing: 10) {
                IconCanvas(s: s, d: d).frame(maxWidth: .infinity, maxHeight: .infinity)
                GeometryReader { g in
                    HStack(spacing: 10) {
                        MiniDeck(s: s, d: d, faces: s.faces).frame(width: max(100, min(290, g.size.width - 340))).panel()
                        StylePicker(d: d).frame(maxWidth: .infinity, maxHeight: .infinity).panel()
                    }
                }.frame(height: 178)
            }.frame(maxWidth: .infinity)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch d.sel {
                    case .back: BackSettings(d: d, page: s.store.layout.look(s.page, nil))
                    case .layer(let id): if let (p, l) = d.layer(id) { LayerSettings(d: d, part: p, l: l).id(id) }
                    case .part(let id): if let p = d.part(id) { PartSettings(d: d, p: p).id(id) }
                    }
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            }.scrollIndicators(.never).font(.system(size: 13)).frame(width: 278).panel()
        }
    }
}
private let blue = Color(hex: "#64b5ff")

// ---------- left: layers and your icons ----------
/// a layer drawn small in its colors
struct LayerThumb: View {
    let l: IconLayer, fill: Fill, size: CGFloat
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).fill(.white.opacity(0.13)).frame(width: size, height: size).overlay {
            if let p = IconArt.piece(l, 128) {
                let i = Image(decorative: p.image, scale: 1).resizable().interpolation(.high)
                if fill.kind == "own" { i.aspectRatio(contentMode: .fit).padding(size * 0.14) }
                else { i.renderingMode(.template).aspectRatio(contentMode: .fit).foregroundStyle(LinearGradient(colors: [Color(hex: String(fill.a.prefix(7))), Color(hex: String((fill.kind == "gradient" ? fill.b : fill.a).prefix(7)))], startPoint: .top, endPoint: .bottom)).padding(size * 0.18) }
            }
        }
    }
}
struct BackThumb: View {
    let icon: Icon, fill: Fill, size: CGFloat
    var body: some View {
        let r = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        Group {
            if icon.glass { r.fill(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing)).overlay(r.strokeBorder(.white.opacity(0.5), lineWidth: 1)) }
            else { r.fill(LinearGradient(colors: [Color(hex: String(fill.a.prefix(7))), Color(hex: String((fill.kind == "gradient" ? fill.b : fill.a).prefix(7)))], startPoint: .top, endPoint: .bottom)).overlay(r.strokeBorder(.white.opacity(0.35), lineWidth: 1)) }
        }.frame(width: size, height: size)
    }
}
struct LayerList: View {
    @ObservedObject var s: Studio
    @ObservedObject var d: IconDesk
    @ObservedObject private var mine = Icons.shared
    @State private var held: (line: IconDesk.Line, y: CGFloat, x: CGFloat)?
    @State private var symbols = false
    static let step: CGFloat = 40
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(spacing: 8) {
                    HStack { Text("Layers").title()
                        if case .layer(let id) = d.sel, let (p, _) = d.layer(id), !p.folder { Button("Group") { d.group() }.buttonStyle(.plain).foregroundStyle(blue).font(.system(size: 12)).help("Layers in a group are one piece of glass") } }
                    let l = d.lines
                    VStack(spacing: 0) {
                        ForEach(l) { x in row(x).frame(height: Self.step).opacity(held?.line.id == x.id ? 0.35 : 1) }
                    }
                    .overlay(alignment: .topLeading) {
                        if let h = held { let t = target(h.y, h.x)
                            row(h.line).frame(height: Self.step).background(.black.opacity(0.35), in: .rect(cornerRadius: 11, style: .continuous)).offset(y: h.y - Self.step / 2).allowsHitTesting(false).shadow(color: .black.opacity(0.4), radius: 8, y: 4).opacity(0.85)
                            if t.onto == nil { Capsule().fill(.white).frame(height: 3).shadow(color: .black.opacity(0.6), radius: 2).padding(.leading, t.inside ? 24 : 4).offset(y: CGFloat(t.gap) * Self.step - 1.5) }      // where it would land
                        }
                    }
                    .coordinateSpace(.named("layers"))
                    Line(name: "Background", on: d.sel == .back, off: false) { BackThumb(icon: d.icon, fill: d.back, size: 28) } more: { EmptyView() }
                        .frame(height: Self.step).onTapGesture { d.sel = .back }.accessibilityAddTraits(.isButton).accessibilityAction { d.sel = .back }
                }
                VStack(spacing: 8) {
                    Text("Add a Layer").title()
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                        tile("Symbol", "star.fill") { symbols = true }.popover(isPresented: $symbols, arrowEdge: .trailing) { IconPicker(key: Key(kind: "blank"), letters: false) { d.add("symbol", $0); symbols = false } }
                        tile("Text", "textformat") { d.add("text", "Aa") }
                        tile("Emoji", "face.smiling") { d.add("emoji", "🚀") }
                        Menu { ForEach(IconArt.shapes, id: \.0) { x in Button(x.1) { d.add("shape", x.0) } } } label: { face("Shape", "square.on.circle") }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                        tile("Picture", "photo") { d.addPicture() }
                        tile("App Icon", "app.fill") { d.addApp() }
                    }
                }
                VStack(spacing: 8) {
                    Text("My Icons").title()
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 8) {
                        Button { s.openIcon(nil, slot: d.slot) } label: { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.09)).frame(width: 44, height: 44).overlay(Image(systemName: "plus").font(.system(size: 16, weight: .medium))) }.buttonStyle(.plain).help("New icon").accessibilityLabel("New icon")
                        ForEach(mine.all) { i in OwnCell(s: s, icon: i, on: i.id == d.icon.id, size: 44) { if i.id != d.icon.id { s.openIcon(i, slot: d.slot) } } }
                    }
                }
            }.padding(14)
        }.scrollIndicators(.never).font(.system(size: 13))
    }
    private func tile(_ n: String, _ i: String, _ f: @escaping () -> Void) -> some View { Button(action: f) { face(n, i) }.buttonStyle(.plain) }
    private func face(_ n: String, _ i: String) -> some View {
        VStack(spacing: 5) { Image(systemName: i).font(.system(size: 16, weight: .semibold)).frame(height: 19); Text(n).font(.system(size: 11)) }
            .frame(maxWidth: .infinity).frame(height: 54).background(.white.opacity(0.09), in: .rect(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
    }
    /// where a held line would land
    private func target(_ y: CGFloat, _ x: CGFloat) -> (gap: Int, onto: String?, inside: Bool) {
        let l = d.lines, n = y / Self.step, k = Int(n)
        if let h = held, !h.line.folder, l.indices.contains(k), l[k].folder, d.icon.parts[l[k].part].id != d.icon.parts[h.line.part].id, n - CGFloat(k) > 0.25, n - CGFloat(k) < 0.75 { return (k, l[k].id, true) }
        let g = max(0, min(l.count, Int(n.rounded())))
        return (g, nil, held?.line.folder != true && (g < l.count && l[g].inside || x > 14 && g > 0 && (l[g - 1].inside || l[g - 1].folder)))
    }
    private func row(_ x: IconDesk.Line) -> some View {
        let on = d.sel == x.sel, target = held.map { self.target($0.y, $0.x).onto == x.id } ?? false
        return Line(name: x.name, on: on, off: x.hidden) {
            if x.folder {
                Button { if d.shut.remove(x.id) == nil { d.shut.insert(x.id) } } label: { Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).rotationEffect(.degrees(d.shut.contains(x.id) ? 0 : 90)).frame(width: 14, height: 28).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("Show layers")
                Image(systemName: "folder.fill").font(.system(size: 15)).frame(width: 22)
            } else if let k = x.layer { let l = d.icon.parts[x.part].layers[k]; LayerThumb(l: l, fill: d.fill(l), size: 28).padding(.leading, x.inside ? 20 : 0) }
        } more: {
            Button { d.hide(x) } label: { Image(systemName: x.hidden ? "eye.slash" : "eye").font(.system(size: 12)).frame(width: 24, height: 28).contentShape(Rectangle()).opacity(x.hidden ? 1 : 0.55) }.buttonStyle(.plain).help(x.hidden ? "Show" : "Hide").accessibilityLabel(x.hidden ? "Show \(x.name)" : "Hide \(x.name)")
        }
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color(hex: "#0a84ff"), lineWidth: 2).padding(.vertical, 1).opacity(target ? 1 : 0))
        .gesture(DragGesture(minimumDistance: 5, coordinateSpace: .named("layers"))
            .onChanged { g in held = (x, g.location.y, g.translation.width) }
            .onEnded { g in let t = self.target(g.location.y, g.translation.width); held = nil; d.move(x, gap: t.gap, onto: t.onto, right: t.inside) })
        .onTapGesture { d.sel = x.sel }
        .contextMenu {
            Button("Duplicate") { d.sel = x.sel; d.duplicate() }
            if x.folder { Button("Ungroup") { d.ungroup(x.id) } } else if !x.inside { Button("Group") { d.sel = x.sel; d.group() } }
            Button("Delete", role: .destructive) { d.sel = x.sel; d.remove() }
        }
        .accessibilityElement(children: .contain).accessibilityAddTraits(on ? .isSelected : [])
    }
}
/// a line in the list of layers
private struct Line<A: View, B: View>: View {
    let name: String, on: Bool, off: Bool
    @ViewBuilder var lead: A
    @ViewBuilder var more: B
    var body: some View {
        HStack(spacing: 8) { lead; Text(name).lineLimit(1).truncationMode(.tail).opacity(off ? 0.45 : 1); Spacer(minLength: 0); more }
            .padding(.leading, 6).padding(.trailing, 4).frame(maxWidth: .infinity, alignment: .leading).frame(height: 38)
            .background(on ? AnyShapeStyle(Color(hex: "#0a84ff")) : AnyShapeStyle(.white.opacity(0.0001)), in: .rect(cornerRadius: 11, style: .continuous)).contentShape(Rectangle())
    }
}
/// one of your icons to choose from
struct OwnCell: View {
    @ObservedObject var s: Studio
    let icon: Icon, on: Bool, size: CGFloat, tap: () -> Void
    var body: some View {
        Button(action: tap) {
            ZStack {
                if icon.onGlass { RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).fill(LinearGradient(colors: [.white.opacity(0.32), .white.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing)).padding(size * 0.05) }
                if let f = Icons.shared.face(icon.id) { let z = size * 0.9 / Apps.body; Image(decorative: f.image, scale: 1).resizable().interpolation(.high).frame(width: z, height: z) }
            }.frame(width: size, height: size).overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).strokeBorder(on ? Color(hex: "#0a84ff") : .clear, lineWidth: 2.5).padding(-1.5)).contentShape(Rectangle())
        }.buttonStyle(.plain).help(icon.name).accessibilityLabel(icon.name)
            .contextMenu {
                Button("Edit…") { s.openIcon(icon, slot: s.desk?.slot) }
                Button("Duplicate") { var c = icon; c.id = Icon.new(); c.name += " Copy"; Icons.shared.save(c) }
                Button("Delete…", role: .destructive) { s.deleteIcon(icon) }
            }
    }
}

// ---------- middle: the icon ----------
struct IconCanvas: View {
    @ObservedObject var s: Studio
    @ObservedObject var d: IconDesk
    @State private var mode = 0                               // of the drag: 1 moving, 2 changing the size
    @State private var monitor: Any?
    var body: some View {
        GeometryReader { g in
            let S = min(g.size.width, g.size.height, 620), T = S * 78.72 / 96, m = (S - T) / 2, u = T / 1024
            let page = s.store.layout.pages.first { $0.id == d.page } ?? s.page
            ZStack {
                Slice(wall: page.wall, i: d.slot ?? 1).allowsHitTesting(false)          // reaches further than you see: it would take the clicks of the list
                if GlassLayer.works { SceneView(input: { var i = SceneInput(); i.look = s.store.layout.look(page, d.slot); wear(&i, d.icon, d.image, nil); i.look.size = 1; i.look.shadow = max(0.3, i.look.shadow); i.below = Walls.slices(page.wall); return i }(), unit: S / 96) }
                else { IconFace(image: d.image, glass: d.icon.onGlass, size: T) }
                ZStack(alignment: .topLeading) {
                    Color.clear.contentShape(Rectangle())
                    if d.guides.x { Rectangle().fill(Color(hex: "#ffd60a")).frame(width: 1, height: T).offset(x: S / 2 - 0.5, y: m) }
                    if d.guides.y { Rectangle().fill(Color(hex: "#ffd60a")).frame(width: T, height: 1).offset(x: m, y: S / 2 - 0.5) }
                    if let b = d.box {
                        let r = CGRect(x: m + b.minX * u, y: m + b.minY * u, width: b.width * u, height: b.height * u)
                        Rectangle().strokeBorder(.white.opacity(0.55), lineWidth: 3).frame(width: r.width + 4.5, height: r.height + 4.5).offset(x: r.minX - 2.25, y: r.minY - 2.25)       // blue on blue would be gone
                        Rectangle().strokeBorder(Color(hex: "#0a84ff"), lineWidth: 1.5).frame(width: r.width + 3, height: r.height + 3).offset(x: r.minX - 1.5, y: r.minY - 1.5)
                        ForEach(knobs(r).indices, id: \.self) { k in let p = knobs(r)[k]; Circle().fill(.white).overlay(Circle().strokeBorder(Color(hex: "#0a84ff"), lineWidth: 1.5)).frame(width: 9, height: 9).offset(x: p.x - 4.5, y: p.y - 4.5) }
                    }
                }.frame(width: S, height: S)
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                        .onChanged { e in
                            let q = CGPoint(x: (e.startLocation.x - m) / u, y: (e.startLocation.y - m) / u)
                            if mode == 0 {
                                if let b = d.box, knobs(CGRect(x: m + b.minX * u, y: m + b.minY * u, width: b.width * u, height: b.height * u)).contains(where: { hypot($0.x - e.startLocation.x, $0.y - e.startLocation.y) < 10 }) { mode = 2; d.grab() }
                                else { let h = d.hit(q); d.sel = h ?? .back; mode = h == nil ? 3 : 1; d.grab() }
                            }
                            if mode == 1, hypot(e.translation.width, e.translation.height) > 2 { d.drag(CGSize(width: e.translation.width / u, height: e.translation.height / u)) }
                            if mode == 2, let b = start { let c = CGPoint(x: m + b.midX * u, y: m + b.midY * u); d.resize(hypot(e.location.x - c.x, e.location.y - c.y) / max(4, hypot(e.startLocation.x - c.x, e.startLocation.y - c.y))) }
                            if mode == 2, start == nil { start = d.box }
                        }
                        .onEnded { _ in mode = 0; start = nil; d.release() })
                    .accessibilityLabel("Icon").accessibilityHint("Click a layer to change it, drag it to move it")
            }
            .frame(width: S, height: S).clipShape(.rect(cornerRadius: S * 0.147, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: S * 0.147, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1))
            .shadow(color: .black.opacity(0.4), radius: 24, y: 14).frame(width: g.size.width, height: g.size.height)
        }
        .onAppear { monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            guard let w = e.window, w.contentView is FirstClick<RootView>, !(w.firstResponder is NSTextView) else { return e }
            return d.key(e.keyCode, e.modifierFlags) ? nil : e
        } }
        .onDisappear { if let m = monitor { NSEvent.removeMonitor(m) }; monitor = nil }
    }
    @State private var start: CGRect?                         // what is being resized, as it was
    private func knobs(_ r: CGRect) -> [CGPoint] { [r.minX, r.midX, r.maxX].flatMap { x in [r.minY, r.midY, r.maxY].map { CGPoint(x: x, y: $0) } }.enumerated().filter { $0.offset != 4 }.map(\.element) }
}
/// the page with the icon in its place, as it will look on the deck
struct MiniDeck: View {
    @ObservedObject var s: Studio
    @ObservedObject var d: IconDesk
    @ObservedObject var faces: Faces
    var body: some View {
        let b = Board.now, f = b.face, lay = s.store.layout, page = lay.pages.first { $0.id == d.page } ?? s.page, free = d.slot ?? (0..<b.keys).first { !s.whole($0) && page.own($0) == nil } ?? (0..<b.keys).last { !s.whole($0) }
        GeometryReader { g in
            let k = min((g.size.width - 20) / f.width, (g.size.height - 20) / f.height)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: b.corner * k, style: .continuous).fill(Color(hex: b.art != nil ? "#050507" : "#27282c")).padding(b.art != nil ? 4 * k : 0)
                ForEach(0..<b.keys, id: \.self) { i in
                    let r = Studio.rect(i), one = s.whole(i), key = page.own(i)
                    if !one || b.pair(i) == i {
                        ZStack {
                            Slice(wall: page.wall, i: i, tall: one)
                            if i == free { face(page, i, page.own(i)) }
                            else if let key {
                                if GlassLayer.works, faces.now["\(page.id)-\(one ? i + b.cols : i)"]?.glass != nil { SceneView(input: lay.scene(page, i, faces, s.alive), unit: k) }
                                else if one { Tall(key: key, k: k) } else { Chip(key: key, size: 78.7 * k) }
                            }
                        }.frame(width: 96 * k, height: (one ? 222 : 96) * k).clipped().offset(x: r.minX * k, y: r.minY * k)
                    }
                }
                if b.infobar { let (r, small) = Studio.barShown; BarView(s: s, faces: faces, k: k * small).frame(width: r.width * k, height: r.height * k).offset(x: r.minX * k, y: r.minY * k) }
                if let art = b.art { Image(decorative: art, scale: 2).resizable().interpolation(.high).frame(width: f.width * k, height: f.height * k) }
            }.frame(width: f.width * k, height: f.height * k).allowsHitTesting(false).frame(width: g.size.width, height: g.size.height)
        }.accessibilityElement(children: .ignore).accessibilityLabel("Preview on the Stream Deck")
    }
    @ViewBuilder private func face(_ page: Page, _ i: Int, _ key: Key?) -> some View {
        let k = Board.now.keys > i ? key : nil
        GeometryReader { g in
            if GlassLayer.works { SceneView(input: { var n = SceneInput(); n.look = s.store.layout.look(page, i); wear(&n, d.icon, d.image, nil); n.below = Walls.slices(page.wall); if let l = k?.label, !l.isEmpty { n.named = k?.labelAt == "top" ? -1 : 1; n.image = faces.now["\(page.id)-\(i)"]?.image }; return n }(), unit: g.size.width / 96) }
            else { IconFace(image: d.image, glass: d.icon.onGlass, size: g.size.width * 0.82).position(x: g.size.width / 2, y: g.size.height / 2) }
        }
    }
}
struct StylePicker: View {
    @ObservedObject var d: IconDesk
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Style").title()
            HStack(spacing: 0) {
                ForEach(Icon.Style.allCases, id: \.self) { t in
                    let on = d.icon.worn == t
                    Button { d.edit { $0.style = t.rawValue } } label: {
                        VStack(spacing: 5) {
                            ZStack {
                                if d.icon.glass || t == .clear { RoundedRectangle(cornerRadius: 17, style: .continuous).fill(LinearGradient(colors: [.white.opacity(0.32), .white.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 64, height: 64) }
                                if let i = d.thumbs[t] { Image(decorative: i, scale: 1).resizable().interpolation(.high).frame(width: 64 / Apps.body, height: 64 / Apps.body) }
                            }.frame(width: 64, height: 64).padding(4).overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white, lineWidth: 2.5).opacity(on ? 1 : 0))
                            Text(t.name).font(.system(size: 11)).foregroundStyle(.white.opacity(on ? 1 : 0.62))
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).frame(maxWidth: .infinity).accessibilityLabel(t.name).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            if d.icon.worn == .tinted { Swatches(first: "White", clear: false, value: d.icon.tint == "#ffffff" ? nil : d.icon.tint) { c in d.edit("tint") { $0.tint = c ?? "#ffffff" } } }
            else { Text(d.icon.worn == .clear ? "One color on live glass, as on the home screen." : d.icon.worn == .dark ? "Colors you change now are only for Dark." : "Four looks of the same icon.").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)) }
        }.padding(14).frame(maxHeight: .infinity, alignment: .top)
    }
}

// ---------- right: settings ----------
/// how something is colored
private struct FillSettings: View {
    let fill: Fill, own: Bool, set: (String, @escaping (inout Fill) -> Void) -> Void
    var body: some View {
        VStack(spacing: 9) {
            HStack { Text("Fill").title(); Menu1(options: (own ? [("own", "Its Own Colors")] : []) + [("color", "Color"), ("soft", "Soft Gradient"), ("gradient", "Gradient")], value: Binding(get: { fill.kind }, set: { v in set("") { f in if v == "gradient", f.kind != "gradient" { f.b = IconRender.hex(IconRender.rgb(f.a).map { $0 * 0.55 }) }; f.kind = v } })) }
            if fill.kind != "own" { dots(fill.a, "a") { $0.a = $1 } }
            if fill.kind == "gradient" {
                dots(fill.b, "b") { $0.b = $1 }
                Capsule().fill(LinearGradient(colors: [Color(hex: String(fill.a.prefix(7))), Color(hex: String(fill.b.prefix(7)))], startPoint: .leading, endPoint: .trailing)).frame(height: 12).overlay(Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 1))
                Dial(name: "Direction", value: Binding(get: { fill.angle }, set: { v in set("angle") { $0.angle = v } }), range: -180...180, step: 15, unit: .degrees)
            }
        }
    }
    private func dots(_ c: String, _ k: String, _ put: @escaping (inout Fill, String) -> Void) -> some View { let c = String(c.prefix(7)); return Swatches(first: "White", clear: false, value: c == "#ffffff" ? nil : c) { n in set(k) { put(&$0, n ?? "#ffffff") } } }
}
/// the glass of a layer or a group
private struct GlassSettings: View {
    @ObservedObject var d: IconDesk
    let p: IconPart
    var body: some View {
        VStack(spacing: 2) {
            Row(name: "Light Edge") { Toggle("", isOn: Binding(get: { p.light }, set: { v in d.change(part: p.id) { $0.light = v } })).toggleStyle(.switch).labelsHidden().accessibilityLabel("Light Edge") }
            Dial(name: "Translucency", value: Binding(get: { p.clear }, set: { v in d.change(part: p.id, "clear") { $0.clear = v } }), range: 0...1).help("How much you see through it")
            Dial(name: "Blur", value: Binding(get: { p.blur }, set: { v in d.change(part: p.id, "blur") { $0.blur = v } }), range: 0...1).help("Softens the layers behind it. You see it when the layer is translucent")
        }
    }
}
private struct ShadowSettings: View {
    @ObservedObject var d: IconDesk
    let p: IconPart
    var body: some View {
        VStack(spacing: 2) {
            Row(name: "Shadow") { Menu1(options: [("none", "None"), ("neutral", "Neutral"), ("color", "Colored")], value: Binding(get: { p.shadow }, set: { v in d.change(part: p.id) { $0.shadow = v } })) }
            if p.shadow != "none" { Dial(name: "Strength", value: Binding(get: { p.depth }, set: { v in d.change(part: p.id, "depth") { $0.depth = v } }), range: 0...1) }
        }
    }
}
private struct PlaceSettings: View {
    let x, y, scale: Double, set: (String, Double) -> Void
    var body: some View {
        VStack(spacing: 2) {
            HStack { Text("Position").title(); if x != 0 || y != 0 { Button("Center") { set("center", 0) }.buttonStyle(.plain).foregroundStyle(blue).font(.system(size: 12)) } }
            Dial(name: "Across", value: Binding(get: { x }, set: { set("x", $0) }), range: -600...600, step: 20, home: 0, unit: .points)
            Dial(name: "Down", value: Binding(get: { y }, set: { set("y", $0) }), range: -600...600, step: 20, home: 0, unit: .points)
            Dial(name: "Size", value: Binding(get: { scale }, set: { set("scale", $0) }), range: 0.05...3, step: 0.05, home: 1)
        }
    }
}
private let mixes = [("normal", "Normal"), ("multiply", "Multiply"), ("screen", "Screen"), ("overlay", "Overlay"), ("darken", "Darken"), ("lighten", "Lighten"), ("hard-light", "Hard Light"), ("soft-light", "Soft Light"), ("plus-darker", "Plus Darker"), ("plus-lighter", "Plus Lighter")]
struct LayerSettings: View {
    @ObservedObject var d: IconDesk
    let part: IconPart, l: IconLayer
    @State private var symbols = false
    private func set(_ k: String, _ f: @escaping (inout IconLayer) -> Void) { d.change(layer: l.id, k, f) }
    var body: some View {
        Head(title: l.name.isEmpty ? IconDesk.title(l.kind, l.content) : l.name, detail: ["symbol": "Symbol", "text": "Text", "emoji": "Emoji", "shape": "Shape", "picture": "Picture", "app": "App Icon"][l.kind] ?? "Layer") { LayerThumb(l: l, fill: d.fill(l), size: 52) }
        VStack(spacing: 0) {
            Row(name: "Name") { Field(hint: "Layer", text: Binding(get: { l.name }, set: { v in set("name") { $0.name = String(v.prefix(30)) } })).frame(width: 150) }
            switch l.kind {
            case "symbol": Row(name: "Symbol") { Button("Change…") { symbols = true }.popover(isPresented: $symbols, arrowEdge: .leading) { IconPicker(key: Key(kind: "blank", icon: l.content), letters: false) { n in set("") { if $0.name == IconDesk.title("symbol", $0.content) { $0.name = IconDesk.title("symbol", n) }; $0.content = n } } } }
            case "text":
                Row(name: "Text") { Field(hint: "Aa", text: Binding(get: { l.content }, set: { v in set("text") { $0.content = String(v.prefix(12)) } })).frame(width: 150) }
                Row(name: "Weight") { Menu1(options: IconArt.weights.map { ($0.0, $0.0.capitalized) }, value: Binding(get: { l.weight ?? "bold" }, set: { v in set("") { $0.weight = v } })) }
            case "emoji": Row(name: "Emoji") { Field(hint: "🚀", text: Binding(get: { l.content }, set: { v in if let c = v.last { set("text") { $0.content = String(c) } } })).frame(width: 60) }
            case "shape": Row(name: "Shape") { Menu1(options: IconArt.shapes, value: Binding(get: { l.content }, set: { v in set("") { if $0.name == IconDesk.title("shape", $0.content) { $0.name = IconDesk.title("shape", v) }; $0.content = v } })) }
            default: EmptyView()
            }
        }
        if d.icon.worn == .clear || d.icon.worn == .tinted { Text("\(d.icon.worn.name) shows every icon in one color. Its own colors come back with Default.").foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true) }
        else { FillSettings(fill: d.fill(l), own: ["picture", "emoji", "app"].contains(l.kind)) { k, f in d.fill(layer: l.id, k, f) } }
        Dial(name: "Opacity", value: Binding(get: { l.opacity }, set: { v in set("opacity") { $0.opacity = v } }), range: 0...1)
        VStack(spacing: 0) {
            HStack { Text("Liquid Glass").title(); Toggle("", isOn: Binding(get: { l.glass }, set: { v in set("") { $0.glass = v } })).toggleStyle(.switch).labelsHidden().accessibilityLabel("Liquid Glass") }.padding(.bottom, 8)
            if part.folder {
                Text("Light edge, translucency, blur and shadow belong to the whole group.").foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Button("Go to “\(part.name)”") { d.sel = .part(part.id) }.buttonStyle(.plain).foregroundStyle(blue).padding(.top, 6).frame(maxWidth: .infinity, alignment: .leading)
            } else { if l.glass { GlassSettings(d: d, p: part) }; ShadowSettings(d: d, p: part) }
            Row(name: "Blend") { Menu1(options: mixes, value: Binding(get: { l.blend }, set: { v in set("") { $0.blend = v } })) }
        }
        PlaceSettings(x: l.x, y: l.y, scale: l.scale) { k, v in set(k) { switch k { case "x": $0.x = v; case "y": $0.y = v; case "scale": $0.scale = v; default: $0.x = 0; $0.y = 0 } } }
        HStack { Button("Duplicate") { d.duplicate() }.foregroundStyle(blue).help("⌘D"); Spacer(); Button("Delete Layer") { d.remove() }.foregroundStyle(Color(hex: "#ff6961")) }.buttonStyle(.plain).fontWeight(.medium)
    }
}
struct PartSettings: View {
    @ObservedObject var d: IconDesk
    let p: IconPart
    private func set(_ k: String, _ f: @escaping (inout IconPart) -> Void) { d.change(part: p.id, k, f) }
    var body: some View {
        Head(title: p.name.isEmpty ? "Group" : p.name, detail: "\(p.layers.count) layer\(p.layers.count == 1 ? "" : "s"), one piece of glass") { Image(systemName: "folder.fill").font(.system(size: 24)).frame(width: 52, height: 52).background(.white.opacity(0.13), in: .rect(cornerRadius: 14, style: .continuous)) }
        Row(name: "Name") { Field(hint: "Group", text: Binding(get: { p.name }, set: { v in set("name") { $0.name = String(v.prefix(30)) } })).frame(width: 150) }
        Dial(name: "Opacity", value: Binding(get: { p.opacity }, set: { v in set("opacity") { $0.opacity = v } }), range: 0...1)
        VStack(spacing: 0) {
            Text("Liquid Glass").title().padding(.bottom, 8); GlassSettings(d: d, p: p); ShadowSettings(d: d, p: p)
            Row(name: "Blend") { Menu1(options: mixes, value: Binding(get: { p.blend }, set: { v in set("") { $0.blend = v } })) }
        }
        PlaceSettings(x: p.x, y: p.y, scale: p.scale) { k, v in set(k) { switch k { case "x": $0.x = v; case "y": $0.y = v; case "scale": $0.scale = v; default: $0.x = 0; $0.y = 0 } } }
        HStack { Button("Ungroup") { d.ungroup(p.id) }.foregroundStyle(blue); Spacer(); Button("Delete Group") { d.remove() }.foregroundStyle(Color(hex: "#ff6961")) }.buttonStyle(.plain).fontWeight(.medium)
    }
}
struct BackSettings: View {
    @ObservedObject var d: IconDesk
    let page: GlassLook
    var body: some View {
        let i = d.icon, kind = i.glass ? "glass" : d.back.kind == "gradient" ? "gradient" : "color"
        Head(title: "Background", detail: i.glass ? "Live glass over the wallpaper" : "The shape of an app icon") { BackThumb(icon: i, fill: d.back, size: 52) }
        Row(name: "Icon Name") { Field(hint: "My Icon", text: Binding(get: { i.name }, set: { v in d.edit("name") { $0.name = String(v.prefix(30)) } })).frame(width: 140) }
        Picker("", selection: Binding(get: { kind }, set: { v in
            if v == "glass" { d.edit { $0.glass = true } } else {
                let dark = i.worn == .dark
                d.edit { n in n.glass = false; var f = dark ? n.dark ?? IconRender.night : n.back
                    if v == "gradient", f.kind != "gradient" { f.b = IconRender.hex(IconRender.rgb(f.a).map { $0 * 0.55 }) }; f.kind = v == "gradient" ? "gradient" : "soft"
                    if dark { n.dark = f } else { n.back = f } }
            }
        })) { Text("Liquid Glass").tag("glass"); Text("Color").tag("color"); Text("Gradient").tag("gradient") }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("Background")
        if i.glass { glass(i) }
        else if i.worn == .clear || i.worn == .tinted { Text(i.worn == .clear ? "Clear replaces the background with live glass." : "Tinted uses a dark background in the color you choose below.").foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true) }
        else {
            FillSettings(fill: d.back, own: false) { k, f in d.back(k, f) }
            if i.worn == .dark, i.dark != nil { Button("Use Apple’s Dark Background") { d.edit { $0.dark = nil } }.buttonStyle(.plain).foregroundStyle(blue) }
        }
    }
    private func glass(_ i: Icon) -> some View {
        let l = i.look ?? page
        func put(_ k: String, _ f: @escaping (inout GlassLook) -> Void) { d.edit("look" + k) { n in var g = n.look ?? page; f(&g); n.look = g } }
        func bind(_ p: WritableKeyPath<GlassLook, Double>, _ k: String) -> Binding<Double> { Binding(get: { l[keyPath: p] }, set: { v in put(k) { $0[keyPath: p] = v } }) }
        return Group {
            Switch("Same Glass as the Page", i.look == nil) { v in d.edit { $0.look = v ? nil : page } }
            if i.look != nil {
                VStack(spacing: 9) { Text("Glass Tint").title(); Swatches(first: "Clear", clear: true, value: l.tint) { c in put("tint") { $0.tint = c } } }
                VStack(spacing: 2) {
                    if l.tint != nil { Dial(name: "Tint Strength", value: bind(\.tintAmount, "amount"), range: 0.1...1) }
                    Dial(name: "Frost", value: bind(\.frost, "frost"), range: 0...1)
                    Dial(name: "Bending", value: bind(\.bend, "bend"), range: 0...3, step: 0.25)
                    Dial(name: "Edge Light", value: bind(\.light, "light"), range: 0...2)
                }
            }
            Text("The wallpaper shines through this glass and moves with it, like on every other glass button.").foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// ---------- the row at the top ----------
/// left: back, and the name of the icon
struct TopLeft: View {
    @ObservedObject var s: Studio
    var body: some View {
        HStack(spacing: 10) {
            if let d = s.desk { Button { s.closeIcon(keep: false) } label: { Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold)).frame(width: 30, height: 30).contentShape(Circle()) }.buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).help("Back to the Stream Deck").accessibilityLabel("Back"); Name(d: d) }
            Spacer(minLength: 0)
        }.foregroundStyle(.white).environment(\.colorScheme, .dark).padding(.leading, 6).padding(.bottom, 14).frame(width: 240, height: 52, alignment: .leading)
    }
    private struct Name: View { @ObservedObject var d: IconDesk; var body: some View { Text(d.icon.name.isEmpty ? "Icon" : d.icon.name).font(.system(size: 15, weight: .semibold)).lineLimit(1) } }
}
/// right: files, undo, done
struct IconButtons: View {
    @ObservedObject var s: Studio
    @ObservedObject var d: IconDesk
    var body: some View {
        func pill(_ t: String, _ i: String) -> some View { Label(t, systemImage: i).fontWeight(.medium).padding(.horizontal, 14).frame(height: 30).contentShape(Capsule()) }
        return HStack(spacing: 14) {
            Button { s.importIcon() } label: { pill("Import…", "square.and.arrow.down") }.buttonStyle(.plain).glassEffect(.regular.interactive(), in: .capsule).help("Opens an icon made with Apple’s Icon Composer")
            Menu { Button("For Icon Composer…") { s.exportIcon(picture: false) }; Button("As a Picture…") { s.exportIcon(picture: true) } } label: { pill("Export…", "square.and.arrow.up") }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().glassEffect(.regular.interactive(), in: .capsule)
            Button { d.undo() } label: { pill("Undo", "arrow.uturn.backward") }.buttonStyle(.plain).glassEffect(.regular.interactive(), in: .capsule).opacity(d.past.isEmpty ? 0.4 : 1).disabled(d.past.isEmpty).help("Undo the last change (⌘Z)")
            Button { s.closeIcon(keep: true) } label: { Text("Done").fontWeight(.semibold).padding(.horizontal, 18).frame(height: 30).contentShape(Capsule()) }.buttonStyle(.plain).glassEffect(.regular.tint(Color(hex: "#0a84ff")).interactive(), in: .capsule)
        }
    }
}
