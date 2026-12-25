// Glass settings: presets, three main sliders, the rest under Advanced. For everything, one page or one button.
import SwiftUI

extension GlassLook {
    private static func make(_ f: (inout GlassLook) -> Void) -> GlassLook { var g = GlassLook(); f(&g); return g }
    static let presets: [(String, GlassLook)] = [
        ("Apple Clear", GlassLook()),
        ("Frosted", make { $0.type = "regular"; $0.frost = 0.45; $0.light = 0.9; $0.shadow = 0.35 }),
        ("Crystal", make { $0.bend = 2.2; $0.edge = 1.5; $0.sharp = 1; $0.light = 1.7; $0.lightWidth = 1.5; $0.color = 1.25; $0.shadow = 0.4 }),
        ("Prism", make { $0.prism = 1; $0.bend = 1.6; $0.edge = 1.3; $0.sharp = 1; $0.light = 1.4; $0.color = 1.5 }),
        ("Deep", make { $0.type = "dark"; $0.bend = 1.5; $0.edge = 1.6; $0.light = 1.2; $0.shadow = 0.75; $0.color = 1.3 }),
        ("Bubble", make { $0.round = 1; $0.bend = 2; $0.edge = 2; $0.light = 1.5; $0.lightWidth = 1.4; $0.glow = 0.25; $0.grow = 1.2; $0.bounce = 0.75; $0.ripple = 0.8 })]
    /// a preset changes how the glass looks and moves, not what it reacts to
    func taking(_ p: GlassLook) -> GlassLook { var g = p; g.sun = sun; g.album = album; g.voice = voice; g.merge = merge; g.tint = tint; g.tintAmount = tintAmount; return g }
}
private struct LookKey: EnvironmentKey { static let defaultValue = GlassLook() }
extension EnvironmentValues { var look: GlassLook { get { self[LookKey.self] } set { self[LookKey.self] = newValue } } }

/// A slider that snaps to round values, and to Apple's own value. Exact: hold Option while dragging, or click the number and type
struct Dial: View {
    enum Unit { case percent, degrees, plain, points }
    let name: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step = 0.1, home: Double?, unit = Unit.percent
    @State private var typing: String?
    @State private var hand: Double?             // where the knob is while you drag
    @FocusState private var focus: Bool
    var body: some View {
        HStack(spacing: 8) {
            Text(name).lineLimit(1).frame(width: 92, alignment: .leading)
            Slider(value: Binding(get: { hand ?? value }, set: drag), in: range) { on in hand = on ? value : nil }
                .controlSize(.small).accessibilityLabel(name).help("Hold Option for exact values")
            Group {
                if typing != nil {
                    TextField("", text: Binding(get: { typing ?? "" }, set: { typing = $0 })).textFieldStyle(.plain).multilineTextAlignment(.trailing).focused($focus)
                        .onSubmit(done).onExitCommand { typing = nil }.onChange(of: focus) { _, on in if !on { done() } }.onAppear { focus = true }
                        .background(.white.opacity(0.14), in: .rect(cornerRadius: 4))
                } else {
                    Text(text).foregroundStyle(.white.opacity(0.6)).frame(maxWidth: .infinity, alignment: .trailing).contentShape(Rectangle())
                        .onTapGesture { typing = number }.help("Click to type an exact value").accessibilityAddTraits(.isButton)
                }
            }.font(.system(size: 11)).monospacedDigit().frame(width: 42)
        }.frame(height: 26)
    }
    /// Option held by itself; together with other keys it is somebody's shortcut (dictation)
    static var test: NSEvent.ModifierFlags?
    static var exact: Bool { (test ?? NSEvent.modifierFlags).intersection([.option, .command, .control, .shift]) == .option }
    private var number: String { unit == .plain ? String(format: "%.1f", value) : "\(Int((value * (unit == .percent ? 100 : 1)).rounded()))" }
    private var text: String { number + (unit == .percent ? " %" : unit == .degrees ? "°" : "") }
    private func drag(_ v: Double) {
        let n = Dial.exact ? v : Dial.snap(v, range, step, home)
        hand = n
        guard n != value else { return }
        if n != v { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        value = n
    }
    /// nearest round value. Apple's own value takes the place of the round one next to it
    static func snap(_ v: Double, _ r: ClosedRange<Double>, _ step: Double, _ home: Double?) -> Double {
        let n = min(r.upperBound, max(r.lowerBound, ((v / step).rounded() * step * 1000).rounded() / 1000))
        if let home, abs(home - n) < step / 2 || abs(home - v) < step / 4 { return home }
        return n
    }
    private func done() {
        guard let t = typing else { return }
        typing = nil
        let s = t.replacingOccurrences(of: ",", with: ".").filter { "0123456789.-".contains($0) }
        if t != number, let v = Double(s) { value = min(range.upperBound, max(range.lowerBound, unit == .percent ? v / 100 : v)) }
    }
}

struct GlassPanel: View {
    @ObservedObject var s: Studio
    let slot: Int?                      // nil: page or everything
    @AppStorage("moreGlass") private var more = false
    var own: Bool { slot.map { s.page.own($0)?.glass != nil } ?? (s.page.glass != nil) }
    var look: GlassLook { s.store.layout.look(s.page, slot) }

