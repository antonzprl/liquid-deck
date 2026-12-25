// The first minutes: which Stream Deck, what macOS has to allow, and ready-made pages to begin with.
import SwiftUI

/// a ready-made page. Works on every model: what doesn't fit is left out, an app that isn't there too
struct Starter: Identifiable {
    let id, name, icon, detail, wall: String
    let keys: () -> [Key?]
    private static func app(_ name: String, _ path: String) -> Key? { FileManager.default.fileExists(atPath: path) ? Kind.app(name, path) : nil }
    private static func apple(_ name: String) -> Key? { app(name, "/System/Applications/\(name).app") }
    private static func other(_ name: String, _ id: String) -> Key? { FAKE != nil ? nil : NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { Kind.app(name, $0.path) } }
    private static func of(_ kind: String) -> Key { Kind.all[kind]!.make() }
    private static func web(_ name: String, _ url: String) -> Key { Key(kind: "web", label: name, press: Act(kind: "web", value: url)) }
    private static var shot: Key { Key(kind: "keys", icon: "camera.viewfinder", press: Act(kind: "hotkey", name: "⇧⌘5", code: 23, mods: NSEvent.ModifierFlags([.shift, .command]).rawValue)) }
    static let all = [
        Starter(id: "music", name: "Music", icon: "music.note", detail: "Volume, playback and what is on", wall: "std-dusk") {
            [of("vol"), Key(kind: "play", icon: "backward.fill", press: Act(kind: "media", value: "prev")), of("play"), of("skip"), of("spotify"), apple("Music"), apple("Podcasts"), other("Spotify", "com.spotify.client"), of("focus")] },
        Starter(id: "work", name: "Work", icon: "briefcase.fill", detail: "Mail, calendar, notes and a focus timer", wall: "std-violet") {
            [of("vol"), apple("Mail"), apple("Calendar"), of("focus"), apple("Notes"), apple("Reminders"), shot, apple("Messages"), app("Safari", "/Applications/Safari.app"), other("Slack", "com.tinyspeck.slackmacgap"), other("Zoom", "us.zoom.xos")] },
        Starter(id: "stream", name: "Streaming", icon: "video.fill", detail: "Your channel, recording and sound", wall: "std-night") {
            [of("vol"), other("OBS", "com.obsproject.obs-studio"), web("Twitch", "https://dashboard.twitch.tv"), web("YouTube", "https://studio.youtube.com"), shot, of("play"), of("skip"), other("Discord", "com.hnc.Discord"), of("focus")] },
        Starter(id: "claude", name: "Claude", icon: "claude", detail: "Dictate anywhere, ask, and see your usage", wall: "std-dawn") {
            [of("vol"), of("anywhere"), of("ask"), of("claudeapp"), of("newchat"), of("u5"), of("u7"), of("dictate"), of("focus")] }]
    /// link: the last key goes on to the next page, on models without another way
    func page(_ id: Int, link: Bool) -> Page {
        let b = Board.now, way = link && !b.touch && b.dials == 0
        var p = Page(id: id, name: name, wall: wall); p.touch.color = "match"
        if way { p.slots[b.keys - 1] = Kind.all["folder"]!.make() }
        for k in keys().compactMap({ $0 }) where !(Kind.of(k).tall && b.dials > 0) {          // the dials have the volume
            if let i = p.free(tall: Kind.of(k).tall) { p.slots[i] = k }
        }
        return p
    }
}

extension Studio {
    func showWelcome() { closeIcon(keep: false); trying = false; filling = nil; pick = .page; welcome = 0; raise() }
    /// the pages you chose. At the very first start they take the place of the standard ones, later they come after yours
    func begin(everyday: Bool, _ l: [Starter]) {
        if fresh, store.past.isEmpty, !l.isEmpty {
            deck.go(to: 0)
            store.edit { y in
                let home = y.pages[0]; var n: [Page] = everyday ? [home] : []
                for s in l { n.append(s.page((n.map(\.id).max() ?? -1) + 1, link: l.count + (everyday ? 1 : 0) > 1)) }
                y.pages = n
            }
            pageIndex = deck.page
        } else if !l.isEmpty {
            let at = store.layout.pages.count
            store.edit { y in for s in l { y.pages.append(s.page((y.pages.map(\.id).max() ?? 0) + 1, link: true)) } }
            show(at)
        }
        let new = fresh; endWelcome(); if new { showTour() }
    }
    func endWelcome() { guard welcome != nil else { return }; welcome = nil; fresh = false; Prefs.shared.welcomed = true }
}

