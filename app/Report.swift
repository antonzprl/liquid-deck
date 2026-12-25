// Report a Problem: collects what helps to find a mistake and opens it in the browser as a new issue on GitHub.
// The app itself sends nothing. Issues are public, so every line of a log goes through Tidy first, and the window shows the exact text.
import AppKit
import IOKit.hid
import SwiftUI

/// takes out what is nobody's business: names, folders, addresses, logins
struct Tidy {
    private static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: .caseInsensitive) }
    private static func swap(_ s: String, _ r: NSRegularExpression, _ t: String) -> String { r.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: t) }
    /// in this order: whole kinds of lines first, then what can be anywhere in a line
    private static let rules: [(NSRegularExpression, String)] = [
        (#"^import: (nothing|\d+ pages).*$"#, "import: $1"),
        (#"^icon pack: (added, \d+ icons|removed$|locked$|not readable$|too large$|error \d+$)?.*$"#, "icon pack: $1"),
        (#"^plugin (\S+): (?!Node\.js not found$|made as a web page).*$"#, "plugin $1: <what the plugin said>"),
        (#"playing on .+ \((\w+)\), volume"#, "playing on <device> ($1), volume"),          // lines of versions before 2.17
        (#"(mic users besides meter \d+): \[.*\]"#, "$1: <apps>"),
        (#"^spotify token: (\d+) .*"error":"([a-z_]{1,40})".*$"#, "spotify token: $1 $2"),
        (#"^handoff: (?!from |gone$)\S+ \((\w+)\)$"#, "handoff: <app> ($1)"),               // lines of 2.17.0
        (#"Command failed: (?:\S*/)?([\w.-]+).*$"#, "Command failed: $1"),
        (#"[a-z][a-z0-9+.-]*://\S+"#, "<address>"),
        (#"[^\s"“”„«»<>()]+@[^\s"“”„«»<>()]+\.\w+"#, "<email>"),
        (#"(?:~|/(?:Users|Volumes|Applications|Network|private|var|tmp|home|opt|Library))/[^\n"“”„«»:;,()]*"#, "<path>"),
        (#"(/[a-z][\w/-]*)\?[^\s:]+"#, "$1"),                                                   // what was asked for, without its details
        (#"\b((?-i:E[A-Z_]{4,})) (?!127\.0\.0\.1\b|localhost\b)[^\s,;)]+"#, "$1 <address>"),
        (#"\b(?!127\.0\.0\.1\b)\d{1,3}(?:\.\d{1,3}){3}\b"#, "<address>"),
        (#"(?<![\w:])(?:[0-9a-f]{0,4}:){3,}[0-9a-f]{0,4}(?:%\w+)?"#, "<address>"),
        (#"["“”„«»][^"“”„«»]*["“”„«»]"#, "<name>"),
        (#"\b(?=[\w-]*\d)(?=[\w-]*[a-z])[\w-]{16,}|\b\w{28,}|\b\d{9,}\b"#, "<id>"),
        (#"-?\b\d+\.\d{3,}\b"#, "<number>")].map { (re($0.0), $0.1) }
    /// words the app writes itself: a page called Spotify must not black out half of the log
    private static let usual: Set<String> = Set((Kind.list.flatMap(\.1).flatMap { [$0.id, $0.name, $0.engine] } + Board.all.map(\.name) + [
        "Liquid Deck engine helper glass room live again new pictures display asleep ready after started stopped connected pid status no not found using now cut for mac goes to sleep woke up quit lost write failed unplugged",
        "wallpaper volume read token login check usage messages on off ok plugin plugins page pages next previous play pause mute open listening error action app apps web shortcut hotkey text sound media bar infobar status true false yes and the with music lamp light timer dial"])
        .joined(separator: " ").lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
    private let names: NSRegularExpression?, own: NSRegularExpression?
    private static func any(_ l: [String]) -> NSRegularExpression? {
        let l = Set(l.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.count > 2 }).sorted { $0.count > $1.count }
        return l.isEmpty ? nil : re("(?<![\\p{L}\\p{N}])(?:" + l.map(NSRegularExpression.escapedPattern).joined(separator: "|") + ")(?![\\p{L}\\p{N}])")
    }
    /// names: who uses this Mac. own: what they typed themselves, for example the names of their pages
    init(names n: [String], own o: [String]) {
        names = Self.any(n + n.flatMap { $0.split { !$0.isLetter && !$0.isNumber }.map(String.init) }.filter { !["mac", "macbook", "imac", "mini", "pro", "air", "studio", "local", "von", "van", "the"].contains($0.lowercased()) })
        own = Self.any(o.filter { v in !v.lowercased().split { !$0.isLetter && !$0.isNumber }.allSatisfy { Self.usual.contains(String($0)) } })
    }
    func line(_ s: String) -> String {
        var s = s.replacingOccurrences(of: "`", with: "'")
        for (r, t) in Self.rules { s = Self.swap(s, r, t) }
        if let own { s = Self.swap(s, own, "<yours>") }
        if let names { s = Self.swap(s, names, "<name>") }
        return s.count > 220 ? s.prefix(220) + "…" : s
    }
    /// everything someone typed into the app, from the layouts of all models, the connections and the token for Cider
    static func typed(in dir: String) -> [String] {
        var out: [String] = []
        func walk(_ v: Any, _ mine: Bool) {
            if let d = v as? [String: Any] { for (k, x) in d { walk(x, mine || ["name", "label", "value", "text", "body", "app", "appName", "opts", "spotifyId", "token"].contains(k)) } }
            else if let a = v as? [Any] { for x in a { walk(x, mine) } }
            else if mine, let s = v as? String { out.append(s) }
        }
        for f in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where f.hasSuffix(".json") && (f.hasPrefix("layout") || f == "connections.json" || f == "cider-token.json") {
            if let d = FileManager.default.contents(atPath: dir + "/" + f), let j = try? JSONSerialization.jsonObject(with: d) { walk(j, false) }
        }
        return out
    }
    static var people: [String] {
        if FAKE != nil { return (ENV["NEO_PEOPLE"] ?? "").split(separator: ",").map(String.init) }
        return [NSUserName(), NSFullUserName(), Host.current().localizedName ?? "", ProcessInfo.processInfo.hostName]
    }
}

/// what macOS wrote down when a part of the app stopped unexpectedly
struct Crash {
    let part: String, at: Date, text: [String], app: Bool          // app: the app itself, not one of its helpers
    static var dir: String { FAKE.map { $0 + "/crashes" } ?? NSHomeDirectory() + "/Library/Logs/DiagnosticReports" }
    /// newest first
    static func all(since: Date, _ tidy: Tidy) -> [Crash] {
        let fm = FileManager.default
        return ((try? fm.contentsOfDirectory(atPath: dir)) ?? []).compactMap { f -> Crash? in
            guard f.hasSuffix(".ips"), ["LiquidDeck", "helper", "miclevel"].contains(where: f.hasPrefix) else { return nil }
            guard let at = (try? fm.attributesOfItem(atPath: dir + "/" + f))?[.modificationDate] as? Date, at > since, let d = fm.contents(atPath: dir + "/" + f) else { return nil }
            return read(d, at, tidy)
        }.sorted { $0.at > $1.at }
    }
    /// only the few fields that help. The rest of the file (which Mac, which user, what else was running) is never looked at
    static func read(_ d: Data, _ at: Date, _ tidy: Tidy) -> Crash? {
        guard let cut = d.firstIndex(of: 10), let h = try? JSONSerialization.jsonObject(with: d[..<cut]) as? [String: Any], let b = try? JSONSerialization.jsonObject(with: d[(cut + 1)...]) as? [String: Any],
              (b["procPath"] as? String)?.contains("Liquid Deck.app/") == true, let part = b["procName"] as? String else { return nil }
        let x = b["exception"] as? [String: Any] ?? [:], t = b["termination"] as? [String: Any] ?? [:]
        var text = ["\(part) \(h["app_version"] as? String ?? "") stopped \(Report.time.string(from: at)) UTC: \(x["type"] as? String ?? "?") \(x["signal"] as? String ?? "")".replacingOccurrences(of: "  ", with: " ")]
        let said = (t["details"] as? [String] ?? []) + (b["asi"] as? [String: [String]] ?? [:]).sorted { $0.key < $1.key }.flatMap(\.value)
        text += ([t["indicator"] as? String].compactMap { $0 } + said).prefix(3).map(tidy.line)
        let images = (b["usedImages"] as? [[String: Any]] ?? []).map { $0["name"] as? String ?? "?" }
        if let n = b["faultingThread"] as? Int, let l = b["threads"] as? [[String: Any]], l.indices.contains(n) {
            text += (l[n]["frames"] as? [[String: Any]] ?? []).prefix(24).enumerated().map { i, f in
                let k = f["imageIndex"] as? Int ?? -1
                return tidy.plain("\(i) \(images.indices.contains(k) ? images[k] : "?") \(f["symbol"] as? String ?? "+\(f["imageOffset"] as? Int ?? 0)")")
            }
        }
        return Crash(part: part, at: at, text: text, app: part == "LiquidDeck")
    }
}
extension Tidy { func plain(_ s: String) -> String { String((names.map { Self.swap(s, $0, "<name>") } ?? s).replacingOccurrences(of: "`", with: "'").prefix(160)) } }      // names of functions look like logins to the other rules

final class Report: ObservableObject {
    static let shared = Report()
    static let home = "https://github.com/antonzprl/liquid-deck"          // the only address of a person in this project: where the issues go
    /// GitHub refuses a link from about 7600 characters on, and forgets the text from about 6000 on if you have to log in first
    static let room = 5000
    static let time: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "MM-dd HH:mm"; return f }()
    static var dir: String { BASE + "/report" }

    @Published var words = ""
    @Published var kinds = false { didSet { gather() } }
    @Published var picture = false
    @Published private(set) var photo: CGImage?                          // the window, as it was when you opened the report
    @Published private(set) var sent = false
    private(set) var files: [URL] = []
    @Published private(set) var facts = ""
    @Published private(set) var recent: [String] = []                    // newest first
    @Published private(set) var long: [String] = []
    @Published private(set) var crashes: [Crash] = []
    var look: () -> CGImage? = { nil }, tell: (Bool) -> String = { _ in "" }      // from the app: a picture of its window, and how things are

    /// a new report, or back to the one you began. p: the window before the report covered part of it, nil if it was closed
    func open(_ p: CGImage?) {
        if sent { words = ""; picture = false; kinds = false; sent = false; files = [] }
        photo = p; gather(); if picture { takePicture() }
    }
    private func gather() {
        facts = tell(kinds)
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            let tidy = Tidy(names: Tidy.people, own: Tidy.typed(in: BASE)), log = Self.both()
            let r = Self.lines(log, each: 3, most: 60, tidy), l = Self.lines(log, each: 8, most: 400, tidy), c = Array(Crash.all(since: Date(timeIntervalSinceNow: -7 * 86400), tidy).prefix(3))
            DispatchQueue.main.async { [self] in recent = r; long = l; crashes = c }
        }
    }
    func takePicture() { if photo == nil { photo = look() } }

    // ---------- the logs ----------
    /// both logs in one, oldest first. Lines without a time belong to a longer message and can hold anything: left out
    private static func both() -> [(at: String, who: String, text: String)] {
        var out: [(at: String, who: String, text: String)] = []
        for (f, who) in [("app.log", "app"), ("engine.log", "engine")] {
            for p in [f + ".old", f] {
                guard let d = FileManager.default.contents(atPath: BASE + "/" + p) else { continue }
                for l in String(decoding: d, as: UTF8.self).split(separator: "\n") where l.count > 25 && l.hasPrefix("20") && l.dropFirst(10).first == "T" && l.dropFirst(23).first == "Z" { out.append((String(l.prefix(23)), who, String(l.dropFirst(25)))) }
            }
        }
        return Array(out.sorted { $0.at < $1.at }.suffix(4000))
    }
    /// newest first. What comes again and again is shown a few times and counted
    private static func lines(_ log: [(at: String, who: String, text: String)], each: Int, most: Int, _ tidy: Tidy) -> [String] {
        var out: [String] = [], n: [String: Int] = [:], last: [String: Int] = [:]
        for e in log.reversed() {
            let k = e.who + e.text.split(omittingEmptySubsequences: false) { $0.isNumber }.filter { !$0.isEmpty }.joined(separator: "0")
            if n[k] == nil && out.count >= most { continue }
            n[k, default: 0] += 1
            if n[k]! <= each && out.count < most { last[k] = out.count; out.append("\(e.at.dropFirst(5).prefix(14).replacingOccurrences(of: "T", with: " ")) \(e.who): \(tidy.line(e.text))") }
        }
        for (k, i) in last where n[k]! > each { out[i] += " (\(n[k]! - each) more before)" }
        return out
    }

    // ---------- the text ----------
    var ready: Bool { !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var title: String { let l = words.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "\n").first.map(String.init) ?? ""; return l.count > 70 ? l.prefix(69) + "…" : l }
    static func encode(_ s: String) -> String {
        var ok = CharacterSet(charactersIn: "a"..."z"); ok.insert(charactersIn: "A"..."Z"); ok.insert(charactersIn: "0"..."9"); ok.insert(charactersIn: "-._~ ")
        return (s.addingPercentEncoding(withAllowedCharacters: ok) ?? "").replacingOccurrences(of: " ", with: "+")
    }
    private var start: String { Self.home + "/issues/new?title=\(Self.encode(title))&body=" }
    private static func block(_ t: String, _ l: [String]) -> String { l.isEmpty ? "" : "\n\n**\(t)**\n```\n\(l.joined(separator: "\n"))\n```" }
    /// exactly what goes into the link: your words, how things are, then as much of the crash and the newest lines of the log as fits
    var issue: String {
        func size(_ s: String) -> Int { Self.encode(s).count }
        let end = "\n\n" + facts; var left = Self.room - start.count - size(end)
        var mine = words.trimmingCharacters(in: .whitespacesAndNewlines)
        if size(mine) > left {
            let more = "… (the rest is in the file)"; var n = left - size(more), cut = ""
            for c in mine { n -= size(String(c)); if n < 0 { break }; cut.append(c) }
            mine = cut + more
        }
        left -= size(mine)
        var out = mine + end
        if let c = crashes.first(where: \.app) ?? crashes.first { let b = Self.block("Last crash", Array(c.text.prefix(12))); if size(b) <= left { out += b; left -= size(b) } }
        var log: [String] = []; left -= size(Self.block("Log, times in UTC", [""]))
        for l in recent { left -= size(l + "\n"); if left < 0 { break }; log.insert(l, at: 0) }
        return out + Self.block("Log, times in UTC", log)
    }
    /// the longer version for the file
    var whole: String { ([words.trimmingCharacters(in: .whitespacesAndNewlines), facts] + crashes.map { $0.text.joined(separator: "\n") } + ["Log, times in UTC\n" + long.reversed().joined(separator: "\n")]).filter { !$0.isEmpty }.joined(separator: "\n\n") + "\n" }
    var link: URL { URL(string: start + Self.encode(issue))! }

    /// opens the browser. The files stay here: only you can put them into the issue
    func send() {
        let fm = FileManager.default, text = URL(fileURLWithPath: Self.dir + "/Liquid Deck Report.txt"), image = URL(fileURLWithPath: Self.dir + "/Liquid Deck Window.png")
        try? fm.createDirectory(atPath: Self.dir, withIntermediateDirectories: true); try? fm.removeItem(at: image)
        files = []
        do { try whole.write(to: text, atomically: true, encoding: .utf8); files.append(text) } catch { log("report: \(error.localizedDescription)") }
        if picture, let photo { Glass.save(photo, image.path); files.append(image) }
        sent = Outside.open(link)
    }
}

struct ReportPanel: View {
    @ObservedObject var s: Studio
    @ObservedObject private var r = Report.shared
    @State private var file = false
    private let blue = Color(hex: "#64b5ff")
    var body: some View {
        Head(title: "Report a Problem", detail: r.sent ? "Your browser has it now" : "You send it yourself, as a public issue on GitHub") { EmptyView() }
        if r.sent { done } else { form }
    }
    @ViewBuilder private var form: some View {
        Card("What Happened?", "text.bubble.fill") {
            TextEditor(text: $r.words).font(.system(size: 13)).scrollContentBackground(.hidden).scrollIndicators(.never).padding(.horizontal, 5).padding(.vertical, 8).frame(height: 84)
                .background(.white.opacity(0.12), in: .rect(cornerRadius: 9, style: .continuous)).accessibilityLabel("What happened")
                .overlay(alignment: .topLeading) { if r.words.isEmpty { Text("What did you do, and what went wrong?").foregroundStyle(.white.opacity(0.4)).padding(.horizontal, 10).padding(.vertical, 8).allowsHitTesting(false) } }
            Note("Everyone can read it. Please leave out names and passwords.")
        }
        Card("Also Include", "paperclip") {
            Switch("Kinds of Buttons", r.kinds) { r.kinds = $0 }.help("Which kinds of buttons are on this page, without their names")
            Switch("Window Picture", r.picture) { r.picture = $0; if $0 { r.takePicture() } }
            if r.picture, let p = r.photo {
                Image(decorative: p, scale: 1).resizable().aspectRatio(contentMode: .fit).clipShape(.rect(cornerRadius: 9, style: .continuous))
                Note("It shows your pages, buttons and apps. Saved as a file for you to add.")
            }
        }
        Card("Exact Text", "eye.fill") {
            Picker("", selection: $file) { Text("Issue").tag(false); Text("Longer File").tag(true) }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("What to show")
            ScrollView { Text(file ? r.whole : r.issue).font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.8)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(9) }
                .scrollIndicators(.never).frame(height: 118).background(.black.opacity(0.3), in: .rect(cornerRadius: 9, style: .continuous))
            Note(file ? "Stays on this Mac unless you add it to the issue." : "Private things are taken out of the log.").help("Names, folders, addresses and logins")
        }
        big("Continue on GitHub…") { r.send() }.opacity(r.ready ? 1 : 0.4).disabled(!r.ready)
        Note("You need a free GitHub account. Nothing is sent until you create the issue there.")
    }
    @ViewBuilder private var done: some View {
        Card("Create the Issue There", "checkmark.circle.fill") {
            Note("Look it over in your browser and create the issue. Until then, nothing is sent.")
            Button("Open It Again") { r.send() }.foregroundStyle(blue)
        }
        Card(r.files.count > 1 ? "Add the Files" : "Add the Longer Log", "paperclip") {
            Note(r.files.count > 1 ? "The picture and a longer log are saved on this Mac. To add them, drag them into the issue. Then everyone can see them, too." : "It is saved as a file on this Mac. To add it, drag it into the issue. Then everyone can read it, too.")
            Button("Show in Finder") { Outside.show(r.files) }.foregroundStyle(blue)
        }
        big("Done") { s.topic = .help }
    }
    private func big(_ t: String, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Text(t).fontWeight(.semibold).frame(maxWidth: .infinity).frame(height: 34).background(Color(hex: "#0a84ff"), in: .rect(cornerRadius: 11, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain)
    }
}

/// asks once after the app stopped unexpectedly. A small window instead of an alert, because an alert would stop the deck until somebody answers
struct CrashQuestion: View {
    let done: (Bool) -> Void
    @State private var never = false
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.bubble.fill").font(.system(size: 34, weight: .semibold)).foregroundStyle(Color(hex: "#ffd60a")).padding(.top, 6)
            Text("Liquid Deck closed unexpectedly").font(.system(size: 14, weight: .bold))
            Text("Would you like to report it? You see everything before it is sent.").font(.system(size: 12)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Toggle("Don’t ask again", isOn: $never).toggleStyle(.checkbox).font(.system(size: 12))
            HStack(spacing: 8) {
                button("Not Now", .white.opacity(0.16)) { answer(false) }.keyboardShortcut(.cancelAction)
                button("Report…", Color(hex: "#0a84ff")) { answer(true) }.keyboardShortcut(.defaultAction)
            }.padding(.top, 2)
        }.foregroundStyle(.white).padding(18).frame(width: 270)
    }
    private func answer(_ yes: Bool) { if never { Prefs.shared.ask = false }; done(yes) }
    private func button(_ t: String, _ c: Color, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Text(t).font(.system(size: 13, weight: .medium)).frame(maxWidth: .infinity).frame(height: 30).background(c, in: .rect(cornerRadius: 9, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain)
    }
}
