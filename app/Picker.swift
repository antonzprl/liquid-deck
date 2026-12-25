// The small panel at an empty key: search, suggestions, your apps and every kind of button. One click fills the key.
import SwiftUI

/// the apps of this Mac. Never written down anywhere: which ones somebody has is private
final class AppList: ObservableObject {
    static let shared = AppList()
    struct One: Identifiable, Equatable { let id, name: String }          // id: the path
    @Published private(set) var all: [One] = []
    @Published private(set) var open: [One] = []                          // running right now, those come first
    private var reading = false
    func load() {
        guard !reading else { return }; reading = true
        // a simulated deck knows only a few apps every Mac has, or its pictures would depend on the Mac
        let few = FAKE == nil ? nil : ["Calendar", "Mail", "Messages", "Music", "Notes", "Reminders"]
        let running = Set(FAKE != nil ? [] : NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0 != .current }.compactMap { $0.bundleURL?.resolvingSymlinksInPath().path })
        DispatchQueue.global(qos: .userInitiated).async {
            let fm = FileManager.default; var l: [One] = [], seen = Set<String>()
            func add(_ p: String) {
                let real = URL(fileURLWithPath: p).resolvingSymlinksInPath().path
                guard p.hasSuffix(".app"), seen.insert(real).inserted, fm.fileExists(atPath: real) else { return }
                l.append(One(id: p, name: fm.displayName(atPath: p).replacingOccurrences(of: ".app", with: "")))
            }
            if let few { few.forEach { add("/System/Applications/\($0).app") } }
            else {
                for d in ["/Applications", NSHomeDirectory() + "/Applications", "/System/Applications"] {
                    for n in (try? fm.contentsOfDirectory(atPath: d)) ?? [] where !n.hasPrefix(".") {
                        if n.hasSuffix(".app") { add(d + "/" + n) }
                        else { for m in (try? fm.contentsOfDirectory(atPath: d + "/" + n)) ?? [] where m.hasSuffix(".app") { add(d + "/" + n + "/" + m) } }          // one folder deep: Utilities, Setapp
                    }
                }
            }
            l.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            let o = l.filter { running.contains(URL(fileURLWithPath: $0.id).resolvingSymlinksInPath().path) }
            DispatchQueue.main.async { self.reading = false; if self.all != l { self.all = l }; if self.open != o { self.open = o } }
        }
    }
    private static var known: [String: (Bool, Date)] = [:]
    /// is this app on the Mac? The library asks with every move of the mouse while you drag, macOS is asked every 10 seconds. Main thread only
    static func has(_ id: String) -> Bool {
        guard FAKE == nil else { return false }
        if let x = known[id], -x.1.timeIntervalSinceNow < 10 { return x.0 }
        let v = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) != nil; known[id] = (v, Date()); return v
    }
}

extension Studio {
    /// kinds worth a try that this page doesn't have yet. What needs an app only if the app is there
    /// library: without the general ones, which are listed right below there
    func suggested(_ n: Int, library: Bool = false) -> [Kind] {
        let claude = AppList.has(Apps.claude), spotify = AppList.has("com.spotify.client")
        let l = ["app", "vol"] + (claude ? ["anywhere"] : []) + (spotify ? ["spotify"] : ["play"]) + ["focus", "web"] + (claude ? ["claudeapp"] : []) + ["keys", "short", "skip", "folder"]
        return Array(l.compactMap { Kind.all[$0] }.filter { k in library && Kind.list[0].1.contains { $0.id == k.id } ? false : k.many ? !["play", "skip", "folder"].contains(k.id) || !page.has(k.id) : !page.has(k.id) }.prefix(n))
    }
    /// the kinds you added last, without those that are suggested anyway and the general ones, which are always near
    func recent(_ n: Int, without l: [Kind] = []) -> [Kind] {
        let mine = Dictionary(Kind.plugins(plugins).map { ($0.id, $0) }) { a, _ in a }, no = Set(l.map(\.id))
        return Array(Prefs.shared.recent.compactMap { Kind.all[$0] ?? mine[$0] }.filter { k in k.id != "plugin" && !no.contains(k.id) && !Kind.list[0].1.contains { $0.id == k.id } }.prefix(n))
    }
    func found(_ q: String) -> [(String, [Kind])] {
        let w = q.split(separator: " ")
        // the ones whose name fits come first
        func first(_ l: [Kind]) -> [Kind] { q.isEmpty ? l : l.filter { $0.name.localizedStandardContains(q) } + l.filter { !$0.name.localizedStandardContains(q) } }
        let l = (Kind.list + [("Plugins", Kind.plugins(plugins))]).map { g in (g.0, g.1.filter { k in let t = "\(k.name) \(k.detail) \(Kind.words[k.id] ?? "")"; return w.allSatisfy { t.localizedStandardContains($0) } }) }.map { ($0.0, first($0.1)) }.filter { !$0.1.isEmpty }
        func own(_ g: (String, [Kind])) -> Bool { g.1.count == 1 && g.1[0].id == "blank" }
        return l.filter { !own($0) } + l.filter(own)          // Your Own can do nearly everything: alone it comes last
    }
}

