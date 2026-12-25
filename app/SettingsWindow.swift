// The settings in a window of their own: topics on the left, like System Settings.
import ApplicationServices
import IOKit.hid
import SwiftUI

enum Topic: String, CaseIterable {
    case general, deck, saver, connections, updates, help, report          // report: part of Help, only while you write one
    var name: String {
        switch self { case .general: return "General"; case .deck: return "Stream Deck"; case .saver: return "Screensaver"; case .connections: return "Connections"; case .updates: return "Updates"; case .help: return "Help and Credits"; case .report: return "Report a Problem" }
    }
    var icon: String {
        switch self { case .general: return "gearshape.fill"; case .deck: return "square.grid.2x2.fill"; case .saver: return "sparkles.tv.fill"; case .connections: return "link"; case .updates: return "arrow.down.circle.fill"; case .help, .report: return "questionmark.circle.fill" }
    }
    var color: String {
        switch self { case .general: return "#8e8e93"; case .deck: return "#0a84ff"; case .saver: return "#bf5af2"; case .connections: return "#30d158"; case .updates: return "#5e5ce6"; case .help, .report: return "#ff9f0a" }
    }
    var detail: String {
        switch self {
        case .general: return "For this Mac, the same on every page"
        case .deck: return "One is in use at a time. Each model keeps its own pages"
        case .saver: return "What the keys show when nobody is there"
        case .connections: return "All optional, all off until you want them"
        case .updates: return "Liquid Deck asks GitHub, and only if you want it to"
        case .help, .report: return "When something doesn’t work, and who helped"
        }
    }
    static let listed = allCases.filter { $0 != .report && ($0 != .saver || Saver.shared != nil) }
}

/// what macOS has to allow, and asking for it
enum Access {
    static var keys: Bool { IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted }          // Input Monitoring: reading the Stream Deck
    static var control: Bool { AXIsProcessTrusted() }                                                             // Accessibility: pressing keys
    private static var asked = Set<String>()
    /// the first time macOS asks by itself, later only its settings help
    static func ask(_ pane: String) {
        if FAKE == nil, asked.insert(pane).inserted, !(pane == "ListenEvent" ? keys : control) {
            if pane == "ListenEvent", IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeUnknown { IOHIDRequestAccess(kIOHIDRequestTypeListenEvent); return }
            if pane == "Accessibility" { AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary); return }
        }
        Outside.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane)")!)
    }
}
/// both permissions, the check mark comes by itself once you allowed it
struct AccessRows: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(spacing: 12) {
                row("Input Monitoring", "Reads the Stream Deck’s keys", Access.keys, "ListenEvent")
                row("Accessibility", "Media keys, hotkeys, dictation", Access.control, "Accessibility")
            }
        }
    }
    private func row(_ n: String, _ why: String, _ ok: Bool, _ pane: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) { Text(n); Text(why).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)) }
            Spacer(minLength: 6)
            if ok { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(hex: "#30d158")).accessibilityLabel("Allowed") }
            else { Button("Allow…") { Access.ask(pane) }.buttonStyle(.plain).foregroundStyle(Color(hex: "#64b5ff")).fontWeight(.medium) }
        }
    }
}

struct SettingsRoot: View {
    @ObservedObject var s: Studio
    @ObservedObject private var updates = Updates.shared
    @ObservedObject private var p = Prefs.shared
    var body: some View {
        ZStack {
            Backdrop(wall: s.page.wall)
            HStack(spacing: 10) {
                VStack(spacing: 3) { ForEach(Topic.listed, id: \.self) { row($0) }; Spacer(minLength: 0) }.padding(8).padding(.top, 44).frame(width: 204).panel()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if s.topic != .report { Head(title: s.topic.name, detail: s.topic.detail) { EmptyView() } }
                        content
                    }.padding(20).frame(maxWidth: 560, alignment: .leading).frame(maxWidth: .infinity)
                }.scrollIndicators(.never).panel().id(s.topic)          // each topic starts at its top
            }.padding(10)
        }
        .ignoresSafeArea().font(.system(size: 13)).foregroundStyle(.white).frame(minWidth: 640, minHeight: 440)
        .environment(\.colorScheme, .dark).environment(\.look, s.store.layout.look(s.page, nil)).background(Color.black)
    }
    @ViewBuilder private var content: some View {
        switch s.topic {
        case .general: GeneralSettings(s: s)
        case .deck: DeckSettings(s: s)
        case .saver: if Saver.shared != nil { SaverCard(s: s) }
        case .connections: ConnectionsPanel(s: s, c: s.deck.connections)
        case .updates: UpdateCard()
        case .help: HelpSettings(s: s)
        case .report: ReportPanel(s: s)
        }
    }
    private func row(_ t: Topic) -> some View {
        let on = s.topic == t || t == .help && s.topic == .report, news = t == .updates && (updates.offer != nil || updates.undone != nil || p.did != nil)
        return Button { s.topic = t } label: {
            HStack(spacing: 9) {
                RoundedRectangle(cornerRadius: 6.5, style: .continuous).fill(Color(hex: t.color).gradient).frame(width: 24, height: 24).overlay(Image(systemName: t.icon).font(.system(size: 12, weight: .semibold)))
                Text(t.name).fontWeight(on ? .semibold : .regular).lineLimit(1)
                Spacer(minLength: 0)
                if news { Circle().fill(Color(hex: "#ff453a")).frame(width: 8, height: 8).accessibilityLabel("New") }
            }.padding(.horizontal, 8).frame(height: 36).background(.white.opacity(on ? 0.16 : 0), in: .rect(cornerRadius: 10, style: .continuous)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// the models under the name in the window, for a quick change
struct DeckMenu: View {
    @ObservedObject var s: Studio
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !s.connected && s.status != App.absent {
                Dot(s.status, "#ff9f0a")
                if !Access.keys { Button("Allow Input Monitoring…") { Access.ask("ListenEvent") }.buttonStyle(.plain).foregroundStyle(Color(hex: "#64b5ff")).fontWeight(.medium) }
            }
            ForEach(s.boards, id: \.id) { b in DeckRow(s: s, b: b, mine: true) }
            HStack { Text("Brightness"); Spacer(minLength: 6); BrightnessSlider(s: s).frame(width: 150) }
            if s.stuck { Note(BrightnessSlider.hint) }
            Button("Set Up Another Model…") { s.openSettings(.deck) }.buttonStyle(.plain).foregroundStyle(Color(hex: "#64b5ff")).fontWeight(.medium)
        }.padding(14).frame(width: 290).font(.system(size: 13)).foregroundStyle(.white).environment(\.colorScheme, .dark)
    }
}
