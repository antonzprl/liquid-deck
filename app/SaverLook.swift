// How the built-in screensavers look: what you can adjust for each one, and the panel for it in the settings.
import SwiftUI
import simd

/// nil is the standard everywhere, so nothing changes until you move something, and files of other versions can be read
struct SaverLook: Codable, Equatable {
    var bend: Double?, frost: Double?, light: Double?, prism: Double?, edge: Double?        // the glass, as in GlassLook
    var tint: String?, tintAmount: Double?
    var dim: Double?                                   // how much darker the wallpaper gets, 0...1
    var thick: Double?, date: Bool?                    // clock
    var count: Double?, big: Double?, speed: Double?   // drops; speed also silk
    var folds: Double?, bright: Double?, colors: String?      // silk; colors: a palette, or one color of your own (#rrggbb)

    /// one slider
    struct Part { let id, name: String, key: WritableKeyPath<SaverLook, Double?>, range: ClosedRange<Double>, home: Double; var step = 0.1, unit = Dial.Unit.percent }
    static func glass(_ kind: String) -> [Part] {
        kind == "silk" ? [] : [Part(id: "bend", name: "Bending", key: \.bend, range: 0...3, home: 1, step: 0.25), Part(id: "frost", name: "Frost", key: \.frost, range: 0...1, home: 0),
         Part(id: "light", name: "Edge Light", key: \.light, range: 0...2, home: 1), Part(id: "prism", name: "Rainbow Edge", key: \.prism, range: 0...4, home: 1, step: 0.25), Part(id: "edge", name: "Edge Width", key: \.edge, range: 0.4...2, home: 1)]
    }
    static func shape(_ kind: String, _ b: Board = .now) -> [Part] {
        let speed = Part(id: "speed", name: "Speed", key: \.speed, range: 0.25...4, home: 1, step: 0.25)
        switch kind {
        case "clock": return [Part(id: "thick", name: "Thickness", key: \.thick, range: 0.5...1.2, home: 1)]
        case "drops": return [Part(id: "count", name: "Number", key: \.count, range: 2...24, home: b.cols < 6 ? 9 : 14, step: 1, unit: .points), Part(id: "big", name: "Size", key: \.big, range: 0.5...1.8, home: 1), speed]
        case "silk": return [Part(id: "folds", name: "Folds", key: \.folds, range: 2...10, home: 7, step: 1, unit: .points), Part(id: "light", name: "Edge Light", key: \.light, range: 0...2, home: 1), Part(id: "bright", name: "Brightness", key: \.bright, range: 0.4...1.8, home: 1), speed]
        default: return []
        }
    }
    static func wall(_ kind: String) -> [Part] { kind == "silk" ? [] : [Part(id: "dim", name: "Darker", key: \.dim, range: 0...1, home: kind == "clock" ? 0.38 : 0.08)] }
    static func parts(_ kind: String, _ b: Board = .now) -> [Part] { shape(kind, b) + glass(kind) + wall(kind) }
    /// the board comes along, because this runs while drawing, and Board.now belongs to the main thread
    func value(_ id: String, _ kind: String, _ b: Board) -> Float {
        guard let p = SaverLook.parts(kind, b).first(where: { $0.id == id }) else { return 1 }
        return Float(min(p.range.upperBound, max(p.range.lowerBound, self[keyPath: p.key] ?? p.home)))
    }

    // ---------- the colors of silk ----------
    static let palettes: [(String, String, [SIMD3<Float>])] = [
        ("violet", "Violet", [[0.05, 0.22, 0.98], [0.36, 0.14, 0.98], [0.88, 0.12, 0.72], [1.0, 0.36, 0.26], [0.06, 0.62, 0.90]]),
        ("ocean", "Ocean", [[0.02, 0.20, 0.72], [0.02, 0.48, 0.86], [0.08, 0.80, 0.78], [0.26, 0.40, 0.98], [0.02, 0.62, 0.62]]),
        ("sunset", "Sunset", [[0.62, 0.08, 0.42], [0.96, 0.20, 0.28], [1.0, 0.50, 0.16], [1.0, 0.74, 0.26], [0.86, 0.14, 0.54]]),
        ("forest", "Forest", [[0.02, 0.34, 0.26], [0.08, 0.60, 0.34], [0.56, 0.80, 0.22], [0.04, 0.52, 0.50], [0.16, 0.68, 0.28]]),
        ("graphite", "Graphite", [[0.20, 0.22, 0.27], [0.44, 0.47, 0.54], [0.74, 0.77, 0.83], [0.32, 0.35, 0.42], [0.56, 0.60, 0.68]])]
    var own: String? { colors.flatMap { $0.hasPrefix("#") ? $0 : nil } }
    /// five colors and the dark behind them, above and below
    var dyes: [SIMD3<Float>] {
        guard let own else {
            let c = (SaverLook.palettes.first { $0.0 == colors } ?? SaverLook.palettes[0])
            return c.2 + (c.0 == "violet" ? [[0.020, 0.018, 0.075], [0.055, 0.018, 0.095]] : [c.2[0] * 0.07, c.2[1] * 0.06])
        }
        let c = NSColor(Color(hex: own)).usingColorSpace(.sRGB) ?? .white, h = c.hueComponent, s = c.saturationComponent, b = max(0.25, c.brightnessComponent)       // neighbours of your color, lighter and darker
        return [(-0.03, 1.0, 0.72), (-0.01, 1.0, 0.95), (0.0, 0.8, 1.12), (0.02, 0.92, 1.0), (0.01, 1.0, 0.62), (0, 1, 0.10), (0.01, 1, 0.08)].map { d, x, y in
            let q = NSColor(hue: (h + d + 1).truncatingRemainder(dividingBy: 1), saturation: s * x, brightness: min(1, b * y), alpha: 1).usingColorSpace(.sRGB)!
            return SIMD3(Float(q.redComponent), Float(q.greenComponent), Float(q.blueComponent))
        }
    }
    /// red, green, blue, and how strong
    var dyed: SIMD4<Float> {
        guard let tint, let c = NSColor(Color(hex: tint)).usingColorSpace(.sRGB) else { return .zero }
        return SIMD4(Float(c.redComponent), Float(c.greenComponent), Float(c.blueComponent), Float(min(1, max(0, tintAmount ?? 0.6))))
    }
}

