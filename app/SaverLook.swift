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
    var rain: Double?, patina: Double?, branch: Bool?         // neon, clockwork, blossoms
    var petals: Bool?, mosaic: Bool?                   // combined with others: petals falling in front of it, and everything in large pixels

    /// what can be put on top of each one
    static func mixes(_ kind: String) -> (petals: Bool, mosaic: Bool) { (["clock", "drops", "silk", "neon", "pixels", "clockwork"].contains(kind), ["drops", "silk", "blossoms", "neon", "clockwork"].contains(kind)) }

    /// one slider
    struct Part { let id, name: String, key: WritableKeyPath<SaverLook, Double?>, range: ClosedRange<Double>, home: Double; var step = 0.1, unit = Dial.Unit.percent }
    static func glass(_ kind: String) -> [Part] {
        !["clock", "drops"].contains(kind) ? [] : [Part(id: "bend", name: "Bending", key: \.bend, range: 0...3, home: 1, step: 0.25), Part(id: "frost", name: "Frost", key: \.frost, range: 0...1, home: 0),
         Part(id: "light", name: "Edge Light", key: \.light, range: 0...2, home: 1), Part(id: "prism", name: "Rainbow Edge", key: \.prism, range: 0...4, home: 1, step: 0.25), Part(id: "edge", name: "Edge Width", key: \.edge, range: 0.4...2, home: 1)]
    }
    static func shape(_ kind: String, _ b: Board = .now) -> [Part] {
        let speed = Part(id: "speed", name: "Speed", key: \.speed, range: 0.25...4, home: 1, step: 0.25)
        switch kind {
        case "clock": return [Part(id: "thick", name: "Thickness", key: \.thick, range: 0.5...1.2, home: 1)]
        case "drops": return [Part(id: "count", name: "Number", key: \.count, range: 2...24, home: b.cols < 6 ? 9 : 14, step: 1, unit: .points), Part(id: "big", name: "Size", key: \.big, range: 0.5...1.8, home: 1), speed]
        case "silk": return [Part(id: "folds", name: "Folds", key: \.folds, range: 2...10, home: 7, step: 1, unit: .points), Part(id: "light", name: "Edge Light", key: \.light, range: 0...2, home: 1), Part(id: "bright", name: "Brightness", key: \.bright, range: 0.4...1.8, home: 1), speed]
        case "blossoms": return [Part(id: "count", name: "Petals", key: \.count, range: 0.2...2.5, home: 1), Part(id: "big", name: "Size", key: \.big, range: 0.6...1.8, home: 1), speed]
        case "neon": return [Part(id: "bright", name: "Glow", key: \.bright, range: 0.3...2, home: 1), Part(id: "rain", name: "Rain", key: \.rain, range: 0...2, home: 1), speed]
        case "pixels": return [Part(id: "big", name: "Pixel Size", key: \.big, range: 0.5...2, home: 1, step: 0.25), speed]
        case "clockwork": return [Part(id: "big", name: "Size", key: \.big, range: 0.6...1.6, home: 1), Part(id: "patina", name: "Patina", key: \.patina, range: 0...1.5, home: 0.7), speed]
        default: return []
        }
    }
    /// how dark the wallpaper gets, for those that show it
    static func wall(_ kind: String) -> [Part] { ["silk", "neon", "pixels", "clockwork"].contains(kind) ? [] : [Part(id: "dim", name: "Darker", key: \.dim, range: 0...1, home: kind == "clock" ? 0.38 : kind == "blossoms" ? 0.25 : 0.08)] }
    static func parts(_ kind: String, _ b: Board = .now) -> [Part] { shape(kind, b) + glass(kind) + wall(kind) }
    /// the board comes along, because this runs while drawing, and Board.now belongs to the main thread
    func value(_ id: String, _ kind: String, _ b: Board) -> Float {
        guard let p = SaverLook.parts(kind, b).first(where: { $0.id == id }) else { return 1 }
        return Float(min(p.range.upperBound, max(p.range.lowerBound, self[keyPath: p.key] ?? p.home)))
    }

    // ---------- colors ----------
    /// the choice for each one, its standard first
    static func choices(_ kind: String) -> [(String, String, [SIMD3<Float>])] { kind == "silk" ? palettes : painted[kind] ?? [] }
    static func hex(_ s: String) -> [SIMD3<Float>] { s.split(separator: " ").map { let v = UInt32($0, radix: 16)!; return SIMD3(Float(v >> 16 & 255), Float(v >> 8 & 255), Float(v & 255)) / 255 } }
    /// what each number of colors means stands above its shader (PaintedShaders.swift)
    static let painted: [String: [(String, String, [SIMD3<Float>])]] = [
        "blossoms": [("pink", "Pink", hex("ffe9f0 ffc2d6 e8618f ffd76a 5b3a38")), ("white", "White", hex("ffffff fff1ec f0a8a0 ffd76a 4d3a34")), ("deep", "Deep Pink", hex("ff9cc2 ff6fa5 c01f66 ffe08a 4a2a33")),
                     ("lilac", "Lilac", hex("efe4ff cdb4ff 8358d8 ffe08a 463a4c")), ("amber", "Amber", hex("ffc46b ff8f3e c23a1c ffe9a8 4b3226"))],
        "neon": [("neon", "Neon", hex("ff2d8a 21e0ff 9a4dff ff7a3c 38f0c0 0a0a26 5a1c6e")), ("ice", "Ice", hex("3fb8ff 7df3ff 4a6bff c5e8ff 34e5d8 050d22 12406e")), ("ember", "Ember", hex("ff5a1f ffb02e ff2f4f ff8a5c ffd98a 160710 6e2418")),
                 ("acid", "Acid", hex("9dff3c 2bffa0 f2ff4a 19e0c8 c86bff 04140f 14523c")), ("violet", "Violet", hex("b44dff ff4de1 5f6bff ff7ab8 8ad4ff 0c0626 3a1a7a"))],
        "pixels": [("dusk", "Dusk", hex("1d1b4b 4a2a78 a13f86 ee6b6f ffb36b ffe3c2 b0528c 74447f 3d2b5c 191433 fff0b8 35306f")), ("night", "Night", hex("070b24 0f1a46 1b2f6c 31539a 5a86c4 dce9ff 5f7db4 35538c 1c2f5c 0a1230 ffe9a6 14285c")),
                   ("day", "Day", hex("2f74c8 4f97df 7dbcec a9d9f3 d6eff5 ffffff 9cc3dc 6d9ab4 3f7d6c 1c4640 fff3c0 2f7fae")), ("mint", "Mint", hex("0b2522 12403a 1d6455 3b9273 86c79a dcf5cf 4d9b7e 2f7a66 184c43 081c1b f1ffd2 14463f")),
                   ("sepia", "Sepia", hex("2b1a14 4f2f20 85532f c08a4c ecc685 fff0cf b07c4a 8a5a36 55351f 21130d ffe9b0 5a3a24"))],
        "clockwork": [("brass", "Brass", hex("c9963f e6bd62 b06a3a d8a852 8e8a80 5a4430 ffd9a0")), ("copper", "Copper", hex("c0693f e59a6a 9a4a2e d98a54 b89a6a 4a3028 ffd0a8")), ("steel", "Steel", hex("8f98a3 c9d2da 6d7682 aab4be b59a62 343a44 eaf2ff")),
                      ("gold", "Gold", hex("e8b13a ffd873 c98a22 f5c95a d9d4c6 3a2c20 ffe9b8")), ("dark", "Black", hex("4a4744 b08a4a 383634 5c5751 c99a4a 1f1d1d ffd2a0"))]]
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
    /// the same for each of the painted ones
    func dyes(_ kind: String) -> [SIMD3<Float>] { let all = SaverLook.choices(kind); return (all.first { $0.0 == colors } ?? all[0]).2 }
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
            let choices = SaverLook.choices(kind)
            if !choices.isEmpty {
                HStack(spacing: 0) {
                    ForEach(choices, id: \.0) { c in
                        dot(c.1, l.own == nil && (l.colors ?? choices[0].0) == c.0, LinearGradient(colors: c.2[(kind == "pixels" ? 1..<5 : 0..<(kind == "blossoms" ? 3 : 4))].map { Color(red: Double($0.x), green: Double($0.y), blue: Double($0.z)) }, startPoint: .topLeading, endPoint: .bottomTrailing)) { set { $0.colors = c.0 == choices[0].0 ? nil : c.0 } }
                        if kind == "silk" || c.0 != choices.last!.0 { Spacer(minLength: 0) }
                    }
                    if kind == "silk" { dot("Any color", l.own != nil, l.own.map { AnyShapeStyle(Color(hex: $0)) } ?? AnyShapeStyle(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))) { ColorPanel.shared.open(l.own ?? "#ff375f") { c in set { $0.colors = c } } }
                        .onDisappear { ColorPanel.shared.close() } }
                }
            }
            VStack(spacing: 2) { dials(SaverLook.shape(kind)) }
            if kind == "clock", Board.now.infobar || Board.now.dials > 0 { Switch("Show Date", l.date ?? true) { v in set { $0.date = v ? nil : false } } }
            if kind == "blossoms" { Switch("Show Branch", l.branch ?? true) { v in set { $0.branch = v ? nil : false } } }
            let mixes = SaverLook.mixes(kind)
            if mixes.petals || mixes.mosaic {
                VStack(spacing: 8) {
                    Text("Combine With").title()
                    if mixes.petals { Switch("Cherry Blossoms", l.petals == true) { v in set { $0.petals = v ? true : nil } } }
                    if mixes.mosaic { Switch("Pixel Art", l.mosaic == true) { v in set { $0.mosaic = v ? true : nil } } }
                }
            }
            if !glass.isEmpty {
                VStack(spacing: 2) {
                    Text("Glass").title(); dials(glass)
                    Swatches(first: "Clear", clear: true, value: l.tint) { c in set { $0.tint = c } }.padding(.vertical, 6)
                    if l.tint != nil { Dial(name: "Tint", value: Binding(get: { look.tintAmount ?? 0.6 }, set: { v in set { $0.tintAmount = v } }), range: 0.1...1) }
                }
            }
            if !SaverLook.wall(kind).isEmpty { VStack(spacing: 2) { Text("Wallpaper").title(); dials(SaverLook.wall(kind)) } }
            if l != SaverLook() { Button("Reset \(name)") { set { $0 = SaverLook() } }.foregroundStyle(Color(hex: "#64b5ff")) }
        }
    }
    private func dot(_ name: String, _ on: Bool, _ fill: some ShapeStyle, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Circle().fill(fill).frame(width: 26, height: 26).overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1)).padding(3).overlay(Circle().strokeBorder(.white, lineWidth: 2).opacity(on ? 1 : 0))
        }.help(name).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
}