struct WelcomeView: View {
    @ObservedObject var s: Studio
    @State private var everyday = true
    @State private var chosen = Set<String>()
    private let blue = Color(hex: "#64b5ff")
    var body: some View {
        let step = s.welcome ?? 0
        ZStack {
            Color.black.opacity(0.55).contentShape(Rectangle()).onTapGesture {}          // nothing below takes clicks
            VStack(spacing: 20) {
                switch step { case 0: hello; case 1: allow; default: pages }
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    if step > 0 { big("Back", .white.opacity(0.16)) { s.welcome = step - 1 } } else { big("Skip", .white.opacity(0.16)) { s.endWelcome() } }
                    if step < 2 { big("Continue", Color(hex: "#0a84ff")) { s.welcome = step + 1 }.keyboardShortcut(.defaultAction) }
                    else { big(s.fresh || !chosen.isEmpty ? "Start" : "Done", Color(hex: "#0a84ff")) { s.begin(everyday: everyday, Starter.all.filter { chosen.contains($0.id) }) }.keyboardShortcut(.defaultAction).disabled(empty).opacity(empty ? 0.4 : 1) }
                }
                HStack(spacing: 7) { ForEach(0..<3, id: \.self) { i in Circle().fill(.white.opacity(i == step ? 0.9 : 0.25)).frame(width: 6, height: 6) } }.accessibilityHidden(true)
            }
            .padding(28).frame(width: 520, height: 572)
            .background(.black.opacity(0.45), in: .rect(cornerRadius: 30, style: .continuous))
            .glassEffect(.regular.tint(.black.opacity(0.4)), in: .rect(cornerRadius: 30, style: .continuous))
        }.font(.system(size: 13))
    }
    private var empty: Bool { s.fresh && !everyday && chosen.isEmpty }
    private func head(_ icon: String, _ title: String, _ text: String) -> some View {
        VStack(spacing: 9) {
            Image(systemName: icon).font(.system(size: 38, weight: .semibold)).frame(height: 46)
            Text(title).font(.system(size: 24, weight: .bold))
            Text(text).font(.system(size: 14)).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }.padding(.top, 6)
    }
    // ---------- 1: which one ----------
    @ViewBuilder private var hello: some View {
        let there = s.here
        head("square.grid.2x2.fill", "Welcome to Liquid Deck", there.isEmpty ? "Plug in your Stream Deck, or choose the one you want to set up." : there.count == 1 ? "Your \(there[0].name) is plugged in." : "Choose the Stream Deck you want to use.")
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(148), spacing: 10), count: there.isEmpty ? 3 : min(3, there.count)), spacing: 10) {          // one alone lies in the middle
            ForEach(there.isEmpty ? Board.all : there, id: \.id) { b in
                let on = b === Board.now
                Button { s.choose(b) } label: {
                    VStack(spacing: 8) { DeckIcon(b: b).frame(height: 52); Text(b.name.replacingOccurrences(of: "Stream Deck ", with: "")).fontWeight(.medium).lineLimit(1) }
                        .padding(12).frame(maxWidth: .infinity).background(.white.opacity(on ? 0.16 : 0.07), in: .rect(cornerRadius: 16, style: .continuous))
                        .overlay { if on { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(hex: "#0a84ff"), lineWidth: 2.5) } }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
    // ---------- 2: what macOS has to allow ----------
    @ViewBuilder private var allow: some View {
        head("hand.raised.fill", "Two Permissions", "macOS asks before an app may use a device like this. Turn on Liquid Deck in System Settings, the check mark here follows by itself.")
        AccessRows().padding(16).background(.white.opacity(0.08), in: .rect(cornerRadius: 16, style: .continuous))
        VStack(alignment: .leading, spacing: 8) {
            Note("Input Monitoring is needed: without it, the keys stay dark.")
            Note("Accessibility is optional. Only buttons that press keys for you need it, like Play/Pause and hotkeys.")
            Note("If macOS wants to quit and reopen Liquid Deck, let it.")
        }
    }
    // ---------- 3: pages ----------
    @ViewBuilder private var pages: some View {
        head("square.on.square", s.fresh ? "Choose Your First Pages" : "Add Ready-Made Pages", "As many as you like. You can change every button later.")
        VStack(spacing: 7) {
            if s.fresh { tile("Everyday", "house.fill", "Music, a focus timer and Safari", everyday) { everyday.toggle() } }
            ForEach(Starter.all) { t in tile(t.name, t.icon, t.detail, chosen.contains(t.id)) { if chosen.remove(t.id) == nil { chosen.insert(t.id) } } }
        }
        Button("Bring Pages from Elgato’s App…") { s.endWelcome(); s.chooseElgatoProfile() }.buttonStyle(.plain).foregroundStyle(blue).fontWeight(.medium)
    }
    private func tile(_ n: String, _ i: String, _ d: String, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            HStack(spacing: 12) {
                Glyph(name: i, size: 16).frame(width: 28)
                VStack(alignment: .leading, spacing: 1) { Text(n).fontWeight(.semibold); Text(d).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)) }
                Spacer(minLength: 0)
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 17, weight: .medium)).foregroundStyle(on ? Color(hex: "#0a84ff") : .white.opacity(0.35))
            }.padding(.horizontal, 13).frame(height: 46).background(.white.opacity(on ? 0.14 : 0.06), in: .rect(cornerRadius: 13, style: .continuous)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(n).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func big(_ t: String, _ c: Color, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Text(t).fontWeight(.semibold).frame(maxWidth: .infinity).frame(height: 36).background(c, in: .rect(cornerRadius: 11, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain)
    }
}
