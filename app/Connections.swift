// Connections: Spotify, Claude and permissions. Everything is off until you switch it on here.
// The engine does the work (engine/src/claude.js and the Spotify part of engine.js); this is the switchboard.
import ApplicationServices
import IOKit.hid
import SwiftUI

final class Connections: ObservableObject {
    private struct File: Codable { var spotifyId = "", focusMusic = false, usage = false, check: Bool?, wave: Bool? }
    struct Channel: Equatable { let id, name: String }
    static let redirect = "http://127.0.0.1:47812/callback"
    private static func template(_ t: String) -> String { DateFormatter.dateFormat(fromTemplate: t, options: 0, locale: .current) ?? "" }
    static let h12 = template("j").contains("a"), monthFirst = template("dMMMM").hasPrefix("M")

    @Published private var file: File
    @Published private(set) var spotify = "off"          // off, waiting, failed, on
    @Published private(set) var found = true
    @Published private(set) var messages = false
    @Published private(set) var error = ""
    @Published private(set) var usageAt: Date?
    @Published private(set) var checkNote = ""
    @Published private(set) var wave = "off"             // Wave Link: off, closed, on
    @Published private(set) var channels: [Channel] = []
    var send: (String, [String: Any]) -> Void = { _, _ in }
    var onChange: () -> Void = {}
    private let path: String

    init(path: String) {
        self.path = path
        file = FileManager.default.contents(atPath: path).flatMap { try? JSONDecoder().decode(File.self, from: $0) } ?? File()
    }
    private func change(_ f: (inout File) -> Void) {
        f(&file)
        do { try JSONEncoder().encode(file).write(to: URL(fileURLWithPath: path), options: .atomic) } catch { log("connections.json: \(error.localizedDescription)") }
    }
    /// what the engine said last; kept, so the usage buttons don't show "Set Up" for a moment at every start
    var usage: Bool { file.usage }
    var spotifyId: String { get { file.spotifyId } set { change { $0.spotifyId = newValue.trimmingCharacters(in: .whitespacesAndNewlines) }; tellEngine() } }
    var focusMusic: Bool { get { file.focusMusic } set { change { $0.focusMusic = newValue }; tellEngine() } }
    var check: Bool { get { file.check == true } set { change { $0.check = newValue }; tellEngine() } }
    var useWave: Bool { get { file.wave == true } set { change { $0.wave = newValue }; tellEngine(); onChange() } }
    func tellEngine() { send("neoConfig", ["h12": Connections.h12, "monthFirst": Connections.monthFirst, "spotifyId": file.spotifyId, "focusMusic": file.focusMusic, "check": check, "wave": useWave]) }
    func login(_ on: Bool) { send("neoSpotify", ["do": on ? "login" : "logout"]) }
    func claude(_ what: String, _ on: Bool) { send("neoClaude", [what: on]) }

    func heard(_ p: [String: Any]) {
        spotify = p["spotify"] as? String ?? "off"
        let c = p["claude"] as? [String: Any] ?? [:]
        found = c["found"] as? Bool ?? false; messages = c["messages"] as? Bool ?? false; error = c["error"] as? String ?? ""; checkNote = p["checkNote"] as? String ?? ""
        let at = (p["usageAt"] as? NSNumber)?.doubleValue ?? 0; usageAt = at > 0 ? Date(timeIntervalSince1970: at / 1000) : nil
        let w = p["wave"] as? [String: Any] ?? [:]
        wave = w["state"] as? String ?? "off"
        channels = (w["channels"] as? [[String: Any]] ?? []).compactMap { c in (c["id"] as? String).map { Channel(id: $0, name: c["name"] as? String ?? $0) } }
        let u = c["usage"] as? Bool ?? false
        if u != file.usage { change { $0.usage = u }; onChange() }
    }
}

struct ConnectionsPanel: View {
    @ObservedObject var s: Studio
    @ObservedObject var c: Connections
    @State private var id = ""
    private let blue = Color(hex: "#64b5ff"), soft = Color.white.opacity(0.6)
    private func text(_ t: String) -> some View { Text(t).foregroundStyle(soft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }
    private func card<V: View>(_ name: String, _ icon: String, @ViewBuilder _ v: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 10) { Label(name, systemImage: icon).font(.system(size: 14, weight: .semibold)); v() }.buttonStyle(.plain)
            .padding(13).frame(maxWidth: .infinity, alignment: .leading).background(.white.opacity(0.07), in: .rect(cornerRadius: 16, style: .continuous))
    }
    private func toggle(_ n: String, _ on: Bool, _ f: @escaping (Bool) -> Void) -> some View {
        HStack { Text(n); Spacer(minLength: 6); Toggle("", isOn: Binding(get: { on }, set: f)).toggleStyle(.switch).labelsHidden().accessibilityLabel(n) }
    }
    private func state(_ t: String, _ color: String) -> some View { HStack(spacing: 7) { Circle().fill(Color(hex: color)).frame(width: 8, height: 8); Text(t) } }