    func set(_ k: String, _ f: (inout GlassLook) -> Void) {
        var g = look; f(&g)
        if let slot { s.editKey(slot, "glass-" + k) { $0.glass = g } }
        else if s.page.glass != nil { s.edit("glass-" + k) { $0.glass = g } }
        else { s.store.edit("glass-" + k) { $0.glass = g } }
    }
    func bind<T>(_ k: WritableKeyPath<GlassLook, T>, _ n: String) -> Binding<T> { Binding(get: { look[keyPath: k] }, set: { v in set(n) { $0[keyPath: k] = v } }) }
    func scope(_ own: Bool) {
        let g = own ? look : nil
        if let slot { s.editKey(slot) { $0.glass = g } } else { s.edit { $0.glass = g } }
    }
    var body: some View {
        Picker("", selection: Binding(get: { own }, set: scope)) {
            Text(slot == nil ? "All Pages" : "Like the Page").tag(false); Text(slot == nil ? "Only This Page" : "Own Glass").tag(true)
        }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("Applies to")
        if slot != nil && !own {
            Text("This button uses the glass of its page. Choose Own Glass to give it its own.").foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
        } else { settings }
    }
    @ViewBuilder var settings: some View {
        let g = look
        VStack(spacing: 9) {
            if slot == nil { Text("Style").title() }          // at a button the heading above says Glass already
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 10) {
                ForEach(GlassLook.presets, id: \.0) { p in
                    let on = g == g.taking(p.1)
                    Button { set("") { $0 = $0.taking(p.1) } } label: {
                        VStack(spacing: 4) {
                            ZStack { Slice(wall: s.page.wall, i: 5); Sample(look: g.taking(p.1), size: 46) }.frame(height: 62).clipShape(.rect(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white, lineWidth: 2.5).opacity(on ? 1 : 0))
                            Text(p.0).font(.system(size: 11)).foregroundStyle(.white.opacity(on ? 1 : 0.62))
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(p.0)
                }
            }
        }
        VStack(spacing: 2) {
            Dial(name: "Frost", value: bind(\.frost, "frost"), range: 0...1)
            Dial(name: "Bending", value: bind(\.bend, "bend"), range: 0...3, step: 0.25)
            Dial(name: "Size", value: bind(\.size, "size"), range: 0.7...1.1, step: 0.05)
        }
        Button { withAnimation(.snappy) { more.toggle() } } label: {
            HStack { Text("Advanced").fontWeight(.medium); Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).rotationEffect(.degrees(more ? 180 : 0)) }.contentShape(Rectangle())
        }.buttonStyle(.plain).foregroundStyle(Color(hex: "#64b5ff"))
        if more { details(g) }
        if g != GlassLook() { Button("Reset to Apple Clear") { set("") { $0 = GlassLook() } }.buttonStyle(.plain).foregroundStyle(Color(hex: "#64b5ff")) }
    }
    @ViewBuilder func details(_ g: GlassLook) -> some View {
        VStack(spacing: 2) {
            Text("Glass").title()
            Row(name: "Type") { Menu1(options: [("clear", "Clear"), ("regular", "Regular"), ("bright", "Bright"), ("dark", "Dark")], value: bind(\.type, "type")) }
            Dial(name: "Roundness", value: bind(\.round, "round"), range: 0...1, home: GlassLook().round)
            Dial(name: "Edge Width", value: bind(\.edge, "edge"), range: 0.2...2.5, step: 0.25)
            Dial(name: "Sharpness", value: bind(\.sharp, "sharp"), range: 0.25...1)
        }
        VStack(spacing: 2) {
            Text("Light").title()
            Dial(name: "Edge Light", value: bind(\.light, "light"), range: 0...2)
            Dial(name: "Rainbow Edge", value: bind(\.prism, "prism"), range: 0...1)
            Dial(name: "Thickness", value: bind(\.lightWidth, "lw"), range: 0.5...4, step: 0.5, unit: .plain)
            Dial(name: "Direction", value: bind(\.lightAngle, "la"), range: -180...180, step: 15, unit: .degrees)
        }
        VStack(spacing: 2) {
            Text("Color").title()
            Dial(name: "Richness", value: bind(\.color, "color"), range: 0...2.5, step: 0.25)
            Dial(name: "Brightness", value: bind(\.bright, "bright"), range: -1...1)
            if slot == nil {
                Swatches(first: "Clear", clear: true, value: g.tint) { c in set("tint") { $0.tint = c } }.padding(.vertical, 6)
                if g.tint != nil { Dial(name: "Tint", value: bind(\.tintAmount, "ta"), range: 0.1...1) }
            }
        }
        VStack(spacing: 2) {
            Text("Depth").title()
            Dial(name: "Shadow", value: bind(\.shadow, "shadow"), range: 0...1)
            Dial(name: "Inner Glow", value: bind(\.glow, "glow"), range: 0...1)
        }
        VStack(spacing: 2) {
            Text("When You Press").title()
            Dial(name: "Growth", value: bind(\.grow, "grow"), range: 0...1.5)
            Dial(name: "Bounce", value: bind(\.bounce, "bounce"), range: 0...1)
            Dial(name: "Light Ripple", value: bind(\.ripple, "ripple"), range: 0...1)
        }
        VStack(spacing: 0) {
            Text("Comes Alive").title().padding(.bottom, 6)
            toggle("Keys Flow Together", \.merge, "A pressed key reaches for its neighbours like a drop of water")
            toggle("Light Follows the Sun", \.sun, "From the left in the morning, from the right in the evening")
            toggle("Color of the Album", \.album, "A hint of the cover's color while music plays")
            toggle("Pulses With Your Voice", \.voice, "The Dictate key and the Infobar glow while you speak")
        }
    }
    func toggle(_ n: String, _ k: WritableKeyPath<GlassLook, Bool>, _ help: String) -> some View {
        Row(name: n) { Toggle("", isOn: bind(k, "")).toggleStyle(.switch).labelsHidden().accessibilityLabel(n) }.help(help)
    }
}
/// a piece of glass in a given look
struct Sample: View {
    let look: GlassLook, size: CGFloat
    var body: some View {
        let u = size / 78.72
        SceneView(input: { var i = SceneInput(); i.look = look; return i }(), unit: u).frame(width: 96 * u, height: 96 * u)
    }
}
