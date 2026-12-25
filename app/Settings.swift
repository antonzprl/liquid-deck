// The settings: what belongs to this Mac and not to a page. Their window is in SettingsWindow.swift. Kept in settings.json in the data folder.
import ServiceManagement
import SwiftUI

final class Prefs: ObservableObject {
    static let shared = Prefs(BASE + "/settings.json")
    /// all optional, so files of older and newer versions can be read
    private struct File: Codable { var power: String?, battery: Bool?, solid: Bool?, rest: Int?, ask: Bool?, crash: Double?, saver: String?, saverAfter: Int?, saverStart: String?, saverStays: Bool?, saverLooks: [String: SaverLook]?, updates: Bool?, checked: Double?, later: String?, met: Bool?, betas: Bool?, alone: Bool?, since: Since?, failed: String?, did: Did?, recent: [String]?, shut: [String]?, welcomed: Bool? }
    struct Since: Codable { var version: String, at: Double }
    struct Did: Codable, Equatable { var version: String, news: String, undone: Bool? = nil, clicked: Bool? = nil }
    @Published private var file: File
    private let path: String
    private init(_ p: String) { path = p; file = Safe.read(p, File.self) ?? File() }
    private func change(_ f: (inout File) -> Void) {
        f(&file)
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let d = try? e.encode(file) { Safe.write(d, path) }
        Power.shared.decide()
    }
    var power: Power.Mode { get { file.power.flatMap(Power.Mode.init) ?? .auto } set { change { $0.power = newValue == .auto ? nil : newValue.rawValue } } }
    var battery: Bool { get { file.battery ?? false } set { change { $0.battery = newValue } } }            // low power on battery
    var solid: Bool { get { file.solid ?? true } set { change { $0.solid = newValue } } }                   // the Neo in 3D while trying
    var rest: Int { get { file.rest ?? 0 } set { change { $0.rest = newValue > 0 ? newValue : nil } } }     // minutes until the deck goes dark, 0: never
    var saver: String? { get { file.saver.flatMap { s in Saver.all.contains { $0.0 == s } || OwnSavers.exists(s) ? s : nil } } set { change { $0.saver = newValue } } }       // nil: none
    var saverAfter: Int { get { max(1, file.saverAfter ?? 5) } set { change { $0.saverAfter = newValue } } }          // minutes
    var saverStart: SaverStart { get { file.saverStart.flatMap(SaverStart.init) ?? .both } set { change { $0.saverStart = newValue == .both ? nil : newValue.rawValue } } }      // what makes it start
    var saverStays: Bool { get { file.saverStays ?? false } set { change { $0.saverStays = newValue ? true : nil } } }       // only a press on the deck ends it
    var saverHolds: Bool { saverStays || saverStart == .deck }                                               // the same, with what waits for the deck alone
    func look(_ kind: String) -> SaverLook { file.saverLooks?[kind] ?? SaverLook() }                         // how a built-in one is adjusted
    func wear(_ kind: String, _ l: SaverLook) {
        change { f in var a = f.saverLooks ?? [:]; a[kind] = l == SaverLook() ? nil : l; f.saverLooks = a.isEmpty ? nil : a }
        Saver.shared?.wear(kind, l)
    }
    var ask: Bool { get { file.ask ?? true } set { change { $0.ask = newValue ? nil : false } } }            // offer a report after a crash
    var crash: Date? { get { file.crash.map(Date.init(timeIntervalSince1970:)) } set { change { $0.crash = newValue?.timeIntervalSince1970 } } }      // the last crash you were asked about
    var updates: Bool? { get { file.updates } set { change { $0.updates = newValue } } }                      // look for them once a day, nil: not asked yet
    var betas: Bool { get { file.betas ?? false } set { change { $0.betas = newValue ? true : nil } } }       // hear about betas too
    var checked: Date? { get { file.checked.map(Date.init(timeIntervalSince1970:)) } set { change { $0.checked = newValue?.timeIntervalSince1970 } } }
    var later: String? { get { file.later } set { change { $0.later = newValue } } }                          // the version you don't want to hear about
    var alone: Bool { get { file.alone ?? false } set { change { $0.alone = newValue ? true : nil } } }       // install them without a click
    var since: Since? { get { file.since } set { change { $0.since = newValue } } }                           // the version on offer, and when this Mac first heard of it
    var failed: String? { get { file.failed } set { change { $0.failed = newValue } } }                       // did not start here: never again without a click
    var did: Did? { get { file.did } set { change { $0.did = newValue } } }                                   // what was installed, by itself or after a click, and not told yet
    var recent: [String] { get { file.recent ?? [] } set { change { $0.recent = newValue.isEmpty ? nil : newValue } } }        // kinds of buttons you added last, the newest first
    var shut: [String] { get { file.shut ?? [] } set { change { $0.shut = newValue.isEmpty ? nil : newValue } } }              // groups of the library that are folded up
    var welcomed: Bool? { get { file.welcomed } set { change { $0.welcomed = newValue } } }                                    // the welcome: nil never, false begun, true done
    var met: Bool { get { file.met ?? false } set { change { $0.met = newValue } } }                          // not the first start any more
}

