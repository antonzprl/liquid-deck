// The window: library, deck, settings.
import SwiftUI

extension Color {
    init(hex: String) {
        let v = UInt64(hex.dropFirst(), radix: 16) ?? 0xffffff
        self.init(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
    var hex: String {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return "#ffffff" }
        func b(_ v: CGFloat) -> Int { Int((max(0, min(1, v)) * 255).rounded()) }
        return String(format: "#%02x%02x%02x", b(c.redComponent), b(c.greenComponent), b(c.blueComponent))
    }
}
struct ClaudeMark: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let u = min(r.width, r.height) / 100
        for i in 0..<12 {
            let a = (Double(i) * 30 + 4) * .pi / 180, l = [42.0, 38, 43, 37, 41, 39][i % 6] * u
            p.move(to: CGPoint(x: r.midX, y: r.midY)); p.addLine(to: CGPoint(x: r.midX + sin(a) * l, y: r.midY - cos(a) * l))
        }
        return p
    }
}
/// icon in a square of the given size, same names as the engine: SF Symbol, "claude", picture path or "text:"
struct Glyph: View {
    let name: String, size: CGFloat
    var color = Color.white
    var body: some View {
        if name == "claude" { ClaudeMark().stroke(color, style: StrokeStyle(lineWidth: size * 0.13, lineCap: .round)).frame(width: size * 1.5, height: size * 1.5) }
        else if name.hasPrefix("/") {
            let g = name.contains("/glass/") ? name : Pictures.isOwn(name) ? Pictures.glass(name) : nil       // a symbol cut out of its picture: as big as an SF Symbol
            if let g, let i = NSImage(contentsOfFile: g) { Image(nsImage: i).resizable().interpolation(.high).frame(width: size * 1.3, height: size * 1.3) }
            else if let i = NSImage(contentsOfFile: name) { Image(nsImage: i).resizable().interpolation(.high).frame(width: size * 1.9, height: size * 1.9) }
        }
        else if name.hasPrefix("text:") { Text(name.dropFirst(5)).font(.system(size: size, weight: .semibold)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.4) }
        else { Image(systemName: name).font(.system(size: size, weight: .semibold)).foregroundStyle(color) }
    }
}
/// Apple's glass, drawn live: it bends whatever is below it at that moment
extension View {
    func liquid(_ shape: some Shape, tint: Color? = nil) -> some View { glassEffect(.clear.tint(tint).interactive(), in: shape) }
}
/// a button drawn by the window itself: library, settings, and keys while the engine is not there
struct Chip: View {
    let key: Key, size: CGFloat
    var look: GlassLook?
    @Environment(\.look) private var standard
    var body: some View {
        let kind = Kind.of(key), label = key.label ?? ""
        let face = VStack(spacing: size * 0.04) {
            Glyph(name: Icons.glyph(key) ?? kind.icon, size: size * (label.isEmpty ? 0.36 : 0.28), color: key.color.map(Color.init(hex:)) ?? .white)
            if !label.isEmpty { Text(label).font(.system(size: size * 0.13, weight: .semibold)).lineLimit(1).padding(.horizontal, size * 0.08) }
        }
        if let f = Apps.face(key) { AppKey(name: label, top: key.labelAt == "top", size: size) { IconFace(image: f.image, glass: f.glass, size: $0, look: tinted) } }
        else if let f = Icons.face(key) { AppKey(name: label, top: key.labelAt == "top", size: size) { IconFace(image: f.image, glass: f.glass, size: $0, look: f.icon.look(on: look ?? key.glass ?? standard)) } }
        else if GlassLayer.works {
            ZStack { Sample(look: tinted, size: size); face }.frame(width: size, height: size)
        } else {
            face.frame(width: size, height: size).liquid(.rect(cornerRadius: size * 0.27, style: .continuous), tint: key.tint.map { Color(hex: $0).opacity(0.8) })
        }
    }
    var tinted: GlassLook { var g = look ?? key.glass ?? standard; if let t = key.tint { g.tint = t; g.tintAmount = 0.8 }; return g }
}
/// a key that is an app's icon, with or without a name
struct AppKey<V: View>: View {
    let name: String, top: Bool, size: CGFloat
    @ViewBuilder let face: (CGFloat) -> V
    var body: some View {
        let t = Text(name).font(.system(size: size * 0.14, weight: .semibold)).lineLimit(1).fixedSize()
        VStack(spacing: size * 0.04) { if !name.isEmpty && top { t }; face(size * (name.isEmpty ? 1 : 0.74)); if !name.isEmpty && !top { t } }.frame(width: size, height: size)
    }
}
/// the volume, one piece of glass across both keys, for library and settings
struct Tall: View {
    let key: Key
    var k: CGFloat = 1
    @Environment(\.look) private var standard
    var body: some View {
        ZStack {
            if GlassLayer.works { SceneView(input: { var i = SceneInput(); i.form = .tall; i.look = key.glass ?? standard; i.fill = key.tint ?? "#f8f8f8"; return i }(), unit: k) }
            else { VStack(spacing: 0) { Color.clear; (key.tint.map(Color.init(hex:)) ?? .white.opacity(0.97)) }.frame(width: 51.6 * k, height: 168 * k).clipShape(.capsule).liquid(.capsule) }
            Image(systemName: "speaker.wave.2.fill").font(.system(size: 18 * k, weight: .semibold)).foregroundStyle(.black.opacity(0.5)).offset(y: 52 * k)
        }.frame(width: 96 * k, height: 222 * k)
    }
}

