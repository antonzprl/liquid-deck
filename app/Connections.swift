// Connections: Spotify, Claude and Wave Link. Everything is off until you switch it on here.
// The engine does the work (engine/src/claude.js and the Spotify part of engine.js); this is the switchboard.
import ApplicationServices
import SwiftUI

final class Connections: ObservableObject {
    private struct File: Codable { var spotifyId = "", focusMusic = false, usage = false, check: Bool?, wave: Bool?, levels: Bool? }
    struct Channel: Equatable { let id, name: String }
    static let redirect = "http://127.0.0.1:47812/callback"
    private static func template(_ t: String) -> String { DateFormatter.dateFormat(fromTemplate: t, options: 0, locale: .current) ?? "" }
    static let h12 = template("j").contains("a"), monthFirst = template("dMMMM").hasPrefix("M")

    @Published private var file: File
    @Published private(set) var spotify = "off"          // off, waiting, failed, on
    @Published private(set) var found = true
    @Published private(set) var messages = false
    @Published private(set) var addons: [String: AddOn.State] = [:]
    @Published private(set) var error = ""
    @Published private(set) var usageAt: Date?
    @Published private(set) var checkNote = ""
    @Published private(set) var wave = "off"             // Wave Link: off, closed, on
    @Published private(set) var channels: [Channel] = []
    var timer = false                                    // the focus timer runs
    var send: (String, [String: Any]) -> Void = { _, _ in }
    var onChange: () -> Void = {}
    var onReady: () -> Void = {}                         // a button has what it needs now, or no longer: the window shows it
    private let path: String

    init(path: String) {
        self.path = path
        file = Safe.read(path, File.self) ?? File()
    }
    private func change(_ f: (inout File) -> Void) {
        f(&file)
        if let d = try? JSONEncoder().encode(file) { Safe.write(d, path) }
    }
    /// what the engine said last; kept, so the usage buttons don't show "Set Up" for a moment at every start
    var usage: Bool { file.usage }
    var spotifyId: String { get { file.spotifyId } set { change { $0.spotifyId = newValue.trimmingCharacters(in: .whitespacesAndNewlines) }; tellEngine() } }
    var focusMusic: Bool { get { file.focusMusic } set { change { $0.focusMusic = newValue }; tellEngine() } }
    var check: Bool { get { file.check == true } set { change { $0.check = newValue }; tellEngine() } }
    var useWave: Bool { get { file.wave == true } set { change { $0.wave = newValue }; tellEngine(); onChange() } }
    var levels: Bool { get { file.levels != false } set { change { $0.levels = newValue ? nil : false }; tellEngine() } }       // how loud its channels are
    var dark = false { didSet { if dark != oldValue { tellEngine() } } }                                                      // nobody sees the deck
    func tellEngine() { send("neoConfig", ["levels": levels, "dark": dark, "h12": Connections.h12, "monthFirst": Connections.monthFirst, "spotifyId": file.spotifyId, "focusMusic": file.focusMusic, "check": check, "wave": useWave, "calm": Power.low]) }
    func login(_ on: Bool) { send("neoSpotify", ["do": on ? "login" : "logout"]) }
    func claude(_ what: String, _ on: Bool) { send("neoClaude", [what: on]) }
    func addon(_ id: String, _ on: Bool) { send("neoAddon", ["id": id, "on": on]) }
    /// what a button of an add-on still needs, nil if nothing
    func needs(_ kind: String) -> (text: String, name: String?, id: String)? {
        guard let (a, _) = AddOn.of(kind), let l = a.switch, let st = addons[a.id], !st.on else { return nil }
        return st.found ? l.needs.map { ($0, l.do ?? "Switch On", a.id) } : l.missing.map { ($0, nil, a.id) }
    }

    func heard(_ p: [String: Any]) {
        spotify = p["spotify"] as? String ?? "off"
        let c = p["claude"] as? [String: Any] ?? [:]
        let was = [found, file.usage], had = addons.mapValues(\.on)
        found = c["found"] as? Bool ?? false; messages = c["messages"] as? Bool ?? false; error = c["error"] as? String ?? ""; checkNote = p["checkNote"] as? String ?? ""
        let at = (p["usageAt"] as? NSNumber)?.doubleValue ?? 0; usageAt = at > 0 ? Date(timeIntervalSince1970: at / 1000) : nil
        let now = (p["addons"] as? [String: [String: Any]] ?? [:]).mapValues { AddOn.State($0) }; if now != addons { addons = now }
        timer = p["timer"] as? Bool ?? false
        let w = p["wave"] as? [String: Any] ?? [:]
        wave = w["state"] as? String ?? "off"
        channels = (w["channels"] as? [[String: Any]] ?? []).compactMap { c in (c["id"] as? String).map { Channel(id: $0, name: c["name"] as? String ?? $0) } }
        let u = c["usage"] as? Bool ?? false
        if u != file.usage { change { $0.usage = u }; onChange() }
        if was != [found, u] || had != addons.mapValues(\.on) { onReady() }
    }
}