/// opens by itself when you log in
enum Login {
    static var on: Bool { SMAppService.mainApp.status == .enabled }
    /// false: macOS refused, for example because another copy of the app already opens at login
    static func set(_ v: Bool) -> Bool {
        if FAKE != nil { print("WOULD open at login: \(v)"); return ENV["NEO_LOGIN"] != "refused" }
        var ok = true
        do { if v { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { ok = false; log("open at login: \(error.localizedDescription)") }
        if SMAppService.mainApp.status == .requiresApproval { show(); return true }
        return ok
    }
    static func show() { if FAKE != nil { print("WOULD open the login items") } else { SMAppService.openSystemSettingsLoginItems() } }
}

struct GeneralSettings: View {
    @ObservedObject var s: Studio
    @ObservedObject private var p = Prefs.shared
    @ObservedObject private var power = Power.shared
    @State private var login = false                // asked when the page opens: it takes macOS a moment
    var body: some View {
        Card("Start", "power") {
            Switch("Open at Login", login) { s.refused = !Login.set($0); login = Login.on }.onAppear { login = Login.on }
            if s.refused {
                Dot("macOS refused this", "#ff9f0a")
                Note("Another copy of Liquid Deck on this Mac may already open at login. You can check that in System Settings.")
                Button("Open Login Items…") { Login.show() }.buttonStyle(.plain).foregroundStyle(Color(hex: "#64b5ff")).fontWeight(.medium)
            }
        }
        Card("Performance", "gauge.with.dots.needle.67percent") {
            Picker("", selection: Binding(get: { p.power }, set: { p.power = $0 })) { Text("Automatic").tag(Power.Mode.auto); Text("Full").tag(Power.Mode.full); Text("Low Power").tag(Power.Mode.low) }
                .pickerStyle(.segmented).labelsHidden().accessibilityLabel("Performance")
            Dot(now, power.why == nil ? "#30d158" : "#ffd60a")
            Note("Low Power keeps the glass. Moving wallpapers hold still, the 3D Stream Deck you see under Try has less detail, and animations are less smooth.")
            if p.power == .auto {
                Note("Automatic switches to it while your Mac is in Low Power Mode, gets hot or can’t keep up.")
                if Power.hasBattery { Switch("Also on Battery", p.battery) { p.battery = $0 } }
            }
            if Tilt.can { Switch("3D in Try", p.solid) { p.solid = $0 } }
        }
        Card("Permissions", "hand.raised.fill") { AccessRows(); Note("macOS asks for the microphone only if you use the Dictate button.") }
    }
    static func span(_ m: Int) -> String { m == 1 ? "a minute" : m < 60 ? "\(m) minutes" : m == 60 ? "an hour" : "\(m / 60) hours" }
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
struct DeckSettings: View {
    @ObservedObject var s: Studio
    @ObservedObject private var p = Prefs.shared
    var body: some View {
        Card("Display", "sun.max.fill") {
            HStack { Text("Brightness"); Spacer(minLength: 6); BrightnessSlider(s: s).frame(width: 190) }
            if s.stuck { Note(BrightnessSlider.hint) }
            HStack { Text("Turn Off When Away"); Spacer(minLength: 6); Menu1(options: [(0, "Never"), (5, "5 min"), (15, "15 min"), (30, "30 min"), (60, "1 hour"), (120, "2 hours")], value: Binding(get: { p.rest }, set: { p.rest = $0 })) }
            if p.rest > 0 { Note("The keys go dark when nobody has used the Mac or the Stream Deck for \(GeneralSettings.span(p.rest)). The first press only turns them back on. They stay on while the focus timer runs.") } else { Note("The keys always stay on. Choose a time and they go dark when nobody has used the Mac or the Stream Deck for that long.") }
        }
        DecksPanel(s: s)
    }
}
struct HelpSettings: View {
    @ObservedObject var s: Studio
    @ObservedObject private var p = Prefs.shared
    var body: some View {
        HelpPage(s: s)
        Card("Support", "wrench.and.screwdriver.fill") {
            Button("Show the Welcome Again…") { s.showWelcome() }.foregroundStyle(Color(hex: "#64b5ff")).help("Your pages stay. You can add ready-made ones")
            Button("Report a Problem…") { s.report() }.foregroundStyle(Color(hex: "#64b5ff")).help("Opens as an issue on GitHub. You see everything before it is sent")
            Switch("Ask After a Crash", p.ask) { p.ask = $0 }
            Button("Restart Engine") { s.restartEngine() }.foregroundStyle(Color(hex: "#64b5ff")).help("If buttons hang or show something old. Your pages stay as they are")
            HStack(spacing: 14) {
                Button("Show Log") { Outside.open(URL(fileURLWithPath: BASE + "/app.log")) }
                Button("Show Data Folder") { Outside.open(URL(fileURLWithPath: BASE)) }.help("Your pages, photos and settings. Copy this folder to keep a backup")
            }.foregroundStyle(Color(hex: "#64b5ff"))
        }
        CreditsCard()
    }
}
/// who helped, and what of others is inside. Only public user names, never real ones
struct CreditsCard: View {
    static let maker = URL(string: Report.home)?.pathComponents.dropFirst().first ?? ""      // the user name in the address of this repository
    static let coffee = URL(string: "https://ko-fi.com/antonz")!
    static let helpers = [("RozenKatzer", "Tried Wave Link on a real Stream\u{a0}Deck\u{a0}+ and wished for the screensavers"),
                          ("Eastern-Vegetable780", "Tried a real Stream Deck XL and had the idea for Dictate Anywhere")]
    var body: some View {
        Card("Credits", "heart.fill") {
            VStack(alignment: .leading, spacing: 2) {
                Button(Self.maker) { if let u = URL(string: "https://github.com/" + Self.maker) { Outside.open(u) } }.font(.system(size: 17, weight: .semibold)).help("Opens GitHub")
                Note("Made Liquid Deck")
            }
            Button("Support Liquid Deck…") { Outside.open(Self.coffee) }.foregroundStyle(Color(hex: "#64b5ff")).help("Opens Ko-fi, where you can buy me a coffee. Liquid Deck stays free")
            Text("Helpers on Reddit")
            VStack(alignment: .leading, spacing: 7) {
                ForEach(Self.helpers, id: \.0) { h in
                    VStack(alignment: .leading, spacing: 1) { Text(h.0).fontWeight(.semibold); Note(h.1) }.accessibilityElement(children: .combine)
                }
                Note("Thank you for testing on your own Stream Decks!")
            }.font(.system(size: 11))
            Text("Open Source")
            Note("Liquid Deck runs on Node.js and uses ws, a WebSocket library.")
        }
    }
}
/// what the screensaver waits for
enum SaverStart: String, CaseIterable {
    case both, deck, mac, lock, hand
    var name: String {
        switch self {
        case .both: return "Mac and Stream Deck Unused"
        case .deck: return "Stream Deck Unused"
        case .mac: return "Mac Unused"
        case .lock: return "Mac Is Locked"
        case .hand: return "Only by Hand"
        }
    }
    var waits: Bool { self == .both || self == .deck || self == .mac }           // for the minutes under Starts After
    /// what happens, in full sentences. dark: the Stream Deck turns off before it could start
    func text(_ after: String, stays: Bool) -> String {
        let end = self == .deck || stays ? " A press on the Stream Deck brings your buttons back, using the Mac doesn’t." : self == .lock ? " Unlocking the Mac brings your buttons back, or a press on the Stream Deck, then they stay for a minute." : " Your buttons are back as soon as you use the Mac or the Stream Deck."
        switch self {
        case .both: return "Starts when nobody has used the Mac or the Stream Deck for \(after)." + end
        case .deck: return "Starts when nobody has pressed the Stream Deck for \(after), also while you work on the Mac." + end
        case .mac: return "Starts when nobody has used the keyboard, mouse or trackpad for \(after)." + end + " After a press they stay for at least a minute."
        case .lock: return "Starts a few seconds after the Mac is locked." + end
        case .hand: return "Starts with Start Now, or with a Screensaver button on a key." + (stays ? end : " It stays until you press the Stream Deck, or come back after a minute away.")
        }
    }
}
/// the screensaver: small pictures to choose from, like in System Settings
struct SaverCard: View {
    @ObservedObject var s: Studio
    @ObservedObject private var p = Prefs.shared
    @State private var thumbs: [String: CGImage] = [:]
    var body: some View {
        Card("What It Shows", "sparkles.tv.fill") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                tile(nil, "Off", "nosign")
                ForEach(Saver.all, id: \.0) { tile($0.0, $0.1, $0.2) }
                ForEach(s.savers, id: \.0) { k in tile(k.0, k.1, "photo").contextMenu { Button("Move to Trash") { s.forget(saver: k.0) } } }
                Button { s.chooseSaver() } label: { face("Add Your Own…", false) { if s.busySaver { ProgressView().controlSize(.small) } else { Image(systemName: "photo.badge.plus").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white.opacity(0.6)) } } }
                    .disabled(s.busySaver).help("A picture or a video. It fills the whole Stream Deck, a video plays without sound")
            }
            Note("Your own can be a picture (JPEG, PNG, HEIC), an animated GIF or a video (MP4, MOV). Videos play without sound, the first 10 minutes of them.")
            if s.badSaver { Note("This Mac can’t read that file. Pictures, animated GIFs and videos that play in QuickTime work.") }
            if let k = Saver.all.first(where: { $0.0 == p.saver }) { SaverOptions(s: s, kind: k.0, name: k.1, picture: thumbs[k.0]) }
            if p.saver != nil {
                HStack { Text("Starts When"); Spacer(minLength: 6); Menu1(options: SaverStart.allCases.map { ($0, $0.name) }, value: Binding(get: { p.saverStart }, set: { p.saverStart = $0 })) }
                if p.saverStart.waits { HStack { Text("Starts After"); Spacer(minLength: 6); Menu1(options: [(1, "1 min"), (2, "2 min"), (3, "3 min"), (5, "5 min"), (10, "10 min"), (15, "15 min"), (20, "20 min"), (30, "30 min"), (60, "1 hour"), (120, "2 hours")], value: Binding(get: { p.saverAfter }, set: { p.saverAfter = $0 })) } }
                if p.saverStart != .deck { HStack { Text("Ends When"); Spacer(minLength: 6); Menu1(options: [(false, p.saverStart == .lock ? "Mac Is Unlocked" : "Someone Is Back"), (true, "Stream Deck Is Pressed")], value: Binding(get: { p.saverStays }, set: { p.saverStays = $0 })) } }
                Button(s.saving ? "Stop" : "Start Now") { s.preview(!s.saving) }.foregroundStyle(Color(hex: "#64b5ff"))
                if p.saverStart == .both, p.rest > 0, p.rest <= p.saverAfter { Note("It never starts by itself: the Stream Deck turns off after \(GeneralSettings.span(p.rest)) already.") }
                else { Note(p.saverStart.text(GeneralSettings.span(p.saverAfter), stays: p.saverStays) + " The first press does nothing else." + (Power.low ? " In Low Power it holds still." : "")) }
            }
        }.task(id: "\(s.page.wall) \(Board.now.id) \(s.savers.map(\.0))") { let w = Saver.Scene(s.page.wall); for k in Saver.all.map(\.0) + s.savers.map(\.0) { Saver.shared?.thumb(k, w) { thumbs[k] = $0 } } }
        .task(id: p.saver.map(p.look)) {          // while a slider moves, only its newest place is drawn
            try? await Task.sleep(for: .milliseconds(30)); guard !Task.isCancelled, let k = p.saver else { return }
            Saver.shared?.thumb(k, Saver.Scene(s.page.wall)) { thumbs[k] = $0 }
        }
    }
    private func tile(_ id: String?, _ name: String, _ icon: String) -> some View {
        let on = p.saver == id
        return Button { p.saver = id; if s.saving { s.preview(id != nil) } } label: {
            face(name, on) { if let id, let im = thumbs[id] { Image(decorative: im, scale: 2).resizable().interpolation(.high) } else { Image(systemName: icon).font(.system(size: 20, weight: .semibold)).foregroundStyle(.white.opacity(0.6)) } }
        }.accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func face(_ name: String, _ on: Bool, @ViewBuilder _ inside: () -> some View) -> some View {
        VStack(spacing: 5) {
            ZStack { Color.black.opacity(0.35); inside() }.aspectRatio(1.6, contentMode: .fit).clipShape(.rect(cornerRadius: 10, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1) }
                .padding(3).overlay { if on { RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color(hex: "#0a84ff"), lineWidth: 2.5) } }
            Text(name).font(.system(size: 12, weight: on ? .semibold : .regular)).lineLimit(1).truncationMode(.middle).foregroundStyle(on ? .white : .white.opacity(0.7))
        }.contentShape(.rect)
    }
}
struct BrightnessSlider: View {
    static let hint = "Does the brightness stay the same? Unplug the Stream Deck for a few seconds, then plug it in again."       // seen on a real Neo that refused every command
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