struct RootView: View {
    @ObservedObject var s: Studio
    var body: some View {
        ZStack {
            Backdrop(wall: s.page.wall)
            VStack(spacing: 0) {
                TopBar(s: s).frame(height: 52)
                if let d = s.desk { IconEditor(s: s, d: d).id(d.icon.id).padding([.horizontal, .bottom], 10) } else {
                HStack(spacing: 10) {
                    Library(s: s).frame(width: 238).panel().spot("library").zIndex(-1)
                    VStack(spacing: 18) { Spacer(minLength: 0); ModeSwitch(s: s).spot("mode"); NeoView(s: s).spot("deck").id(Board.now.id).zIndex(1); Pages(s: s).spot("pages").overlay(alignment: .top) { SaidView(s: s).offset(y: -27) }.zIndex(s.said == nil ? 0 : 2); Spacer(minLength: 0) }.frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle()).onTapGesture { s.still(); if s.pick != .page { s.tab = 0; s.pick = .page } }
                    Inspector(s: s).frame(width: 290).panel().spot("inspector").zIndex(-1)
                }.padding([.horizontal, .bottom], 10)
                }
            }
            if let d = s.drag, d.from == nil {       // from the library; buttons on the deck move themselves
                Ghost(drag: d, k: max(0.6, s.neo.width / Board.now.face.width)).position(d.at).allowsHitTesting(false)
            }
        }
        .accessibilityHidden(s.welcome != nil)
        .overlay { if let d = s.barDrag { BarSample(kind: .of(d.kind), wall: s.page.wall, width: max(150, s.neo.width / Board.now.face.width * 248) * 0.8, text: s.page.bar.text ?? "").lifted(true).position(d.at).allowsHitTesting(false) } }
        .overlay { if s.welcome != nil { WelcomeView(s: s).transition(.opacity) } }.animation(.easeInOut(duration: 0.25), value: s.welcome == nil)
        .overlayPreferenceValue(TourSpots.self) { l in
            GeometryReader { g in TourView(s: s, spots: l.mapValues { g[$0] }.merging(["top": CGRect(x: g.size.width - 330, y: 6, width: 322, height: 42)]) { a, _ in a }, size: g.size) }.animation(.easeInOut(duration: 0.25), value: s.tour)
        }
        .overlay { NewsView(s: s) }
        .onDrop(of: [.fileURL], delegate: PackDrop(s: s))
        .coordinateSpace(.named("win"))
        .ignoresSafeArea()
        .frame(minWidth: 1020, minHeight: 640)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark).environment(\.look, s.store.layout.look(s.page, nil))
        .background(Color.black)
    }
}
extension View {
    func panel() -> some View { clipShape(.rect(cornerRadius: 22, style: .continuous)).glassEffect(.regular.tint(.black.opacity(0.22)), in: .rect(cornerRadius: 22, style: .continuous)) }
    func title() -> some View { font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.62)).frame(maxWidth: .infinity, alignment: .leading) }
}
struct Backdrop: View {
    let wall: String
    var body: some View {
        GeometryReader { g in
            if let i = Walls.preview(wall) {
                Image(nsImage: i).resizable().aspectRatio(contentMode: .fill).frame(width: g.size.width + 160, height: g.size.height + 160).blur(radius: 46, opaque: true)
                    .offset(x: -80, y: -80).id(Walls.slices(wall)).transition(.opacity)
            }
            LinearGradient(colors: [.black.opacity(0.34), .black.opacity(0.52)], startPoint: .top, endPoint: .bottom)
        }.clipped().animation(.easeInOut(duration: 0.45), value: Walls.slices(wall))
    }
}
struct Ghost: View {
    let drag: Drag, k: CGFloat
    var body: some View { Group { if Kind.of(drag.key).tall { Tall(key: drag.key, k: k) } else { Chip(key: drag.key, size: 82 * k) } }.lifted(true) }
}
extension View { func lifted(_ on: Bool) -> some View { scaleEffect(on ? 1.1 : 1).shadow(color: .black.opacity(on ? 0.35 : 0), radius: 16, y: 10) } }

struct TopBar: View {
    @ObservedObject var s: Studio
    var body: some View { HStack { Text(s.desk == nil ? "Liquid Deck" : "").font(.system(size: 15, weight: .semibold)).padding(.leading, 94); Spacer() } }
}
/// sits in the window's title bar, which keeps clicks for itself otherwise
struct TopRight: View {
    @ObservedObject var s: Studio
    @ObservedObject private var p = Prefs.shared          // the news go away with a setting
    @State private var decks = false
    var body: some View {
        HStack(spacing: 14) {
            if let d = s.desk { IconButtons(s: s, d: d) } else if !s.covered { usual }
        }.font(.system(size: 13)).foregroundStyle(.white).environment(\.colorScheme, .dark).padding(.trailing, 12).padding(.bottom, 14).frame(width: 740, height: 52, alignment: .trailing)
    }
    @ViewBuilder private var usual: some View {
            let quiet = s.connected || s.status == App.absent         // without one you can still set everything up
            Button { decks.toggle() } label: {
                HStack(spacing: 7) {
                    Circle().fill(s.connected ? Color(hex: "#30d158") : quiet ? .white.opacity(0.35) : Color(hex: "#ff9f0a")).frame(width: 8, height: 8)
                    Text(quiet ? Board.now.name : s.status).fontWeight(.medium).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                }.padding(.horizontal, 14).frame(height: 30).contentShape(Capsule())
            }.buttonStyle(.plain).glassEffect(.regular.tint(decks ? .white.opacity(0.18) : nil).interactive(), in: .capsule).help(s.connected ? "Connected. Click to choose or add a Stream Deck" : "\(s.status). Click to choose or add a Stream Deck")
                .popover(isPresented: $decks, arrowEdge: .bottom) { DeckMenu(s: s) }.onChange(of: s.topic) { decks = false }
            UpdateChip(s: s)
            if s.store.state == .failed { SaveChip(store: s.store) }          // everything is saved by itself: only a problem is worth a word
            HStack(spacing: 0) {
                small("arrow.uturn.backward", "Undo", "Undo the last change (⌘Z)", !s.store.past.isEmpty) { s.undo() }
                small("arrow.uturn.forward", "Redo", "Bring it back (⇧⌘Z)", !s.store.future.isEmpty) { s.redo() }
            }.padding(.horizontal, 4).glassEffect(.regular.interactive(), in: .capsule)
            Button { s.openSettings(s.topic == .report ? .general : s.topic) } label: { Image(systemName: "gearshape.fill").font(.system(size: 14, weight: .semibold)).frame(width: 30, height: 30).contentShape(Circle()) }
                .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).help("Settings (⌘,)").accessibilityLabel("Settings")
    }
    private func small(_ icon: String, _ name: String, _ help: String, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Image(systemName: icon).font(.system(size: 13, weight: .semibold)).frame(width: 34, height: 30).contentShape(Rectangle()) }.buttonStyle(.plain).disabled(!on).opacity(on ? 1 : 0.35).help(help).accessibilityLabel(name)
    }
}