struct KeyPicker: View {
    @ObservedObject var s: Studio
    let slot: Int
    @ObservedObject private var apps = AppList.shared
    @State private var q = ""
    @State private var every = false                      // all apps
    @FocusState private var focus: Bool
    private let grid = Array(repeating: GridItem(.flexible(), spacing: 3, alignment: .top), count: 5)
    private var words: String { q.trimmingCharacters(in: .whitespaces) }
    private var address: String? { words.contains(".") && !words.contains(" ") && !words.hasSuffix(".") && Actions.url(words)?.host?.contains(".") == true ? words : nil }
    /// those that begin with it come first: Maps before Google Maps
    private var hits: [AppList.One] {
        let l = apps.all.filter { $0.name.localizedStandardContains(words) }, front = l.filter { $0.name.range(of: words, options: [.caseInsensitive, .diacriticInsensitive, .anchored]) != nil }
        return front + l.filter { !front.contains($0) }
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.55))
                TextField("Search Buttons and Apps", text: $q).textFieldStyle(.plain).focused($focus).onSubmit(first)
                if !q.isEmpty { Button { q = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.5)) }.buttonStyle(.plain).accessibilityLabel("Clear search") }
            }.padding(.horizontal, 12).frame(height: 32).background(.white.opacity(0.1), in: .capsule).padding(12)
            ScrollView {
                VStack(spacing: 16) { if words.isEmpty { usual } else { search } }.padding(.horizontal, 12).padding(.bottom, 14)
            }.scrollIndicators(.never)
        }
        .frame(width: 366, height: 432).font(.system(size: 13)).foregroundStyle(.white).environment(\.colorScheme, .dark).environment(\.look, s.store.layout.look(s.page, nil))
        .onAppear { apps.load(); focus = true }
        .onDisappear { DispatchQueue.main.async { s.still() } }          // macOS would put the cursor into the search of the window, and Delete would go there
    }
    @ViewBuilder private var usual: some View {
        if let k = Clip.key, s.canPaste, s.fits(Kind.of(k), slot) {
            Button { s.fill(slot, k) } label: {
                HStack(spacing: 10) { Image(systemName: "doc.on.clipboard").fontWeight(.semibold); Text("Paste “\(k.label?.isEmpty == false ? k.label! : k.press?.name.isEmpty == false ? k.press!.name : Kind.of(k).name)”").fontWeight(.medium).lineLimit(1); Spacer(minLength: 0) }
                    .padding(.horizontal, 12).frame(height: 34).background(.white.opacity(0.1), in: .rect(cornerRadius: 11, style: .continuous)).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        let sug = s.suggested(5, library: true), rec = s.recent(5, without: sug)
        if !sug.isEmpty { group("Suggested") { ForEach(sug) { kind($0) } } }
        if !rec.isEmpty { group("Recent") { ForEach(rec) { kind($0) } } }
        if !apps.all.isEmpty {
            let l = apps.open + apps.all.filter { !apps.open.contains($0) }
            VStack(spacing: 9) {
                HStack { Text("Your Apps").title(); if l.count > 10 { Button(every ? "Show Less" : "Show All") { every.toggle() }.buttonStyle(.plain).foregroundStyle(Color(hex: "#64b5ff")).fontWeight(.medium) } }
                LazyVGrid(columns: grid, spacing: 10) { ForEach(every ? l : Array(l.prefix(10))) { app($0) } }
            }
        }
        ForEach(s.found(""), id: \.0) { g in group(g.0) { ForEach(g.1) { kind($0) } } }
    }
    @ViewBuilder private var search: some View {
        let kinds = s.found(words).flatMap(\.1), l = hits
        if let a = address {
            Button { s.fill(slot, site(a)) } label: {
                HStack(spacing: 10) { Image(systemName: "globe").fontWeight(.semibold); Text("Open “\(a)”").fontWeight(.medium).lineLimit(1); Spacer(minLength: 0); Text("Website").foregroundStyle(.white.opacity(0.6)) }
                    .padding(.horizontal, 12).frame(height: 34).background(.white.opacity(0.1), in: .rect(cornerRadius: 11, style: .continuous)).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        let top = address != nil ? nil : l.first?.id ?? kinds.first { s.fits($0, slot) }?.id          // what Return takes
        if !l.isEmpty { group("Apps") { ForEach(l.prefix(40)) { app($0, top) } } }
        if !kinds.isEmpty { group("Buttons") { ForEach(kinds) { kind($0, top) } } }
        if l.isEmpty && kinds.isEmpty && address == nil { Text("Nothing called “\(words)”.").foregroundStyle(.white.opacity(0.6)).padding(.top, 30) }
    }
    private func group<V: View>(_ name: String, @ViewBuilder _ v: () -> V) -> some View { VStack(spacing: 9) { Text(name).title(); LazyVGrid(columns: grid, spacing: 10, content: v) } }
    private func kind(_ k: Kind, _ top: String? = nil) -> some View {
        let ok = s.fits(k, slot)
        return PickTile(name: k.name, on: ok, top: k.id == top) { Chip(key: k.opts != nil ? Key(kind: "plugin", icon: k.icon) : Key(kind: k.id), size: 46) } tap: { s.fill(slot, k.make()) }
            .help(ok ? k.detail : k.tall && !s.page.has(k.id) ? "Needs two free keys, one above the other" : "Already on this page")
    }
    private func app(_ a: AppList.One, _ top: String? = nil) -> some View {
        PickTile(name: a.name, on: true, top: a.id == top) { Image(nsImage: NSWorkspace.shared.icon(forFile: URL(fileURLWithPath: a.id).resolvingSymlinksInPath().path)).resizable().interpolation(.high).frame(width: 56, height: 56).frame(width: 46, height: 46) } tap: { s.fill(slot, Kind.app(a.name, a.id)) }
    }
    private func site(_ a: String) -> Key { Key(kind: "web", label: String((Actions.url(a)?.host ?? a).replacingOccurrences(of: "www.", with: "").prefix(24)), press: Act(kind: "web", value: a)) }
    /// Return takes what is on top
    private func first() {
        if words.isEmpty { return }
        if let a = address { s.fill(slot, site(a)) }
        else if let a = hits.first { s.fill(slot, Kind.app(a.name, a.id)) }
        else if let k = s.found(words).flatMap(\.1).first(where: { s.fits($0, slot) }) { s.fill(slot, k.make()) }
    }
}
private struct PickTile<V: View>: View {
    let name: String, on: Bool
    var top = false                                       // Return takes this one
    @ViewBuilder let face: V
    let tap: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: tap) {
            VStack(spacing: 4) {
                face.scaleEffect(over && on ? 1.07 : 1).animation(.pop, value: over)
                Text(name).font(.system(size: 10.5)).multilineTextAlignment(.center).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity).padding(.vertical, top ? 5 : 0).background { if top { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.14)) } }.contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!on).opacity(on ? 1 : 0.36).onHover { over = $0 }.accessibilityLabel(name)
    }
}
