// Updates: looks for a newer release on GitHub, checks that it really comes from this project, and puts it in the place of the app.
// The pages and settings are not part of the app. They are copied before every update, and an update that does not start is undone.
import CryptoKit
import Security
import SwiftUI

/// small files that must not get lost: one that can't be read is kept for a look, and the last one that worked takes its place
enum Safe {
    static func read<T: Decodable>(_ path: String, _ t: T.Type) -> T? {
        let fm = FileManager.default, name = (path as NSString).lastPathComponent, spare = path + ".backup", d = fm.contents(atPath: path)
        if let d, let v = try? JSONDecoder().decode(t, from: d) { try? d.write(to: URL(fileURLWithPath: spare), options: .atomic); return v }
        let last = fm.contents(atPath: spare), old = last.flatMap { try? JSONDecoder().decode(t, from: $0) }
        if d != nil {
            try? fm.moveItem(atPath: path, toPath: path + ".broken-\(Int(Date().timeIntervalSince1970))")
            log("\(name) was unreadable, kept a copy and went back to \(old == nil ? "the standard" : "the backup")")
        }
        if old != nil { try? last!.write(to: URL(fileURLWithPath: path), options: .atomic) }
        return old
    }
    static func write(_ d: Data, _ path: String) {
        for p in [path, path + ".backup"] { do { try d.write(to: URL(fileURLWithPath: p), options: .atomic) } catch { log("\((p as NSString).lastPathComponent): error \((error as NSError).code)"); return } }
    }
}

final class Updates: ObservableObject {
    static let shared = Updates()
    /// what `./neo release` writes about a version. It is signed as a whole, so nobody can offer an old version as a new one
    struct News: Codable, Equatable { var version: String, build: Int, size: Int, sha256: String, macos: String, news: String }
    private struct Letter: Codable { var about: String, signature: String }
    enum State: Equatable { case quiet, checking, latest, found(News), loading(News, Double), installing(News), failed(String, News?) }
    @Published private(set) var state = State.quiet
    @Published private(set) var beta = false                    // the one on offer is a beta
    /// one entry of GitHub's public list of releases. The list says which are betas, the signed note says everything else
    private struct Entry: Decodable { struct File: Decodable { let name: String }; let tag_name: String, prerelease, draft: Bool, assets: [File]; var version: String { tag_name.hasPrefix("v") ? String(tag_name.dropFirst()) : tag_name } }
    private static let list = FAKE != nil ? url("releases.json", nil) : URL(string: Report.home.replacingOccurrences(of: "https://github.com/", with: "https://api.github.com/repos/") + "/releases?per_page=20")!
    @Published private(set) var undone: String?                 // the version that did not start, so the one before is back
    var restart: () -> Void = {}

    /// the public half of the key in the keychain (tools/keys.js). Changing it cuts off everyone who has the app
    private static let key = FAKE != nil ? ENV["NEO_UPDATE_KEY"] ?? "" : "yqHuW9fqA7jbRNhCInIXMs+W92v5FGsV+HFFFUirf3Y="
    static let app = FAKE != nil ? ENV["NEO_APP"] ?? "/nowhere" : Bundle.main.bundlePath
    private static let desk = BASE + "/update"
    static let page = Report.home + "/releases/latest"
    static let mine = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0.0"          // the tests run without an app around them
    /// the certificate of every download (tools/keys.js)
    private static let certificate = "a27af372cece83d2d4dff6173edbfe911ea0b9fa"
    /// one you built yourself is signed with your own certificate: a download in its place would lose the permissions. Only whoever has the project's certificate builds one that can update itself
    static let ownBuild: Bool = {
        if ENV["NEO_APP"] != nil { return !FileManager.default.fileExists(atPath: app + "/Contents/Helpers/node") }          // the made-up apps of the tests
        var me: SecCode?, r: SecRequirement?
        guard SecCodeCopySelf([], &me) == errSecSuccess, let me, SecRequirementCreateWithString("certificate leaf = H\"\(certificate)\"" as CFString, [], &r) == errSecSuccess, let r else { return true }
        return SecCodeCheckValidity(me, [], r) != errSecSuccess
    }()
    private static func url(_ file: String, _ version: String?) -> URL {
        if FAKE != nil { return URL(fileURLWithPath: (ENV["NEO_UPDATE"] ?? "/nowhere") + "/" + (file == "update.json" ? version.map { $0 + "-" } ?? "" : "") + file) }          // a test never asks GitHub
        return URL(string: Report.home + (version.map { "/releases/download/v\($0)/" } ?? "/releases/latest/download/") + file)!       // latest: never a beta
    }
    /// GitHub learns nothing but that someone asked: no cookies, no version
    private let net: URLSession = { let c = URLSessionConfiguration.ephemeral; c.httpAdditionalHeaders = ["User-Agent": "Liquid Deck"]; c.requestCachePolicy = .reloadIgnoringLocalCacheData; c.timeoutIntervalForRequest = 30; return URLSession(configuration: c) }()
    private var watch: NSKeyValueObservation?, timer: Timer?, before: (News, Bool)?          // before: what was on offer when it asked again