// ---------- library ----------
struct Library: View {
    @ObservedObject var s: Studio
    @FocusState private var focus: Bool
    var body: some View {
        let q = s.query.trimmingCharacters(in: .whitespaces).lowercased()
        let groups = s.found(q), sug = q.isEmpty ? s.suggested(3, library: true) : [], rec = q.isEmpty ? s.recent(3, without: sug) : []
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.55))
                TextField(s.shelf == 0 ? "Search Buttons" : "Search Infobars", text: $s.query).textFieldStyle(.plain).focused($focus)
                    .onSubmit { if s.shelf == 0, !q.isEmpty, let k = groups.flatMap(\.1).first(where: { !s.used($0) }) { s.add(k) } }          // Return takes the first one
                    .onExitCommand { if s.query.isEmpty { s.still() } else { s.query = "" } }.onChange(of: s.search) { focus = true }
                if !s.query.isEmpty { Button { s.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.5)) }.buttonStyle(.plain).accessibilityLabel("Clear search") }
            }.padding(.horizontal, 12).frame(height: 32).background(.black.opacity(0.22), in: .capsule).padding([.horizontal, .top], 14).padding(.bottom, 4)
            if Board.now.infobar { Picker("", selection: $s.shelf) { Text("Buttons").tag(0); Text("Infobar").tag(1) }.pickerStyle(.segmented).labelsHidden().padding(.horizontal, 14).padding(.vertical, 6) }
            ScrollView {
                if s.shelf == 1 {
                    let bars = BarKind.all.filter { q.isEmpty || "\($0.name) \($0.detail)".lowercased().contains(q) }
                    VStack(spacing: 13) {
                        ForEach(bars) { BarItem(s: s, kind: $0) }
                        if bars.isEmpty { Text("No Infobar called “\(s.query)”.").foregroundStyle(.white.opacity(0.6)).padding(.top, 20) }
                    }.padding(.vertical, 10).frame(maxWidth: .infinity)
                } else {
                VStack(spacing: 18) {
                    if !sug.isEmpty { group("Suggested", sug) }
                    if !rec.isEmpty { group("Recent", rec) }
                    ForEach(groups, id: \.0) { g in group(g.0, g.1, folds: q.isEmpty) }
                    if groups.isEmpty { Text("No button called “\(s.query)”.").foregroundStyle(.white.opacity(0.6)).padding(.top, 20) }
                }.padding(14)
                }
            }.scrollIndicators(.never)
            if s.shelf == 0 {
                Rectangle().fill(.white.opacity(0.1)).frame(height: 1)
                HStack {
                    Button { s.openIcon(Icons.shared.all.first) } label: { Label("My Icons", systemImage: "square.3.layers.3d") }.help("Make your own icons with layers of Liquid Glass")
                    Spacer(minLength: 0)
                    Button { s.choosePlugin() } label: { Label("Add Plugin", systemImage: "puzzlepiece.extension.fill") }.help("Runs plugins made for Elgato’s Stream Deck app")
                }.buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.8)).padding(.horizontal, 14).frame(height: 40)
            }
        }
    }
    /// folds: a click on the name folds it up, and it stays that way
    private func group(_ name: String, _ l: [Kind], folds: Bool = false) -> some View {
        let shut = folds && Prefs.shared.shut.contains(name)
        return VStack(spacing: 10) {
            if folds {
                Button { withAnimation(.snappy) { Prefs.shared.shut = shut ? Prefs.shared.shut.filter { $0 != name } : Prefs.shared.shut + [name] } } label: {
                    HStack { Text(name).title(); Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.5)).rotationEffect(.degrees(shut ? -90 : 0)) }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(name).accessibilityValue(shut ? "Folded up" : "Open")
            } else { Text(name).title() }
            if !shut { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2, alignment: .top), count: 3), spacing: 12) { ForEach(l) { LibraryItem(s: s, kind: $0) } } }
        }
    }
}
struct LibraryItem: View {
    @ObservedObject var s: Studio
    let kind: Kind
    @State private var over = false
    var body: some View {
        VStack(spacing: 5) {
            Chip(key: kind.opts != nil ? Key(kind: "plugin", icon: kind.icon) : Key(kind: kind.id), size: 52).scaleEffect(over ? 1.07 : 1).animation(.pop, value: over)
            Text(kind.name).font(.system(size: 11)).multilineTextAlignment(.center).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity).opacity(s.used(kind) ? 0.36 : 1).contentShape(Rectangle()).onHover { over = $0 }
        .gesture(DragGesture(minimumDistance: 5, coordinateSpace: .named("win"))
            .onChanged { g in if s.drag == nil { s.startDrag(kind, at: g.location) }; s.move(g.location) }.onEnded { _ in s.drop() })
        .onTapGesture { s.still(); s.add(kind) }          // or Delete would go on editing the search
        .contextMenu { if let p = kind.opts?["plugin"], let n = s.plugins?.installed[p]?.name { Button("Remove Plugin “\(n)”…") { s.removePlugin(p) } } }
        .help(s.used(kind) ? "\(kind.detail). Already on this page" : kind.detail)
        .accessibilityElement(children: .ignore).accessibilityLabel(kind.name).accessibilityAddTraits(.isButton).accessibilityAction { s.add(kind) }
    }
}