/// below the tiles: everything that can be adjusted for the chosen one, with a picture that follows
struct SaverOptions: View {
    @ObservedObject var s: Studio
    @ObservedObject private var p = Prefs.shared
    let kind: String, name: String, picture: CGImage?
    private var look: SaverLook { p.look(kind) }
    private func set(_ f: (inout SaverLook) -> Void) { var l = look; f(&l); p.wear(kind, l) }
    private func dials(_ parts: [SaverLook.Part]) -> some View {
        ForEach(parts, id: \.id) { d in
            Dial(name: d.name, value: Binding(get: { look[keyPath: d.key] ?? d.home }, set: { v in set { $0[keyPath: d.key] = abs(v - d.home) < 0.0001 ? nil : v } }), range: d.range, step: d.step, home: d.home, unit: d.unit)
        }
    }
    var body: some View {
        let l = look, glass = SaverLook.glass(kind)
        Button { withAnimation(.snappy) { s.adjusting.toggle() } } label: {
            HStack { Text("Adjust \(name)").fontWeight(.medium); Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).rotationEffect(.degrees(s.adjusting ? 180 : 0)) }.contentShape(Rectangle())
        }.foregroundStyle(Color(hex: "#64b5ff"))
        if s.adjusting {
            if let picture { Image(decorative: picture, scale: 2).resizable().interpolation(.high).aspectRatio(1.6, contentMode: .fit).clipShape(.rect(cornerRadius: 12, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1) } }
            if kind == "silk" {
                HStack(spacing: 0) {
                    ForEach(SaverLook.palettes, id: \.0) { c in
                        dot(c.1, l.own == nil && (l.colors ?? "violet") == c.0, LinearGradient(colors: c.2[0..<4].map { Color(red: Double($0.x), green: Double($0.y), blue: Double($0.z)) }, startPoint: .topLeading, endPoint: .bottomTrailing)) { set { $0.colors = c.0 == "violet" ? nil : c.0 } }
                        Spacer(minLength: 0)
                    }
                    dot("Any color", l.own != nil, l.own.map { AnyShapeStyle(Color(hex: $0)) } ?? AnyShapeStyle(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))) { ColorPanel.shared.open(l.own ?? "#ff375f") { c in set { $0.colors = c } } }
                        .onDisappear { ColorPanel.shared.close() }
                }
            }
            VStack(spacing: 2) { dials(SaverLook.shape(kind)) }
            if kind == "clock", Board.now.infobar || Board.now.dials > 0 { Switch("Show Date", l.date ?? true) { v in set { $0.date = v ? nil : false } } }
            if !glass.isEmpty {
                VStack(spacing: 2) {
                    Text("Glass").title(); dials(glass)
                    Swatches(first: "Clear", clear: true, value: l.tint) { c in set { $0.tint = c } }.padding(.vertical, 6)
                    if l.tint != nil { Dial(name: "Tint", value: Binding(get: { look.tintAmount ?? 0.6 }, set: { v in set { $0.tintAmount = v } }), range: 0.1...1) }
                }
                VStack(spacing: 2) { Text("Wallpaper").title(); dials(SaverLook.wall(kind)) }
            }
            if l != SaverLook() { Button("Reset \(name)") { set { $0 = SaverLook() } }.foregroundStyle(Color(hex: "#64b5ff")) }
        }
    }
    private func dot(_ name: String, _ on: Bool, _ fill: some ShapeStyle, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Circle().fill(fill).frame(width: 26, height: 26).overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1)).padding(3).overlay(Circle().strokeBorder(.white, lineWidth: 2).opacity(on ? 1 : 0))
        }.help(name).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
}
