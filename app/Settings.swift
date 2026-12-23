// The settings: what belongs to this Mac and not to a page. Kept in settings.json in the data folder.
import ServiceManagement
import SwiftUI

final class Prefs: ObservableObject {
    static let shared = Prefs(BASE + "/settings.json")
    /// all optional, so files of older and newer versions can be read
    private struct File: Codable { var power: String?, battery: Bool?, solid: Bool?, rest: Int?, ask: Bool?, crash: Double? }
    @Published private var file: File
    private let path: String
    private init(_ p: String) { path = p; file = FileManager.default.contents(atPath: p).flatMap { try? JSONDecoder().decode(File.self, from: $0) } ?? File() }
    private func change(_ f: (inout File) -> Void) {
        f(&file)
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        do { try e.encode(file).write(to: URL(fileURLWithPath: path), options: .atomic) } catch { log("settings.json: \(error.localizedDescription)") }
        Power.shared.decide()
    }
    var power: Power.Mode { get { file.power.flatMap(Power.Mode.init) ?? .auto } set { change { $0.power = newValue == .auto ? nil : newValue.rawValue } } }
    var battery: Bool { get { file.battery ?? false } set { change { $0.battery = newValue } } }            // low power on battery
    var solid: Bool { get { file.solid ?? true } set { change { $0.solid = newValue } } }                   // the Neo in 3D while trying
    var rest: Int { get { file.rest ?? 0 } set { change { $0.rest = newValue > 0 ? newValue : nil } } }     // minutes until the deck goes dark, 0: never
    var ask: Bool { get { file.ask ?? true } set { change { $0.ask = newValue ? nil : false } } }            // offer a report after a crash
    var crash: Date? { get { file.crash.map(Date.init(timeIntervalSince1970:)) } set { change { $0.crash = newValue?.timeIntervalSince1970 } } }      // the last crash you were asked about
}

/// opens by itself when you log in
enum Login {
    static var on: Bool { SMAppService.mainApp.status == .enabled }
    static func set(_ v: Bool) {
        if FAKE != nil { print("WOULD open at login: \(v)"); return }
        do { if v { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { log("open at login: \(error.localizedDescription)") }
        if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}

struct SettingsPanel: View {
    @ObservedObject var s: Studio
    @ObservedObject private var p = Prefs.shared
    @ObservedObject private var power = Power.shared
    @State private var login = false                // asked when the page opens: it takes macOS a moment
    var body: some View {
        Head(title: "Settings", detail: "For this Mac, the same on every page") { EmptyView() }
        Card("Performance", "gauge.with.dots.needle.67percent") {
            Picker("", selection: Binding(get: { p.power }, set: { p.power = $0 })) { Text("Automatic").tag(Power.Mode.auto); Text("Full").tag(Power.Mode.full); Text("Low Power").tag(Power.Mode.low) }
                .pickerStyle(.segmented).labelsHidden().accessibilityLabel("Performance")
            Dot(now, power.why == nil ? "#30d158" : "#ffd60a")
            Note("Low Power keeps the glass. Moving wallpapers hold still, the 3D Neo is drawn more simply, and animations are less smooth.")
            if p.power == .auto {
                Note("Automatic switches to it while your Mac is in Low Power Mode, gets hot or can’t keep up.")
                if Power.hasBattery { Switch("Also on Battery", p.battery) { p.battery = $0 } }
            }
            if Tilt.can { Switch("3D Neo in Try", p.solid) { p.solid = $0 } }
        }
        Card("Stream Deck", "square.grid.2x2.fill") {
            HStack { Text("Brightness"); Spacer(minLength: 6); BrightnessSlider(s: s).frame(width: 130) }
            HStack { Text("Turn Off When Away"); Spacer(minLength: 6); Menu1(options: [(0, "Never"), (5, "5 min"), (15, "15 min"), (30, "30 min"), (60, "1 hour")], value: Binding(get: { p.rest }, set: { p.rest = $0 })) }
            if p.rest > 0 { Note("The keys go dark when nobody has used the Mac or the Stream Deck for \(p.rest == 60 ? "an hour" : "\(p.rest) minutes"). The first press only turns them back on. They stay on while the focus timer runs.") }
        }
        Card("General", "gearshape.fill") {
            Switch("Open at Login", login) { Login.set($0); login = Login.on }.onAppear { login = Login.on }
        }
        Card("Help", "questionmark.circle.fill") {
            Button("Report a Problem…") { s.report() }.foregroundStyle(Color(hex: "#64b5ff")).help("Opens as an issue on GitHub. You see everything before it is sent")
            Switch("Ask After a Crash", p.ask) { p.ask = $0 }
            Button("Restart Engine") { s.restartEngine() }.foregroundStyle(Color(hex: "#64b5ff")).help("If buttons hang or show something old. Your pages stay as they are")
            HStack(spacing: 14) {
                Button("Show Log") { Outside.open(URL(fileURLWithPath: BASE + "/app.log")) }
                Button("Show Data Folder") { Outside.open(URL(fileURLWithPath: BASE)) }.help("Your pages, photos and settings. Copy this folder to keep a backup")
            }.foregroundStyle(Color(hex: "#64b5ff"))
            Note("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "of the tests")")
        }
    }
    private var now: String {
        switch power.why {
        case nil: return "Running in full"
        case .chosen: return "Low Power is on"
        case .saving: return "Low Power: your Mac saves energy"
        case .hot: return "Low Power: your Mac is hot"
        case .battery: return "Low Power: your Mac is on battery"
        case .slow: return "Low Power: this Mac can’t keep up"
        }
    }
}
struct BrightnessSlider: View {
    @ObservedObject var s: Studio
    var body: some View { Slider(value: Binding(get: { s.brightness }, set: { let v = Dial.exact ? $0 : Dial.snap($0, 10...100, 10, nil); if v != s.brightness { s.brightness = v; s.setBrightness(Int(v)) } }), in: 10...100).accessibilityLabel("Brightness") }
}

// ---------- the parts Settings and Connections are made of ----------
struct Card<V: View>: View {
    let name, icon: String, content: V
    init(_ n: String, _ i: String, @ViewBuilder _ v: () -> V) { name = n; icon = i; content = v() }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { Label(name, systemImage: icon).font(.system(size: 14, weight: .semibold)); content }.buttonStyle(.plain)
            .padding(13).frame(maxWidth: .infinity, alignment: .leading).background(.white.opacity(0.07), in: .rect(cornerRadius: 16, style: .continuous))
    }
}
struct Note: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View { Text(text).foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }
}
struct Switch: View {
    let name: String, on: Bool, set: (Bool) -> Void
    init(_ n: String, _ o: Bool, _ f: @escaping (Bool) -> Void) { name = n; on = o; set = f }
    var body: some View { HStack { Text(name); Spacer(minLength: 6); Toggle("", isOn: Binding(get: { on }, set: set)).toggleStyle(.switch).labelsHidden().accessibilityLabel(name) } }
}
struct Dot: View {
    let text, color: String
    init(_ t: String, _ c: String) { text = t; color = c }
    var body: some View { HStack(spacing: 7) { Circle().fill(Color(hex: color)).frame(width: 8, height: 8); Text(text) } }
}