    static func newer(_ a: String, _ b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) { let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0; if p != q { return p > q } }
        return false
    }
    var offer: News? { switch state { case .found(let n), .loading(let n, _), .installing(let n), .failed(_, .some(let n)): return n; default: return nil } }
    /// worth a button at the top of the window
    var shown: Bool { offer.map { $0.version != Prefs.shared.later } ?? false }
    var busy: Bool { switch state { case .checking, .loading, .installing: return true; default: return false } }

    /// at every start
    func start() {
        let fm = FileManager.default
        if let d = fm.contents(atPath: Self.desk + "/undone") { undone = String(decoding: d, as: UTF8.self); Prefs.shared.later = undone; Prefs.shared.failed = undone; Prefs.shared.did?.undone = true; log("the update to \(undone!) did not start, this version is back"); try? fm.removeItem(atPath: Self.desk) }
        else if fm.fileExists(atPath: Self.desk + "/waiting") { DispatchQueue.main.asyncAfter(deadline: .now() + (FAKE == nil ? 5 : 1)) { Self.started() } }
        else { try? fm.removeItem(atPath: Self.desk) }          // a download that was waiting for a quiet moment
        if let d = Prefs.shared.did, d.version != Self.mine {
            if Self.newer(d.version, Self.mine) { Prefs.shared.failed = d.version }          // it isn't here, whatever the reason: trying again would restart the app over and over
            if d.undone == true { undone = d.version } else { Prefs.shared.did = nil }
        }
        guard FAKE == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in self?.daily() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in self?.daily() }
    }
    /// tells the one that swapped the apps that this version works. Also when it is quit before the five seconds are over
    static func started() {
        guard FileManager.default.fileExists(atPath: desk + "/waiting"), !FileManager.default.fileExists(atPath: desk + "/ok") else { return }
        FileManager.default.createFile(atPath: desk + "/ok", contents: Data(mine.utf8)); log("updated to \(mine)")
        if Prefs.shared.did == nil { Prefs.shared.did = .init(version: mine, news: news, clicked: true) }          // without a click, the version before has already written it
    }
    /// what is new in this version: docs/news.txt, which the build puts into the app. Empty if it is about another one
    private static var news: String {
        guard let f = ENV["NEO_NEWS"] ?? Bundle.main.path(forResource: "news", ofType: "txt"), let t = try? String(contentsOfFile: f, encoding: .utf8) else { return "" }
        let l = t.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        return l.count == 2 && l[0] == mine ? l[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""
    }
    private func daily() { if Prefs.shared.updates == true, !busy, offer == nil, Date().timeIntervalSince(Prefs.shared.checked ?? .distantPast) > 86400 { check(quietly: true) } }
    // ---------- without a click ----------
    /// so long a version has to be known before it is installed without a click. A bad one can be taken back until then
    static let patience = 2 * 86400.0
    private var sure = Date.distantPast, asked = Date.distantPast, pause = Date.distantPast, ready: (News, String)?          // GitHub last said it is still there; last time we asked for that; not before; already downloaded
    /// says whether nobody is there
    var free: () -> Bool = { false }
    /// from when on the version on offer may be installed without a click. nil: never
    var due: Date? {
        let p = Prefs.shared
        guard p.alone, p.updates == true, let n = offer, n.version != p.failed, let s = p.since, s.version == n.version, Self.hindrance == nil else { return nil }
        return Date(timeIntervalSince1970: s.at + Self.patience)
    }
    /// called every second while nobody is there
    func alone() {
        guard offer != nil, !busy, Date() > pause, let d = due, d <= Date() else { return }
        if -sure.timeIntervalSinceNow < 600 { install(alone: true) }
        else if -asked.timeIntervalSinceNow > 1800 { asked = Date(); check(quietly: true) }          // it may have been taken back since yesterday
    }
    /// the news lie over the window until you read them. What went wrong stays a button at the top
    static var tells: Bool { Prefs.shared.did.map { $0.undone != true } ?? false }
    /// you read what happened while you were away
    func told() { Prefs.shared.did = nil; undone = nil }
    /// tests: heard of it so many days ago, or no longer sure that it is there
    func pretend(days: Double) { Prefs.shared.since?.at = Date().timeIntervalSince1970 - days * 86400 }
    func doubt() { sure = .distantPast; asked = .distantPast }

    func later() { Prefs.shared.later = offer?.version; state = .quiet }

    func check(quietly: Bool = false) {
        guard !busy else { return }
        before = offer.map { ($0, beta) }; state = .checking; beta = false
        if !quietly { if undone != nil { Prefs.shared.did = nil }; undone = nil }
        guard Prefs.shared.betas else { ask(Self.url("update.json", nil), quietly); return }
        net.dataTask(with: Self.list) { [weak self] d, _, _ in
            let new = d.flatMap { try? JSONDecoder().decode([Entry].self, from: $0) }?.filter { e in !e.draft && e.assets.contains { $0.name == "update.json" } }.max { Self.newer($1.version, $0.version) }
            DispatchQueue.main.async { self?.beta = new?.prerelease == true; self?.ask(Self.url("update.json", new?.version), quietly) }       // no list: at least the newest full release
        }.resume()
    }
    /// after the choice between full releases and betas changed: what is on offer may not fit any more
    func betas(_ on: Bool) { Prefs.shared.betas = on; guard !busy else { return }; let asked = state != .quiet; state = .quiet; if asked || Prefs.shared.updates == true { check() } }
    private func ask(_ u: URL, _ quietly: Bool) {
        net.dataTask(with: u) { [weak self] d, r, e in
            DispatchQueue.main.async {
                guard let self else { return }
                let code = (r as? HTTPURLResponse)?.statusCode ?? (e == nil ? 200 : 0)
                if code != 0 { Prefs.shared.checked = Date() }
                if code == 404 { self.state = quietly ? .quiet : .latest; return }              // no release with an update in it yet
                guard code == 200, let d else { log("update check: \(e.map { "error \(($0 as NSError).code)" } ?? "answer \(code)")"); if quietly, let b = self.before { self.state = .found(b.0); self.beta = b.1 } else { self.state = quietly ? .quiet : .failed("GitHub can’t be reached right now.", nil) }; return }
                guard let n = Self.open(d) else { log("update check: the note is not signed by this project"); self.state = quietly ? .quiet : .failed("The answer doesn’t come from Liquid Deck, so it was ignored.", nil); return }
                let v = ProcessInfo.processInfo.operatingSystemVersion
                guard Self.newer(n.version, Self.mine), !Self.newer(n.macos, "\(v.majorVersion).\(v.minorVersion)") else { self.state = quietly ? .quiet : .latest; return }
                log("update: \(n.version) is there"); if !quietly { Prefs.shared.later = nil }
                if let s = Prefs.shared.since, s.version == n.version, s.at <= Date().timeIntervalSince1970 {} else { Prefs.shared.since = .init(version: n.version, at: Date().timeIntervalSince1970) }
                self.sure = Date(); self.state = .found(n)
            }
        }.resume()
    }
    private static func open(_ d: Data) -> News? {
        guard let l = try? JSONDecoder().decode(Letter.self, from: d), let k = Data(base64Encoded: key), let s = Data(base64Encoded: l.signature),
              let p = try? Curve25519.Signing.PublicKey(rawRepresentation: k), p.isValidSignature(s, for: Data(l.about.utf8)) else { return nil }
        return try? JSONDecoder().decode(News.self, from: Data(l.about.utf8))
    }

    /// why this copy can't replace itself, in words for the person in front of it
    static var hindrance: String? {
        let fm = FileManager.default
        if ownBuild { return "You built this copy yourself. Get the new version from GitHub and build it again." }
        if app.contains("/AppTranslocation/") { return "Move Liquid Deck into your Applications folder and open it again, then it can update itself." }
        if !fm.isWritableFile(atPath: app) || !fm.isWritableFile(atPath: (app as NSString).deletingLastPathComponent) { return "Your account may not change this app. Download the new version from GitHub instead." }
        return nil
    }
    /// alone: nobody clicked. Then it says nothing when something goes wrong, and only goes on while nobody is there
    func install(alone: Bool = false) {
        guard let n = offer, !busy, Self.hindrance == nil else { return }
        if let r = ready, r.0 == n, Self.ours(r.1, n) { state = .installing(n); swap(r.1, n, alone); return }
        ready = nil
        state = .loading(n, 0); let fm = FileManager.default, zip = Self.desk + "/new.zip"
        try? fm.removeItem(atPath: Self.desk)
        do { try fm.createDirectory(atPath: Self.desk, withIntermediateDirectories: true) } catch { fail("There is no room for the download.", n, error.localizedDescription); return }
        var ask = URLRequest(url: Self.url("Liquid-Deck-\(n.version).zip", n.version))
        if alone { ask.allowsExpensiveNetworkAccess = false; ask.allowsConstrainedNetworkAccess = false }          // not over the phone
        let t = net.downloadTask(with: ask) { [weak self] f, r, e in
            var ok = false; let code = (r as? HTTPURLResponse)?.statusCode ?? 200
            if let f, code == 200 { ok = (try? fm.moveItem(atPath: f.path, toPath: zip)) != nil }        // the file is gone when this function ends
            let new = ok ? Self.unpack(zip, n) : nil
            DispatchQueue.main.async {
                guard let self else { return }; self.watch = nil
                guard ok else { self.fail("The download stopped. Try again.", n, e.map { "error \(($0 as NSError).code)" } ?? "answer \(code)", alone ? 3600 : nil); return }
                guard let new else { self.fail("The download is damaged or doesn’t come from Liquid Deck, so it was thrown away.", n, "not the expected app", alone ? 86400 : nil); return }
                if alone, !self.free() { log("update: \(n.version) waits until nobody is there"); self.ready = (n, new); self.state = .found(n); return }
                self.state = .installing(n); self.swap(new, n, alone)
            }
        }
        watch = t.progress.observe(\.fractionCompleted) { [weak self] p, _ in let v = p.fractionCompleted; DispatchQueue.main.async { if let self, case .loading = self.state { self.state = .loading(n, v) } } }
        t.resume()
    }
    /// again: nobody clicked, so it only tries once more after so many seconds
    private func fail(_ s: String, _ n: News, _ why: String, _ again: Double? = nil) {
        log("update: \(why)"); try? FileManager.default.removeItem(atPath: Self.desk); ready = nil
        if let again { pause = Date(timeIntervalSinceNow: again); state = .found(n) } else { state = .failed(s, n) }
    }
    /// three locks: the size and fingerprint from the signed note, the version inside, and the same certificate as this app
    private static func unpack(_ zip: String, _ n: News) -> String? {
        guard let d = try? Data(contentsOf: URL(fileURLWithPath: zip), options: .mappedIfSafe), d.count == n.size, SHA256.hash(data: d).map({ String(format: "%02x", $0) }).joined() == n.sha256 else { return nil }
        let out = desk + "/new", p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto"); p.arguments = ["-x", "-k", zip, out]
        do { try p.run() } catch { return nil }
        p.waitUntilExit(); try? FileManager.default.removeItem(atPath: zip)
        let app = out + "/Liquid Deck.app"
        return p.terminationStatus == 0 && ours(app, n) ? app : nil
    }
    private static func ours(_ app: String, _ n: News) -> Bool {
        guard NSDictionary(contentsOfFile: app + "/Contents/Info.plist")?["CFBundleShortVersionString"] as? String == n.version, let rule else { return false }
        var c: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: app) as CFURL, [], &c) == errSecSuccess, let c else { return false }
        let r = SecStaticCodeCheckValidity(c, SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate), rule)
        if r != errSecSuccess { log("update: signature \(r)") }
        return r == errSecSuccess
    }
    /// what macOS recognizes this app by. An app that fulfils it keeps the permissions
    private static var rule: SecRequirement? {
        var r: SecRequirement?
        if FAKE != nil { SecRequirementCreateWithString((ENV["NEO_RULE"] ?? "never") as CFString, [], &r); return r }
        var me: SecCode?, still: SecStaticCode?
        guard SecCodeCopySelf([], &me) == errSecSuccess, let me, SecCodeCopyStaticCode(me, [], &still) == errSecSuccess, let still else { return nil }
        SecCodeCopyDesignatedRequirement(still, [], &r); return r
    }
    /// this app can't replace itself while it runs: a second one of it, without a window, waits until it is gone
    private func swap(_ new: String, _ n: News, _ alone: Bool) {
        let p = Process(); p.executableURL = Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])
        p.arguments = ["--swap", Self.app, new, n.version, Self.mine, String(getpid())] + (alone ? ["quiet"] : [])
        p.standardInput = FileHandle.nullDevice; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { fail("The update could not be installed.", n, error.localizedDescription, alone ? 86400 : nil); return }
        Prefs.shared.did = alone ? .init(version: n.version, news: n.news) : nil
        log("update: \(Self.mine) makes room for \(n.version)"); restart()
    }

    // ---------- the second one, after the app has quit ----------
    static func swap(_ a: [String]) -> Int32 {
        guard a.count >= 5, let pid = pid_t(a[4]) else { return 1 }
        let quiet = a.dropFirst(5).first == "quiet", (app, new, version, mine) = (a[0], a[1], a[2], a[3]), fm = FileManager.default
        setsid()                                             // or it may end together with the app
        defer { logQ.sync {} }
        func wait(_ s: Double, _ done: () -> Bool) -> Bool { let end = Date().addingTimeInterval(s); while Date() < end { if done() { return true }; usleep(100_000) }; return done() }
        guard wait(60, { kill(pid, 0) != 0 }) else { log("update: the app did not quit, nothing was changed"); try? fm.removeItem(atPath: desk); return 1 }
        guard let kept = Backup.make(mine) else { log("update: the pages and settings could not be copied, so nothing was changed"); try? fm.removeItem(atPath: desk); launch(app, quiet); return 1 }
        fm.createFile(atPath: desk + "/waiting", contents: nil)
        guard exchange(new, app) else { log("update: the app could not be replaced, error \(errno)"); try? fm.removeItem(atPath: desk); launch(app, quiet); return 1 }
        launch(app, quiet)
        if wait(FAKE == nil ? 60 : 6, { fm.contents(atPath: desk + "/ok").map { String(decoding: $0, as: UTF8.self) } == version }) { try? fm.removeItem(atPath: desk); return 0 }
        stop(app)
        guard exchange(new, app) else { log("update: \(version) did not start and could not be taken back, error \(errno)"); return 1 }
        Backup.restore(kept, failed: version)
        try? fm.removeItem(atPath: desk); try? fm.createDirectory(atPath: desk, withIntermediateDirectories: true)
        fm.createFile(atPath: desk + "/undone", contents: Data(version.utf8))
        launch(app, quiet); return 2
    }
    /// both change places in one step, so there is never a moment without an app
    private static func exchange(_ a: String, _ b: String) -> Bool {
        if renamex_np(a, b, UInt32(RENAME_SWAP)) == 0 { return true }
        guard errno == EXDEV else { return false }           // the app is on another disk: first bring the new one there
        let near = (b as NSString).deletingLastPathComponent + "/.Liquid Deck \(getpid()).app", fm = FileManager.default
        do { try fm.copyItem(atPath: a, toPath: near) } catch { try? fm.removeItem(atPath: near); return false }
        guard renamex_np(near, b, UInt32(RENAME_SWAP)) == 0 else { try? fm.removeItem(atPath: near); return false }
        try? fm.removeItem(atPath: a); return (try? fm.moveItem(atPath: near, toPath: a)) != nil
    }
    /// quiet: it stays in the background and doesn't show its window
    private static func launch(_ app: String, _ quiet: Bool, again: Int = 5) {
        let p = Process()
        if FAKE != nil { p.executableURL = URL(fileURLWithPath: app + "/Contents/MacOS/LiquidDeck"); p.arguments = quiet ? ["--quiet"] : [] }
        else { p.executableURL = URL(fileURLWithPath: "/usr/bin/open"); p.arguments = quiet ? ["-g", app, "--args", "--quiet"] : [app] }
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; try? p.run()
        if FAKE == nil { p.waitUntilExit(); if p.terminationStatus != 0, again > 0 { sleep(1); launch(app, quiet, again: again - 1) } }         // macOS may still think the old one is there
    }
    /// whatever still runs out of this app
    private static func stop(_ app: String) {
        var l = [pid_t](repeating: 0, count: 8192); let n = proc_listallpids(&l, Int32(l.count * 4))
        for p in l.prefix(Int(max(0, n))) where p > 0 && p != getpid() {
            var b = [CChar](repeating: 0, count: 4096)
            if proc_pidpath(p, &b, UInt32(b.count)) > 0, String(cString: b).hasPrefix(app + "/") { kill(p, SIGKILL) }
        }
        usleep(500_000)
    }
}