struct ConnectionsPanel: View {
    @ObservedObject var s: Studio
    @ObservedObject var c: Connections
    @State private var id = ""
    private let blue = Color(hex: "#64b5ff")

    var body: some View {
        Card("Spotify", "music.note") {
            Note("Covers, play and skip already work with the Spotify app on this Mac. Log in to also control music on your phone or a speaker. This needs Spotify Premium.")
            if c.spotify == "on" {
                Dot("Connected", "#30d158")
                Switch("Deep Focus with the Timer", c.focusMusic) { c.focusMusic = $0 }
                Button("Disconnect") { c.login(false) }.foregroundStyle(Color(hex: "#ff6961"))
            } else {
                Note("1. Create a free app on Spotify’s developer page and tick Web API.\n2. Add this as its Redirect URI.\n3. Paste the app’s Client ID here.")
                HStack(spacing: 14) {
                    Button("Open Page") { Outside.open(URL(string: "https://developer.spotify.com/dashboard")!) }
                    Button("Copy Redirect URI") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(Connections.redirect, forType: .string) }.help(Connections.redirect)
                }.foregroundStyle(blue)
                Field(hint: "Client ID", text: $id).onAppear { id = c.spotifyId }.onChange(of: id) { _, v in if v.trimmingCharacters(in: .whitespacesAndNewlines) != c.spotifyId { c.spotifyId = v } }
                if c.spotify == "waiting" { Dot("Waiting for your browser…", "#ff9f0a") }
                if c.spotify == "failed" { Dot("That didn’t work. Try again.", "#ff453a") }
                Button("Log In with Spotify…") { c.login(true) }.foregroundStyle(blue).disabled(c.spotifyId.isEmpty).opacity(c.spotifyId.isEmpty ? 0.4 : 1)
            }
        }
        Card("Claude", "sparkles") {
            if c.found || c.usage || c.messages {
                Switch("Usage Limits", c.usage) { c.claude("usage", $0) }
                Note(c.usage ? c.usageAt.map { "Last numbers: " + $0.formatted(.relative(presentation: .named)) + ". They update while you use " + (c.check ? "Claude." : "Claude Code in the terminal.") } ?? "The first numbers arrive after your next message in Claude Code\(c.check ? "" : " in the terminal")."
                             : "Shows your 5-hour and weekly limit. Claude Code passes them to a small script, so Liquid Deck never needs your login.")
                if c.usage {
                    Switch("Also Check for the Desktop App", c.check) { c.check = $0 }
                    Label("Uses a little of your limit. The desktop app doesn’t pass on the numbers, so Liquid Deck sends Claude a one-word message and reads them from the reply: about 600 tokens on Haiku, at most every 10 minutes, only while you use the Claude app or Claude Code is working, also on its own.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color(hex: "#ff9f0a")).fixedSize(horizontal: false, vertical: true)
                    if !c.checkNote.isEmpty { Dot(c.checkNote, "#ff453a") }
                }
                Switch("Tell Me When It’s Done", c.messages) { c.claude("messages", $0) }
                Note("The Infobar shows when Claude Code finished or needs you.")
                Note("Switching these on adds an entry to Claude Code’s settings.json, switching them off removes it. A copy of the file is kept next to it.")
            } else { Note("Install Claude Code and use it once to see your usage limits and messages here.") }
            if !c.error.isEmpty { Dot(c.error, "#ff453a") }
        }
        Card("Wave Link", "slider.vertical.3") {
            Note("Dials for the volume of Elgato Wave Link’s channels, and buttons that mute them or put the app in front into one. The channel of the app in front is lit.")
            Switch("Control Wave Link", c.useWave) { c.useWave = $0 }
            if c.useWave { if c.wave == "on" { Dot("Connected", "#30d158") } else { Dot("Open Wave Link on this Mac.", "#ff9f0a") } }
            if c.useWave {
                Switch("Show Sound Levels", c.levels) { c.levels = $0 }
                Note("Uses some power while something plays. Low Power slows them down.")
            }
            Note("Elgato offers this connection only to its own app. It stays on this Mac, and an update of Wave Link can break it.")
        }
        ForEach(AddOn.all.filter { $0.switch != nil && c.addons[$0.id]?.found == true }, id: \.id) { a in
            Card(a.name, a.buttons.first?.icon ?? "puzzlepiece.extension.fill") {
                Switch(a.switch!.name, c.addons[a.id]?.on == true) { c.addon(a.id, $0) }
                if let n = a.switch!.note { Note(n) }
                Note("An add-on in your data folder. It is not part of Liquid Deck.")
                if !c.error.isEmpty { Dot(c.error, "#ff453a") }
            }
        }
    }
}