    var body: some View {
        Head(title: "Connections", detail: "All optional, all off until you want them") { EmptyView() }
        card("Spotify", "music.note") {
            text("Covers, play and skip already work with the Spotify app on this Mac. Log in to also control music on your phone or a speaker. This needs Spotify Premium.")
            if c.spotify == "on" {
                state("Connected", "#30d158")
                toggle("Deep Focus with the Timer", c.focusMusic) { c.focusMusic = $0 }
                Button("Disconnect") { c.login(false) }.foregroundStyle(Color(hex: "#ff6961"))
            } else {
                text("1. Create a free app on Spotify’s developer page and tick Web API.\n2. Add this as its Redirect URI.\n3. Paste the app’s Client ID here.")
                HStack(spacing: 14) {
                    Button("Open Page") { NSWorkspace.shared.open(URL(string: "https://developer.spotify.com/dashboard")!) }
                    Button("Copy Redirect URI") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(Connections.redirect, forType: .string) }.help(Connections.redirect)
                }.foregroundStyle(blue)
                Field(hint: "Client ID", text: $id).onAppear { id = c.spotifyId }.onChange(of: id) { _, v in if v.trimmingCharacters(in: .whitespacesAndNewlines) != c.spotifyId { c.spotifyId = v } }
                if c.spotify == "waiting" { state("Waiting for your browser…", "#ff9f0a") }
                if c.spotify == "failed" { state("That didn’t work. Try again.", "#ff453a") }
                Button("Log In with Spotify…") { c.login(true) }.foregroundStyle(blue).disabled(c.spotifyId.isEmpty).opacity(c.spotifyId.isEmpty ? 0.4 : 1)
            }
        }
        card("Claude", "sparkles") {
            if c.found || c.usage || c.messages {
                toggle("Usage Limits", c.usage) { c.claude("usage", $0) }
                text(c.usage ? c.usageAt.map { "Last numbers: " + $0.formatted(.relative(presentation: .named)) + ". They update while you use " + (c.check ? "Claude." : "Claude Code in the terminal.") } ?? "The first numbers arrive after your next message in Claude Code\(c.check ? "" : " in the terminal")."
                             : "Shows your 5-hour and weekly limit. Claude Code passes them to a small script, so Liquid Deck never needs your login.")
                if c.usage {
                    toggle("Also Check for the Desktop App", c.check) { c.check = $0 }
                    Label("Uses a little of your limit. The desktop app doesn’t pass on the numbers, so Liquid Deck sends Claude a one-word message and reads them from the reply: about 600 tokens on Haiku, at most every 10 minutes, only while you use the Claude app or Claude Code is working, also on its own.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color(hex: "#ff9f0a")).fixedSize(horizontal: false, vertical: true)
                    if !c.checkNote.isEmpty { state(c.checkNote, "#ff453a") }
                }
                toggle("Tell Me When It’s Done", c.messages) { c.claude("messages", $0) }
                text("The Infobar shows when Claude Code finished or needs you.")
                text("Switching these on adds an entry to Claude Code’s settings.json, switching them off removes it. A copy of the file is kept next to it.")
            } else { text("Install Claude Code and use it once to see your usage limits and messages here.") }
            if !c.error.isEmpty { state(c.error, "#ff453a") }
        }
        card("Wave Link", "slider.vertical.3") {
            text("Dials for the volume of Elgato Wave Link’s channels, and buttons that mute them.")
            toggle("Control Wave Link", c.useWave) { c.useWave = $0 }
            if c.useWave { if c.wave == "on" { state("Connected", "#30d158") } else { state("Open Wave Link on this Mac.", "#ff9f0a") } }
            text("Elgato offers this connection only to its own app. It stays on this Mac, and an update of Wave Link can break it.")
        }
        card("Permissions", "hand.raised.fill") {
            permission("Input Monitoring", "Reads the Stream Deck’s keys", IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted, "ListenEvent")
            permission("Accessibility", "Media keys, hotkeys, dictation", s.trusted, "Accessibility")
            text("macOS asks for the microphone only if you use the Dictate button.")
        }
    }
    private func permission(_ n: String, _ why: String, _ ok: Bool, _ pane: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) { Text(n); Text(why).font(.system(size: 11)).foregroundStyle(soft) }
            Spacer(minLength: 6)
            if ok { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(hex: "#30d158")).accessibilityLabel("Allowed") }
            else { Button("Allow…") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane)")!) }.foregroundStyle(blue) }
        }
    }
}