// ---------- the deck ----------
struct NeoView: View {
    @ObservedObject var s: Studio
    @State private var tilted = false         // while you try it, and until it is straight again
    var body: some View {
        let b = Board.now, f = b.face
        GeometryReader { g in
            let k = min(g.size.width / f.width, g.size.height / f.height, 1.6)
            ZStack {
            ZStack(alignment: .topLeading) {
                if b.art != nil { RoundedRectangle(cornerRadius: b.corner * k, style: .continuous).fill(Color(hex: "#050507")).padding(4 * k).shadow(color: .black.opacity(0.55), radius: 26 * k, y: 20 * k) }
                else { RoundedRectangle(cornerRadius: b.corner * k, style: .continuous).fill(LinearGradient(colors: [Color(hex: "#494b52"), Color(hex: "#27282c"), Color(hex: "#222327")], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: b.corner * k, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                    .shadow(color: .black.opacity(0.5), radius: 26 * k, y: 18 * k) }
                ForEach(0..<b.keys, id: \.self) { i in
                    let r = Studio.rect(i), one = s.whole(i)         // the volume sits in one tall key
                    if !one || b.pair(i) == i { Well(s: s, i: i, tall: one, k: k).offset(x: r.minX * k, y: r.minY * k) }
                }
                if b.infobar { let (r, small) = Studio.barShown; BarView(s: s, faces: s.faces, k: k * small).frame(width: r.width * k, height: r.height * k).offset(x: r.minX * k, y: r.minY * k) }
                if b.infobar, b.art != nil, s.pick == .bar || s.overBar {          // above the case, or it would hide it
                    let r = Studio.barRect
                    RoundedRectangle(cornerRadius: 13 * k, style: .continuous).stroke(s.overBar ? Color(hex: "#0a84ff") : .white, lineWidth: s.overBar ? 4 : 2.5).frame(width: 238 * k, height: 61 * k).position(x: r.midX * k, y: r.midY * k).allowsHitTesting(false).zIndex(6)
                }
                if b.dials > 0 {
                    StripView(s: s, faces: s.faces, knobs: s.deck.knobs, k: k).frame(width: b.strip.width * k, height: b.strip.height * k).offset(x: (b.pad.x + b.strip.minX) * k, y: (b.pad.y + b.strip.minY) * k)
                    ForEach(0..<b.dials, id: \.self) { i in KnobView(s: s, knobs: s.deck.knobs, i: i, k: k).position(x: b.knob(i).x * k, y: b.knob(i).y * k).zIndex(6) }          // above the case
                }
                if b.touch { ForEach(0..<2, id: \.self) { i in TouchView(s: s, lamps: s.deck.lamps, side: i, k: k).offset(x: (b.pad.x + (i == 0 ? 3 : 381)) * k, y: (b.pad.y + 272) * k).zIndex(6) } }
                ForEach(s.page.items()) { it in KeyItem(s: s, faces: s.faces, it: it, k: k).zIndex(s.drag?.from == it.slot ? 8 : s.landed?.slot == it.slot || s.settling == it.slot ? 7 : s.alive.owner == "\(s.page.id)-\(it.slot)" ? 1 : 2) }
                ForEach((0..<b.keys).filter { s.page.key($0) == nil }, id: \.self) { i in Guest(faces: s.faces, page: s.page.id, slot: i, k: k).zIndex(3) }
                if s.saving { SaverFace().frame(width: f.width * k, height: f.height * k).overlay { Color.clear.contentShape(.rect).onTapGesture { s.preview(false) } }.zIndex(4.5) }
                if let art = b.art {          // the case: lets the glass through where the clear keys are
                    Image(decorative: art, scale: 2).resizable().interpolation(.high).frame(width: f.width * k, height: f.height * k).allowsHitTesting(false).zIndex(5)
                    ForEach((0..<b.keys).filter { s.covers($0) }, id: \.self) { i in
                        let r = Studio.rect(i)
                        RoundedRectangle(cornerRadius: 24 * k, style: .continuous).stroke(Color(hex: "#0a84ff"), lineWidth: 4 * k).frame(width: 106 * k, height: 106 * k).position(x: r.midX * k, y: r.midY * k).allowsHitTesting(false).zIndex(5.5)
                    }
                }
            }
            .frame(width: f.width * k, height: f.height * k).opacity(tilted ? 0 : 1)
            if tilted { TryNeo(s: s, lamps: s.deck.lamps, pressed: s.deck.touched, knobs: s.deck.knobs, k: k) { if !(s.trying && Tilt.works) { tilted = false } } }
            if s.trying { PressPad(s: s).frame(width: f.width * k, height: f.height * k) }         // its own size: else it grows with the drawing of Try and covers the switch and the pages
            }
            .frame(width: f.width * k, height: f.height * k)
            .onDrop(of: [.fileURL, .url], delegate: KeyDrop(s: s))
            .onChange(of: s.trying && Tilt.works, initial: true) { _, on in if on { tilted = true } }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("win")) } action: { s.neo = $0 }
            .frame(width: g.size.width, height: g.size.height)
        }.aspectRatio(f.width / f.height, contentMode: .fit).frame(maxWidth: f.width * 1.6)
    }
}
/// Edit: clicks select and move buttons. Try: clicks press them
struct ModeSwitch: View {
    @ObservedObject var s: Studio
    var body: some View {
        Picker("", selection: $s.trying) { Text("Edit").tag(false); Text("Try").tag(true) }.pickerStyle(.segmented).labelsHidden().frame(width: 150)
            .help("Edit: click a button to change it. Try: click a button to press it" + (Tilt.works ? ", drag the case to turn it, double-click it to turn it back" : "") + (Board.now.dials > 0 ? ", drag around a dial or scroll over it to turn it" : ""))
    }
}
/// lies over the deck while you try it: the button goes down with the mouse and comes up with it
struct PressPad: View {
    @ObservedObject var s: Studio
    @State private var held: Int?
    @State private var dial: Int?
    @State private var turning = false
    @State private var tapped = Date.distantPast
    @State private var from = 0.0         // dial: last angle of the mouse
    @State private var way = 0.0          // and degrees since the last tick
    @State private var moved = false
    @State private var monitor: Any?
    @State private var rolled = 0.0
    var body: some View {
        Color.clear.contentShape(Rectangle())
            .onAppear { if Board.now.dials > 0 { monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { e in roll(e) ? nil : e } } }
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("win"))
                .onChanged { g in
                    if turning { Tilt.drag(g.translation) }
                    else if held == nil && dial == nil {
                        if let i = s.spot(at: g.startLocation) { held = i; s.press(i, true) }
                        else if let i = s.knob(at: g.startLocation) { dial = i; way = 0; moved = false; from = angle(g.startLocation, i); s.deck.knobs.push(i, true) }
                        else if Tilt.works { turning = true; Tilt.grab() }          // the case itself: turn the deck
                    } else if let i = dial, !s.onStrip(g.startLocation) { turn(i, g.location) }
                }
                .onEnded { g in
                    if turning {
                        turning = false
                        if hypot(g.translation.width, g.translation.height) < 4 { if -tapped.timeIntervalSinceNow < NSEvent.doubleClickInterval { Tilt.reset(); tapped = .distantPast } else { tapped = Date() } }
                        else { let a = g.translation, b = g.predictedEndTranslation; Tilt.drag(CGSize(width: a.width + (b.width - a.width) * 0.3, height: a.height + (b.height - a.height) * 0.3), free: false) }       // it runs on a little
                    }
                    if let i = held { s.press(i, false) }
                    if let i = dial {
                        s.deck.knobs.push(i, false); s.deck.byMouse = true
                        if s.onStrip(g.startLocation), abs(g.translation.width) > 40 { s.deck.dial(.flick(g.translation.width > 0 ? 1 : -1)) } else if !moved { s.deck.dial(.tap(i)) }
                    }
                    held = nil; dial = nil
                })
            .onDisappear { if let i = held { s.press(i, false) }; if let i = dial { s.deck.knobs.push(i, false) }; if let m = monitor { NSEvent.removeMonitor(m) }; monitor = nil }
            .accessibilityHidden(true)
    }
    private func angle(_ p: CGPoint, _ i: Int) -> Double { let c = s.middle(of: i); return atan2(p.y - c.y, p.x - c.x) * 180 / .pi }
    /// dragging around the middle: every 15 degrees is a tick
    private func turn(_ i: Int, _ p: CGPoint) {
        let c = s.middle(of: i); guard hypot(p.x - c.x, p.y - c.y) > 8 else { return }
        let a = angle(p, i); var d = a - from; if d > 180 { d -= 360 }; if d < -180 { d += 360 }
        from = a; way += d
        let n = Int(way / 15); if n != 0 { way -= Double(n) * 15; moved = true; s.deck.dial(.turn(i, n)) }
    }
    /// two fingers or the wheel over a dial turn it
    private func roll(_ e: NSEvent) -> Bool {
        guard let w = e.window, let h = w.contentView?.bounds.height, let i = s.knob(at: CGPoint(x: e.locationInWindow.x, y: h - e.locationInWindow.y)) else { return false }
        rolled += (e.isDirectionInvertedFromDevice ? -1 : 1) * e.scrollingDeltaY / (e.hasPreciseScrollingDeltas ? 14 : 1)
        let n = Int(rolled); if n != 0 { rolled -= Double(n); s.deck.dial(.turn(i, n)) }
        return true
    }
}
/// the place for a button: wallpaper, and a plus while it is free
struct Well: View {
    @ObservedObject var s: Studio
    let i: Int, tall: Bool, k: CGFloat
    @State private var over = false
    var body: some View {
        let free = s.page.key(i) == nil || s.drag?.from == s.page.top(i)
        ZStack {
            if tall { Slice(wall: s.page.wall, i: i, tall: true) } else { Slice(wall: s.page.wall, i: i) }
            if free && !s.trying {
                RoundedRectangle(cornerRadius: 21 * k, style: .continuous).stroke(.white.opacity(0.42), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])).frame(width: 77 * k, height: 77 * k)
                Image(systemName: "plus").font(.system(size: 19 * k, weight: .regular)).foregroundStyle(.white.opacity(0.7))
            }
        }
        .frame(width: 96 * k, height: (tall ? 222 : 96) * k).clipShape(.rect(cornerRadius: (Board.now.art != nil ? 0 : 14) * k, style: .continuous))
        // the edges of the clear keys show a little more than the display
        .background { if Board.now.art != nil { Slice(wall: s.page.wall, i: i, tall: tall).scaleEffect(x: 106 / 96, y: tall ? 232 / 222 : 106 / 96) } }
        .background(RoundedRectangle(cornerRadius: 17 * k, style: .continuous).fill(s.covers(i) ? Color(hex: "#0a84ff") : Color(hex: "#0c0c0e")).padding(-3 * k))
        .overlay { if free && (over || s.filling == i) && !s.trying { RoundedRectangle(cornerRadius: 21 * k, style: .continuous).fill(.white.opacity(s.filling == i ? 0.22 : 0.12)).frame(width: 77 * k, height: 77 * k).allowsHitTesting(false) } }
        .contentShape(Rectangle()).onHover { over = $0 }.onTapGesture { NSApp.keyWindow?.makeFirstResponder(nil); s.pick = .page; if free { s.filling = i } }
        .popover(isPresented: Binding(get: { s.filling == i }, set: { if !$0, s.filling == i { s.filling = nil } }), arrowEdge: .trailing) { KeyPicker(s: s, slot: i) }
        .contextMenu { if free { Button("Add Button…", systemImage: "plus") { s.filling = i }; PasteHere(s: s, i: i) } }
        .accessibilityElement(children: .ignore).accessibilityLabel("Empty key \(i + 1)").accessibilityAddTraits(.isButton).accessibilityAction { s.filling = i }.accessibilityHidden(!free)
    }
}
/// what an add-on lays over an empty key
struct Guest: View {
    @ObservedObject var faces: Faces
    let page, slot: Int, k: CGFloat
    var body: some View {
        if let f = faces.now["\(page)-\(slot)"], f.guest, let im = f.image {
            let r = Studio.rect(slot); Image(decorative: im, scale: 2).resizable().interpolation(.high).frame(width: 96 * k, height: 96 * k).offset(x: r.minX * k, y: r.minY * k).allowsHitTesting(false)
        }
    }
}
/// a button on the deck. While you drag it, it is this very piece of glass that moves
struct KeyItem: View {
    @ObservedObject var s: Studio
    @ObservedObject var faces: Faces
    let it: Item, k: CGFloat
    @State private var over = false
    var body: some View {
        let r = Studio.rect(it.slot), tall = Kind.of(it.key).tall, dragged = s.drag?.from == it.slot
        let home = CGPoint(x: r.midX * k, y: (tall ? r.minY + 111 : r.midY) * k)
        let at = dragged ? s.drag!.at : s.landed?.slot == it.slot ? s.landed!.at : nil
        let face = faces.now["\(s.page.id)-\(it.slot)"], low = faces.now["\(s.page.id)-\(it.slot + Board.now.cols)"]
        Group {
            if GlassLayer.works, (tall ? low : face)?.glass != nil { SceneView(input: s.store.layout.scene(s.page, it.slot, faces, s.alive), unit: k).frame(width: 96 * k, height: (tall ? 222 : 96) * k) }
            else if tall { Tall(key: it.key, k: k) }
            else if let im = face?.image, face?.glass == nil { Image(decorative: im, scale: 2).resizable().interpolation(.high).frame(width: 96 * k, height: 96 * k).clipShape(.rect(cornerRadius: 14 * k, style: .continuous)) }
            else { Chip(key: it.key, size: 78.7 * k) }
        }
        .overlay {
            RoundedRectangle(cornerRadius: tall ? 34 * k : 25 * k, style: .continuous).stroke(.white, lineWidth: 2.5).frame(width: (tall ? 62 : 87) * k, height: (tall ? 182 : 87) * k)
                .opacity(dragged ? 0 : s.pick == .key(it.slot) ? 1 : over && s.drag == nil ? 0.35 : 0)
        }
        .overlay(alignment: .topTrailing) { if !s.trying, !dragged, s.missing(it.key) != nil { Image(systemName: "exclamationmark").font(.system(size: 12 * k, weight: .heavy)).frame(width: 22 * k, height: 22 * k).background(Color(hex: "#ff9f0a"), in: .circle).shadow(color: .black.opacity(0.4), radius: 3 * k, y: 1).padding(4 * k).allowsHitTesting(false) } }
        .overlay(alignment: .bottom) { if dragged, s.leaving { Label("Remove", systemImage: "trash.fill").font(.system(size: 11, weight: .semibold)).fixedSize().padding(.horizontal, 9).frame(height: 22).background(Color(hex: "#ff453a"), in: .capsule).offset(y: 14).transition(.opacity) } }
        .lifted(dragged)
        .frame(width: 96 * k, height: (tall ? 222 : 96) * k).contentShape(Rectangle()).onHover { over = $0 }
        .gesture(DragGesture(minimumDistance: 5, coordinateSpace: .named("win"))
            .onChanged { g in if s.drag == nil { withAnimation(.pop) { s.drag = Drag(key: it.key, from: it.slot, at: g.location) } }; s.move(g.location) }
            .onEnded { _ in s.drop() })
        .onTapGesture { NSApp.keyWindow?.makeFirstResponder(nil); s.pick = .key(it.slot) }          // or Delete would go on editing the search
        .contextMenu { KeyMenu(s: s, it: it) }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(it.key.label ?? Kind.of(it.key).name), key \(it.slot + 1)").accessibilityAddTraits(.isButton).accessibilityAction { if s.trying { s.press(it.slot, true); DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { s.press(it.slot, false) } } else { s.pick = .key(it.slot) } }
        .position(at.map { CGPoint(x: $0.x - s.neo.minX, y: $0.y - s.neo.minY) } ?? home)
        .animation(.pop, value: it.slot)
        .transition(.scale(scale: 0.6).combined(with: .opacity))
    }
}
/// The right-click menus are views of their own: SwiftUI builds what stands directly in .contextMenu with every picture of the key, not when you open it,
/// and asking for the clipboard that often made the whole window slow
struct KeyMenu: View {
    let s: Studio, it: Item
    var body: some View {
        Button("Cut", systemImage: "scissors") { s.pick = .key(it.slot); s.cut() }
        Button("Copy", systemImage: "doc.on.doc") { s.pick = .key(it.slot); s.copy() }
        Button("Paste to Next Free Key", systemImage: "doc.on.clipboard") { s.pick = .key(it.slot); s.paste() }.disabled(!s.canPaste)
        Button("Duplicate", systemImage: "plus.square.on.square") { s.duplicate(it.slot) }.disabled(!s.canDuplicate(it.slot))
        let l = s.store.layout.pages
        if l.count > 1 { Menu("Move to Page") { ForEach(Array(l.enumerated()), id: \.element.id) { j, p in if j != s.pageIndex { Button(p.name.isEmpty ? "Page" : p.name) { s.move(it.key, from: it.slot, to: j) }.disabled(s.blocked(it.key, p)) } } } }
        Divider()
        Button("Remove from Page", systemImage: "trash", role: .destructive) { s.remove(it.slot) }
    }
}
struct PasteHere: View {
    let s: Studio, i: Int
    var body: some View { Button("Paste", systemImage: "doc.on.clipboard") { s.paste(at: i) }.disabled(!s.canPaste) }
}
struct Slice: View {
    let wall: String, i: Int
    var tall = false
    var body: some View {
        if Motion.shared.runs(wall) { MotionPiece(slot: i, tall: tall, backdrop: false) }
        else if tall, let c = Walls.tall(wall, i) { Image(decorative: c, scale: 2).resizable().interpolation(.high) }
        else if let w = Walls.preview(wall) {
            let b = Board.now
            GeometryReader { g in
                Image(nsImage: w).resizable().interpolation(.high).frame(width: g.size.width * CGFloat(b.cols), height: g.size.height * CGFloat(b.rows)).offset(x: -g.size.width * CGFloat(b.col(i)), y: -g.size.height * CGFloat(b.row(i)))
            }.clipped()
        } else { Color(hex: "#1b1c20") }
    }
}
struct BarView: View {
    @ObservedObject var s: Studio
    @ObservedObject var faces: Faces
    let k: CGFloat
    @State private var over = false
    var body: some View {
        ZStack {
            if GlassLayer.works, Motion.shared.runs(s.page.wall) {
                MotionPiece(slot: Board.now.bar, tall: false, backdrop: true)
                SceneView(input: s.store.layout.scene(s.page, Board.now.bar, faces, s.alive), unit: k)
            }
            else if GlassLayer.works, let w = GlassRoom.backdrop(Walls.slices(s.page.wall), Board.now.bar) {
                Image(decorative: w, scale: 2).resizable().interpolation(.high)
                SceneView(input: s.store.layout.scene(s.page, Board.now.bar, faces, s.alive), unit: k)
            }
            else if let im = faces.now["\(s.page.id)-\(Board.now.bar)"]?.image { Image(decorative: im, scale: 2).resizable().interpolation(.high) }
            else { Color(hex: "#1b1c20"); Text("Infobar").font(.system(size: 14 * k, weight: .medium)).foregroundStyle(.white.opacity(0.5)) }
        }
        .clipShape(.rect(cornerRadius: 11 * k, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11 * k, style: .continuous).stroke(s.overBar ? Color(hex: "#0a84ff") : .white, lineWidth: s.overBar ? 4 : 2.5).opacity(s.pick == .bar || s.overBar ? 1 : over || s.barDrag != nil ? 0.35 : 0))
        .contentShape(Rectangle()).onHover { over = $0 }.onTapGesture { s.pick = .bar }
        .accessibilityElement(children: .ignore).accessibilityLabel("Infobar").accessibilityAddTraits(.isButton).accessibilityAction { s.pick = .bar }
    }
}
/// the touch strip of the + models
struct StripView: View {
    @ObservedObject var s: Studio
    @ObservedObject var faces: Faces
    @ObservedObject var knobs: Knobs
    let k: CGFloat
    var body: some View {
        let b = Board.now
        ZStack {
            if GlassLayer.works, Motion.shared.runs(s.page.wall) {
                MotionPiece(slot: b.bar, tall: false, backdrop: true)
                SceneView(input: s.store.layout.scene(s.page, b.bar, faces, s.alive), unit: k)
            } else if GlassLayer.works, let w = GlassRoom.backdrop(Walls.slices(s.page.wall), b.bar) {
                Image(decorative: w, scale: 2).resizable().interpolation(.high)
                SceneView(input: s.store.layout.scene(s.page, b.bar, faces, s.alive), unit: k)
            } else if let im = faces.now["\(s.page.id)-\(b.bar)"]?.image { Image(decorative: im, scale: 2).resizable().interpolation(.high) }
            else { Color(hex: "#1b1c20") }
            HStack(spacing: 0) { ForEach(0..<b.dials, id: \.self) { i in
                Color.clear.contentShape(Rectangle())
                    .overlay { if s.page.knob(i) == "none", !s.trying { Image(systemName: "plus").font(.system(size: 17 * k)).foregroundStyle(.white.opacity(0.7)) } }
                    .overlay(RoundedRectangle(cornerRadius: 27 * k, style: .continuous).stroke(.white, lineWidth: 2.5).padding(5 * k).opacity(s.pick == .dial(i) ? 1 : 0))
                    .onTapGesture { s.pick = .dial(i) }.accessibilityHidden(true)
            } }
        }
        .clipShape(.rect(cornerRadius: 12 * k, style: .continuous))
        .background(RoundedRectangle(cornerRadius: 15 * k, style: .continuous).fill(Color(hex: "#0c0c0e")).padding(-3 * k))
    }
}
struct KnobView: View {
    @ObservedObject var s: Studio
    @ObservedObject var knobs: Knobs
    let i: Int, k: CGFloat
    @State private var over = false
    var body: some View {
        func fill(_ a: String, _ b: String) -> LinearGradient { LinearGradient(colors: [Color(hex: a), Color(hex: b)], startPoint: .top, endPoint: .bottom) }
        let kind = Knob.of(s.page.knob(i))
        let wide = Solid.dial * Board.now.mm * 2          // the case has its dials already
        return ZStack {
            if Board.now.art == nil {
                Circle().fill(Color(hex: "#0c0c0e")).frame(width: 92 * k, height: 92 * k)
                Circle().fill(fill("#5a5c64", "#2b2c31")).frame(width: 84 * k, height: 84 * k).shadow(color: .black.opacity(0.6), radius: 6 * k, y: 5 * k)
                Circle().fill(fill("#35363c", "#43454c")).frame(width: 70 * k, height: 70 * k)
                Capsule().fill(.white.opacity(0.7)).frame(width: 4 * k, height: 14 * k).offset(y: -25 * k).rotationEffect(.degrees(knobs.angle.indices.contains(i) ? knobs.angle[i] : 0))
            }
            Circle().stroke(.white, lineWidth: 2.5).frame(width: (wide + 12) * k, height: (wide + 12) * k).opacity(s.pick == .dial(i) ? 1 : over && !s.trying ? 0.35 : 0)
        }
        .animation(.easeOut(duration: 0.12), value: knobs.angle)
        .contentShape(Circle()).onHover { over = $0 }.onTapGesture { s.pick = .dial(i) }.help("\(kind.name). Turn: \(kind.turn)")
        .accessibilityElement(children: .ignore).accessibilityLabel("Dial \(i + 1), \(kind.name)").accessibilityAddTraits(.isButton)
        .accessibilityAction { if s.trying { s.deck.dial(.tap(i)) } else { s.pick = .dial(i) } }
        .accessibilityAdjustableAction { d in if s.trying { s.deck.dial(.turn(i, d == .increment ? 1 : -1)) } }
    }
}
struct TouchView: View {
    @ObservedObject var s: Studio
    @ObservedObject var lamps: Lamps
    let side: Int
    let k: CGFloat
    @State private var over = false
    /// its color, and how far it shines
    static func light(_ s: Studio, _ lamps: Lamps, _ side: Int) -> (fill: Color, glow: Double) {
        let l = LEDS[s.page.touch.color] ?? [0, 0, 0], m = lamps.now[side], power = s.store.layout.lights ?? Layout.lights
        if s.page.touch.color == "off" { return (Color(hex: "#3a3a3e"), 0) }
        let c = s.page.touch.color == "match" ? Color(.sRGB, red: m[0], green: m[1], blue: m[2]) : Color(.sRGB, red: Double(l[0]) / 255, green: Double(l[1]) / 255, blue: Double(l[2]) / 255)
        return (c.opacity(0.3 + 0.7 * power), power)
    }
    var body: some View {
        let l = TouchView.light(s, lamps, side), power = s.store.layout.lights ?? Layout.lights
        let along = s.page.touch.color == "match" ? lamps.strips?[side].map { Color(.sRGB, red: $0[0], green: $0[1], blue: $0[2]).opacity(0.3 + 0.7 * power) } : nil
        Capsule().fill(along.map { AnyShapeStyle(LinearGradient(colors: $0, startPoint: .leading, endPoint: .trailing)) } ?? AnyShapeStyle(l.fill)).frame(width: (Board.now.art != nil ? 66 : 60) * k, height: 8 * k).shadow(color: l.glow == 0 ? .clear : l.fill, radius: (3 + 8 * l.glow) * k)
            .frame(width: 96 * k, height: 38 * k)
            .overlay(Capsule().stroke(.white, lineWidth: 2.5).frame(width: 74 * k, height: 22 * k).opacity(s.pick == .touch ? 1 : over ? 0.35 : 0))
            .contentShape(Rectangle()).onHover { over = $0 }.onTapGesture { s.pick = .touch }
            .accessibilityElement(children: .ignore).accessibilityLabel("Touch points").accessibilityAddTraits(.isButton).accessibilityAction { s.pick = .touch }
    }
}