/// copies of everything that is yours, made before an update. On a Mac's disk a copy takes no room until something changes
enum Backup {
    private static let dir = BASE + "/backups"
    /// logs, what can be made again, and what an old copy would break or nobody should find in one: Spotify renews its login each time, Cider's token is a login too, and claude/ belongs to Claude Code's settings
    private static let skip: Set = ["backups", "update", "report", "art", "claude", "spotify-token.json", "cider-token.json", "app.log", "app.log.old", "engine.log", "engine.log.old", ".DS_Store"]
    private static func items() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: BASE).filter { !skip.contains($0) } }
    static func make(_ version: String) -> String? {
        let fm = FileManager.default, to = dir + "/\(Int(Date().timeIntervalSince1970)) \(version)"
        do {
            try fm.createDirectory(atPath: to, withIntermediateDirectories: true)
            for f in try items() { try fm.copyItem(atPath: BASE + "/" + f, toPath: to + "/" + f); if !fm.contentsEqual(atPath: BASE + "/" + f, andPath: to + "/" + f) { throw CocoaError(.fileWriteUnknown) } }
            for old in try fm.contentsOfDirectory(atPath: dir).filter({ $0.first?.isNumber == true }).sorted().dropLast(2) { try? fm.removeItem(atPath: dir + "/" + old) }
            return to
        } catch { log("backup: error \((error as NSError).code)"); try? fm.removeItem(atPath: to); return nil }
    }
    /// what the failed version left is kept beside it, nothing is thrown away
    static func restore(_ from: String, failed: String) {
        let fm = FileManager.default, aside = dir + "/after \(failed)"
        try? fm.removeItem(atPath: aside)
        do {
            try fm.createDirectory(atPath: aside, withIntermediateDirectories: true)
            for f in try items() { try fm.moveItem(atPath: BASE + "/" + f, toPath: aside + "/" + f) }
            for f in try fm.contentsOfDirectory(atPath: from) { try fm.copyItem(atPath: from + "/" + f, toPath: BASE + "/" + f) }
        } catch {
            log("backup: could not be brought back, error \((error as NSError).code)")
            for f in (try? fm.contentsOfDirectory(atPath: aside)) ?? [] where !fm.fileExists(atPath: BASE + "/" + f) { try? fm.moveItem(atPath: aside + "/" + f, toPath: BASE + "/" + f) }
        }
    }
}