// ---------- pages ----------
struct Pages: View {
    @ObservedObject var s: Studio
    @State private var held: (id: Int, x: CGFloat)?          // a page on its way to another place
    var body: some View {
        let l = s.store.layout.pages, from = held.flatMap { h in l.firstIndex { $0.id == h.id } }, to = from.map { target($0, l.count) }
        ScrollViewReader { sc in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Array(l.enumerated()), id: \.element.id) { i, p in
                        PageTab(s: s, i: i, page: p, count: l.count, lifted: from == i)
                            .offset(x: shift(i, from, to)).zIndex(from == i ? 1 : 0).animation(held == nil || from == i ? nil : .pop, value: to)
                            .gesture(DragGesture(minimumDistance: 6, coordinateSpace: .named("win"))
                                .onChanged { held = (p.id, $0.translation.width) }
                                .onEnded { _ in let n = l.firstIndex { $0.id == held?.id }, t = n.map { target($0, l.count) }; held = nil; if let n, let t { s.movePage(n, to: t) } })
                    }
                    Button { s.addPage() } label: {
                        VStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.09)).frame(width: 94, height: 54).overlay(Image(systemName: "plus").font(.system(size: 18)))
                            Text("New Page").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.62))
                        }
                    }.buttonStyle(.plain).help("An empty page. Right-click for ready-made ones")
                        .contextMenu {
                            Button("Empty Page", systemImage: "plus") { s.addPage() }
                            Divider()
                            ForEach(Starter.all) { t in Button(t.name, systemImage: t.icon == "claude" ? "sparkles" : t.icon) { s.addPage(t) } }
                            Divider()
                            Button("Import Elgato Profile…", systemImage: "square.and.arrow.down") { s.chooseElgatoProfile() }
                        }
                }.padding(10)
            }.scrollIndicators(.never).scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .onChange(of: s.page.id) { _, id in withAnimation { sc.scrollTo(id) } }
        }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: CGFloat(l.count + 1) * 104 + 10).panel()
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("win")) } action: { s.strip = $0 }
    }
    private func target(_ i: Int, _ n: Int) -> Int { min(n - 1, max(0, i + Int(((held?.x ?? 0) / 104).rounded()))) }
    private func shift(_ i: Int, _ from: Int?, _ to: Int?) -> CGFloat {
        guard let from, let to else { return 0 }
        return i == from ? held?.x ?? 0 : from < i && i <= to ? -104 : to <= i && i < from ? 104 : 0
    }
}
/// one page: a click opens it, a double click renames it, a button can be dropped on it
struct PageTab: View {
    @ObservedObject var s: Studio
    let i: Int, page: Page, count: Int, lifted: Bool
    @State private var name = ""
    @FocusState private var focus: Bool
    var body: some View {
        let on = i == s.pageIndex, over = s.over == i && s.drag.map { s.takes($0, i) } == true
        VStack(spacing: 5) {
            Thumb(page: page).overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(over ? Color(hex: "#0a84ff") : .white, lineWidth: over ? 4 : 2.5).opacity(on || over ? 1 : 0)).scaleEffect(over || lifted ? 1.06 : 1).animation(.pop, value: over)
            if s.naming == page.id {
                TextField("Name", text: $name).textFieldStyle(.plain).multilineTextAlignment(.center).font(.system(size: 12, weight: .medium)).focused($focus).frame(height: 15).background(.white.opacity(0.16), in: .rect(cornerRadius: 4))
                    .onSubmit { s.rename(page.id, name) }.onExitCommand { s.naming = nil }
                    .onChange(of: focus) { _, f in if !f, s.naming == page.id { s.rename(page.id, name) } }
                    .onAppear { name = page.name; focus = true }
            } else { Text(page.name.isEmpty ? "Page" : page.name).font(.system(size: 12, weight: .medium)).lineLimit(1).foregroundStyle(.white.opacity(on ? 1 : 0.62)) }
        }
        .frame(width: 94).contentShape(Rectangle())
        .gesture(TapGesture(count: 2).onEnded { if !s.trying { s.naming = page.id } })
        .simultaneousGesture(TapGesture().onEnded { if s.naming != page.id { s.still() }; if i != s.pageIndex { s.show(i) } else if s.naming == nil { s.pick = .page } })
        .contextMenu {
            Button("Rename", systemImage: "pencil") { s.naming = page.id }
            Button("Duplicate", systemImage: "plus.square.on.square") { s.copyPage(i) }
            Button("Move Left", systemImage: "arrow.left") { s.movePage(i, to: i - 1) }.disabled(i == 0)
            Button("Move Right", systemImage: "arrow.right") { s.movePage(i, to: i + 1) }.disabled(i == count - 1)
            Divider()
            Button("Delete Page", systemImage: "trash", role: .destructive) { s.deletePage(i) }.disabled(count < 2)
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("win")) } action: { s.tabs[page.id] = $0 }
        .help("Double-click to rename, drag to move").id(page.id)
        .accessibilityElement(children: s.naming == page.id ? .contain : .ignore).accessibilityLabel(page.name.isEmpty ? "Page" : page.name).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityAction { s.show(i) }
    }
}
struct Thumb: View {
    let page: Page
    var body: some View {
        let b = Board.now, gap: CGFloat = b.cols > 4 ? 1.5 : 3, z = min((83 - gap * CGFloat(b.cols - 1)) / CGFloat(b.cols), (46 - gap * CGFloat(b.rows - 1)) / CGFloat(b.rows)), q = z / 18.5
        HStack(spacing: gap) {
            ForEach(0..<b.cols, id: \.self) { c in VStack(spacing: gap) {
                ForEach(Array(stride(from: c, to: b.keys, by: b.cols)), id: \.self) { i in
                    if page.own(i).map({ Kind.of($0).tall }) == true {
                        ZStack(alignment: .bottom) { Slice(wall: page.wall, i: i, tall: true); VStack(spacing: 0) { Color.white.opacity(0.3); Color.white.opacity(0.9) }.frame(width: 9 * q, height: 32 * q).clipShape(.capsule).padding(.bottom, 4 * q) }
                            .frame(width: z, height: 2 * z + gap).clipShape(.rect(cornerRadius: 3 * q))
                    } else if page.top(i) == i {
                        ZStack {
                            Slice(wall: page.wall, i: i)
                            if let k = page.own(i), let f = Apps.face(k).map({ ($0.image, $0.glass) }) ?? Icons.face(k).map({ ($0.image, $0.glass) }) { if f.1 { RoundedRectangle(cornerRadius: 4 * q, style: .continuous).fill(.white.opacity(0.3)).frame(width: 15 * q, height: 15 * q) }; Image(decorative: f.0, scale: 1).resizable().interpolation(.high).frame(width: 15 * q / Apps.body, height: 15 * q / Apps.body) }
                            else if let k = page.own(i) { RoundedRectangle(cornerRadius: 4 * q, style: .continuous).fill(k.tint.map(Color.init(hex:)) ?? .white.opacity(0.3)).frame(width: 15 * q, height: 15 * q); Glyph(name: Icons.glyph(k) ?? Kind.of(k).icon, size: 7 * q) }
                        }.frame(width: z, height: z).clipShape(.rect(cornerRadius: 3 * q))
                    }
                }
            } }
        }.frame(width: 94, height: 54).background(Color(hex: "#1b1c20"), in: .rect(cornerRadius: 12, style: .continuous))
    }
}