// ---------- what you see of it ----------
struct UpdateCard: View {
    @ObservedObject private var u = Updates.shared
    @ObservedObject private var p = Prefs.shared
    private let blue = Color(hex: "#64b5ff")
    var body: some View {
        Card("Version", "arrow.down.circle.fill") {
            if let v = u.undone { Dot("\(v) didn’t start", "#ff9f0a"); Note("Version \(Updates.mine) is back, with your pages and settings as they were before the update." + (p.did == nil ? "" : " It won’t be installed automatically again.")) }
            else if let d = p.did {
                Dot("Updated to \(d.version)" + (d.clicked == true ? "" : " while you were away"), "#30d158"); if !d.news.isEmpty { Note(d.news) }
                VStack(alignment: .leading, spacing: 3) {
                    Note("Liquid Deck is free. If you like it, you can support it.")
                    Button { Outside.open(CreditsCard.coffee) } label: { Label("Buy Me a Coffee…", systemImage: "cup.and.saucer.fill") }.foregroundStyle(blue).help("Opens Ko-fi in your browser. Liquid Deck stays free")
                }
            }
            if p.did != nil { big("OK", .white.opacity(0.16)) { u.told() } }
            if let n = u.offer {
                Dot("Version \(n.version)\(u.beta ? " (Beta)" : "") is available", "#30d158")
                Note(n.news)
                switch u.state {
                case .loading(_, let v): ProgressView(value: v).tint(Color(hex: "#0a84ff")).accessibilityLabel("Download"); Note("\(Int(Double(n.size) * v / 1e6)) of \(n.size / 1_000_000) MB").monospacedDigit()
                case .installing: HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Restarting…") }
                default:
                    if case .failed(let s, _) = u.state { Dot(s, "#ff9f0a") }
                    if let h = Updates.hindrance { Note(h) } else { Note("Liquid Deck restarts for this. Your pages and settings stay, and a copy of them is made first.") }
                    if let d = u.due { Note(d > Date() ? "Installs by itself from \(d.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "en_US")))), when nobody is there." : "Installs by itself as soon as nobody is there.") }
                    HStack(spacing: 8) {
                        big("Later", .white.opacity(0.16)) { u.later() }
                        if Updates.hindrance == nil { big("Update", Color(hex: "#0a84ff")) { u.install() } } else { big("Show on GitHub", Color(hex: "#0a84ff")) { Outside.open(URL(string: Updates.page)!) } }
                    }
                }
            } else {
                HStack {
                    Text("Version \(Updates.mine)"); Spacer(minLength: 6)
                    if u.state == .checking { ProgressView().controlSize(.small) } else { Button("Check Now") { u.check() }.foregroundStyle(blue) }
                }
                if u.state == .latest { Dot("This is the newest version", "#30d158") }
                if case .failed(let s, _) = u.state { Dot(s, "#ff9f0a") }
            }
            Picker("", selection: Binding(get: { p.betas }, set: { u.betas($0) })) { Text("Full Releases").tag(false); Text("Also Betas").tag(true) }.pickerStyle(.segmented).labelsHidden().disabled(u.busy).accessibilityLabel("Which versions")
            if p.betas { Note("Betas come earlier and may still have mistakes. When you switch back, you keep the version you have until the next full release.") }
            Switch("Check Automatically", p.updates == true) { p.updates = $0; if $0, u.offer == nil { u.check(quietly: true) } }
            Note("Asks GitHub once a day. Nothing about you or your Mac is sent" + (p.alone && p.updates == true && !Updates.ownBuild ? "." : ", and nothing is installed before you click Update."))
            if p.updates == true {
                if Updates.ownBuild { Note("You built this copy yourself, so it can’t install updates. The one from GitHub can.") }
                else {
                    Switch("Install Automatically", p.alone) { p.alone = $0 }
                    if p.alone { Note("Two days after a new version was found, when nobody has used the Mac or the Stream Deck for 5 minutes and the windows of Liquid Deck are closed. The Stream Deck is off for a few seconds.") }
                }
            }
        }
    }
    private func big(_ t: String, _ c: Color, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Text(t).font(.system(size: 13, weight: .medium)).frame(maxWidth: .infinity).frame(height: 30).background(c, in: .rect(cornerRadius: 9, style: .continuous)).contentShape(Rectangle()) }
    }
}
/// after an update: what is new, once, over the window
struct NewsView: View {
    @ObservedObject var s: Studio
    @ObservedObject private var p = Prefs.shared
    var body: some View {
        ZStack { if let d = p.did, Updates.tells, s.welcome == nil, s.desk == nil { sheet(d).transition(.opacity) } }.animation(.easeInOut(duration: 0.25), value: p.did == nil)
    }
    private func sheet(_ d: Prefs.Did) -> some View {
        ZStack {
            Color.black.opacity(0.55).contentShape(Rectangle()).onTapGesture {}          // nothing below takes clicks
            VStack(spacing: 18) {
                Image(nsImage: ENV["NEO_ICON"].flatMap(NSImage.init(contentsOfFile:)) ?? NSApp.applicationIconImage).resizable().frame(width: 84, height: 84).accessibilityHidden(true)
                VStack(spacing: 5) {
                    Text("What’s New in \(d.version)").font(.system(size: 24, weight: .bold))
                    if d.clicked != true { Text("Updated while you were away").font(.system(size: 14)).foregroundStyle(.white.opacity(0.7)) }
                }
                if !d.news.isEmpty {
                    ViewThatFits(in: .vertical) { news(d.news); ScrollView { news(d.news) } }.frame(maxHeight: 340)
                        .padding(16).background(.white.opacity(0.08), in: .rect(cornerRadius: 16, style: .continuous))
                }
                VStack(spacing: 5) {
                    Text("Liquid Deck is free. If you like it, you can support it.").foregroundStyle(.white.opacity(0.7))
                    Button { Outside.open(CreditsCard.coffee) } label: { Label("Buy Me a Coffee…", systemImage: "cup.and.saucer.fill").fontWeight(.medium).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(Color(hex: "#64b5ff")).help("Opens Ko-fi in your browser. Liquid Deck stays free")
                }
                Button { Updates.shared.told() } label: { Text("OK").font(.system(size: 13, weight: .medium)).frame(maxWidth: .infinity).frame(height: 32).background(Color(hex: "#0a84ff"), in: .rect(cornerRadius: 10, style: .continuous)).contentShape(Rectangle()) }
                    .buttonStyle(.plain).keyboardShortcut(.defaultAction)
            }
            .padding(28).frame(width: 480).fixedSize(horizontal: false, vertical: true)
            .background(.black.opacity(0.45), in: .rect(cornerRadius: 30, style: .continuous))
            .glassEffect(.regular.tint(.black.opacity(0.4)), in: .rect(cornerRadius: 30, style: .continuous))
        }.font(.system(size: 13)).accessibilityAddTraits(.isModal)
    }
    /// the first word that fits
    private static func icon(_ name: String) -> (String, String) {
        let l = [("theme", "paintpalette.fill", "#ff375f"), ("tutorial", "graduationcap.fill", "#0a84ff"), ("help", "questionmark.circle.fill", "#ff9f0a"), ("screensaver", "sparkles.tv.fill", "#bf5af2"), ("wallpaper", "photo.fill", "#30b0c7"), ("axolotl", "pawprint.fill", "#ff375f"),
                 ("music", "music.note", "#fa2d48"), ("dial", "dial.medium.fill", "#5e5ce6"), ("icon", "app.fill", "#ff9f0a"), ("button", "square.grid.2x2.fill", "#0a84ff"), ("fix", "wrench.and.screwdriver.fill", "#8e8e93")], n = name.lowercased()
        return l.first { n.contains($0.0) }.map { ($0.1, $0.2) } ?? ("sparkles", "#30d158")
    }
    private func news(_ t: String) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            ForEach(Array(t.split(separator: "\n").enumerated()), id: \.offset) { _, line in
                if let r = line.range(of: ": "), line.distance(from: line.startIndex, to: r.lowerBound) < 32 {          // "Title: what it does" gets a symbol
                    let name = String(line[..<r.lowerBound]), i = Self.icon(name)
                    HStack(alignment: .top, spacing: 13) {
                        Image(systemName: i.0).font(.system(size: 16, weight: .semibold)).frame(width: 36, height: 36).background(Color(hex: i.1).gradient, in: .rect(cornerRadius: 10, style: .continuous)).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) { Text(name).font(.system(size: 14, weight: .semibold)); Text(line[r.upperBound...]).foregroundStyle(.white.opacity(0.72)).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, alignment: .leading)
                    }.accessibilityElement(children: .combine)
                } else { Text(line).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }
            }
        }
    }
}
/// at the top of the window, only while there is something new
struct UpdateChip: View {
    @ObservedObject var s: Studio
    @ObservedObject private var u = Updates.shared
    @ObservedObject private var p = Prefs.shared
    var body: some View {
        if u.shown {
            Button { s.openSettings(.updates) } label: { Label("Update", systemImage: "arrow.down.circle.fill").fontWeight(.medium).padding(.horizontal, 14).frame(height: 30).contentShape(Capsule()) }
                .buttonStyle(.plain).glassEffect(.regular.tint(Color(hex: "#0a84ff").opacity(0.75)).interactive(), in: .capsule).help("Version \(u.offer?.version ?? "") is available")
        } else if let d = p.did, !Updates.tells {
            let ok = d.undone != true
            Button { s.openSettings(.updates) } label: { Label(ok ? "Updated" : "Update Undone", systemImage: ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill").fontWeight(.medium).padding(.horizontal, 14).frame(height: 30).contentShape(Capsule()) }
                .buttonStyle(.plain).glassEffect(.regular.tint(Color(hex: ok ? "#30d158" : "#ff9f0a").opacity(0.55)).interactive(), in: .capsule).help(ok ? "Version \(d.version) was installed" + (d.clicked == true ? "" : " while you were away") : "Version \(d.version) didn’t start")
        }
    }
}
/// asked once, at the second start: at the first one macOS already has enough questions
struct UpdateQuestion: View {
    let done: (Bool) -> Void
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "arrow.down.circle.fill").font(.system(size: 34, weight: .semibold)).foregroundStyle(Color(hex: "#0a84ff")).padding(.top, 6)
            Text("Check for updates automatically?").font(.system(size: 14, weight: .bold))
            Text("Liquid Deck asks GitHub once a day. Nothing about you is sent, and you decide when to install. You can change this in the settings.").font(.system(size: 12)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                button("Don’t Check", .white.opacity(0.16)) { done(false) }.keyboardShortcut(.cancelAction)
                button("Check", Color(hex: "#0a84ff")) { done(true) }.keyboardShortcut(.defaultAction)
            }.padding(.top, 2)
        }.foregroundStyle(.white).padding(18).frame(width: 270)
    }
    private func button(_ t: String, _ c: Color, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Text(t).font(.system(size: 13, weight: .medium)).frame(maxWidth: .infinity).frame(height: 30).background(c, in: .rect(cornerRadius: 9, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain)
    }
}
