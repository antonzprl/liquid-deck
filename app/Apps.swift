// Buttons that open an app look like the app: its real icon is the whole key, as on a home screen, in the same outline as the glass.
// A dot below it says that the app is open, as in the Dock, and a small badge that another device hands it over (Handoff).
import AppKit
import SwiftUI

final class Apps {
    static let shared = Apps()
    var onChange: () -> Void = {}
    private struct Known { let id: String, date: Date?, image: CGImage, file: String }
    private struct Wanted: Hashable { let path: String; var look: AppLook? }          // look: nil = as this Mac shows it
    private var known: [Wanted: Known] = [:], missing = Set<String>()
    private var refused = Set<Wanted>()                       // looks macOS didn't draw: asked again with the next check, not with every picture
    private var tints: [Wanted] = []                          // the newest last: choosing a color makes a new one with every move
    /// the looks are drawn anew after every start, so no colors of long ago pile up
    private init() { try? FileManager.default.removeItem(atPath: Apps.looks) }
    private static let looks = BASE + "/icons/looks"

    // ---------- which app a key shows ----------
    static let claude = "com.anthropic.claudefordesktop"
    /// the app a button opens, whatever it looks like
    static func opens(_ k: Key) -> String? {
        if k.kind == "claudeapp", k.press == nil { return shared.claudePath }
        guard let a = k.press, a.kind == "app", !a.value.isEmpty, Kind.of(k).engine == "custom" else { return nil }
        return a.value
    }
    /// the app whose icon is the key; nil = something on glass: a symbol, your own picture, the small icon or only the name
    static func path(_ k: Key) -> String? {
        guard k.original != false, k.labelAt != "middle" || (k.label ?? "").isEmpty, let a = opens(k) else { return nil }
        guard k.icon.map(made) ?? ["app", "claudeapp"].contains(k.kind) else { return nil }
        return shared.look(a) == nil ? nil : a
    }
    /// what such a key shows. glass: it lies on live glass (Clear), otherwise it is the key. file: the same for the engine
    struct Face { let image: CGImage, file: String, glass: Bool }
    static func face(_ k: Key) -> Face? { path(k).flatMap { shared.face($0, k.appLook) } }
    func face(_ path: String, _ l: AppLook?) -> Face? {
        if let l, l.worn != .normal, let f = look(path, l) { return Face(image: f.image, file: f.file, glass: l.worn == .clear) }
        return look(path).map { Face(image: $0.image, file: $0.file, glass: false) }
    }
    /// a picture we made of an app's icon, not one you chose
    static func made(_ icon: String) -> Bool { icon.hasPrefix(BASE + "/icons/") }
    /// for "Symbol on Glass"
    static func symbol(_ path: String) -> String {
        ["com.apple.Safari": "safari", "com.apple.iCal": "calendar", "com.apple.mail": "envelope.fill", "com.apple.Notes": "note.text", "com.apple.reminders": "checklist", "com.apple.MobileSMS": "message.fill",
         "com.apple.Music": "music.note", "com.apple.Photos": "photo.fill", "com.apple.finder": "folder.fill", "com.apple.systempreferences": "gearshape.fill", "com.apple.Terminal": "terminal.fill", claude: "claude"][shared.look(path)?.id ?? ""] ?? "app.fill"
    }

    // ---------- icons ----------
    /// share of the picture that is the icon; around it Apple leaves room for shadows. Measured: 824 of 1024, its corners are GlassLook().round
    static let body: CGFloat = 824.0 / 1024
    func image(_ path: String) -> CGImage? { look(path)?.image }
    /// the same as a file, for the engine
    func file(_ path: String) -> String? { look(path)?.file }
    func id(_ path: String) -> String? { look(path)?.id }
    private static func date(_ path: String) -> Date? { (try? FileManager.default.attributesOfItem(atPath: path + "/Contents/Info.plist"))?[.modificationDate] as? Date }
    /// l: one of the looks of the home screen, nil also if macOS can't draw it
    private func look(_ path: String, _ l: AppLook) -> Known? {
        var l = l; if l.worn != .tinted { l = AppLook(style: l.style) } else { l.tint = l.color; l.bright = l.bright == true }          // the same picture is the same key
        let w = Wanted(path: path, look: l)
        if let k = known[w] { return k }
        guard !refused.contains(w), let k = look(path) else { return nil }
        guard let im = Looks.draw(URL(fileURLWithPath: path).resolvingSymlinksInPath().path, l, 512) else { refused.insert(w); return nil }
        let file = Apps.looks + "/" + ([(k.file as NSString).lastPathComponent.replacingOccurrences(of: ".png", with: ""), l.style] + (l.tint.map { [String($0.dropFirst()), l.bright == true ? "bright" : "dark"] } ?? [])).joined(separator: "-") + ".png"
        Glass.save(Glass.scaled(im, 282, 282), file)
        if l.worn == .tinted {
            tints.append(w)
            if tints.count > 40 { let o = tints.removeFirst(); if let f = known.removeValue(forKey: o)?.file { try? FileManager.default.removeItem(atPath: f) } }
        }
        let n = Known(id: k.id, date: k.date, image: im, file: file)
        known[w] = n; return n
    }
    private func look(_ path: String) -> Known? {
        let w = Wanted(path: path)
        if let k = known[w] { return k }
        if missing.contains(path) { return nil }
        let real = URL(fileURLWithPath: path).resolvingSymlinksInPath().path             // Safari is a link: macOS would draw an arrow on its icon
        guard FileManager.default.fileExists(atPath: real) else { missing.insert(path); return nil }
        let n = 512, g = Glass.context(n, n)
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: false)
        NSWorkspace.shared.icon(forFile: real).draw(in: NSRect(x: 0, y: 0, width: n, height: n))
        NSGraphicsContext.restoreGraphicsState()
        guard let im = g.makeImage() else { return nil }
        let file = BASE + "/icons/" + (path as NSString).lastPathComponent.replacingOccurrences(of: ".app", with: "") + ".png"
        Glass.save(Glass.scaled(im, 282, 282), file)
        let k = Known(id: Bundle(path: real)?.bundleIdentifier ?? "", date: Apps.date(real), image: im, file: file)
        known[w] = k
        return k
    }
    /// updated, moved and newly installed apps, and a new icon style in System Settings
    func recheck(all: Bool = false) {
        missing = []; claudeAt = nil
        let old = known.filter { all || $0.value.date != Apps.date(URL(fileURLWithPath: $0.key.path).resolvingSymlinksInPath().path) }
        for p in old.keys { known[p] = nil }
        tints.removeAll { known[$0] == nil }; refused = []
        if !old.isEmpty { onChange() }
    }
    private var claudeAt: String??
    private var claudePath: String? {
        if let c = claudeAt { return c }
        let p = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Apps.claude)?.path
        claudeAt = .some(p); return p
    }

    // ---------- open apps ----------
    private var open = Set<String>()
    func isOpen(_ path: String) -> Bool { look(path).map { open.contains($0.id) } ?? false }
    /// a simulated deck knows only the apps a test names, or its pictures would depend on the Mac
    func test(open id: String, _ on: Bool) { if on { open.insert(id) } else { open.remove(id) }; onChange() }
    func start() {
        guard FAKE == nil else { return }
        let c = NSWorkspace.shared.notificationCenter
        func count() { let n = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)); if n != open { open = n; onChange() } }
        for n in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] { c.addObserver(forName: n, object: nil, queue: .main) { _ in count() } }
        DistributedNotificationCenter.default().addObserver(forName: .init("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main) { [weak self] _ in DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self?.recheck(all: true) } }
        count()
    }

    // ---------- Handoff ----------
    // Only the Dock may ask macOS what another device hands over. But it shows that as an item of its own, which apps
    // with the Accessibility permission can read and press. Without the permission there is simply no badge.
    struct Handed { let id: String, symbol: String, item: AXUIElement? }
    private(set) var handed: Handed?
    private let dock = DispatchQueue(label: "dock", qos: .utility)
    private var asking = false
    /// the badge for a key: the kind of device
    func badge(_ path: String) -> String? { handed.flatMap { h in id(path) == h.id ? h.symbol : nil } }
    func test(handed id: String?, _ symbol: String) { handed = id.map { Handed(id: $0, symbol: symbol, item: nil) }; onChange() }
    /// goes on where the other device is; false = nothing to take over, just open the app
    func takeOver(_ path: String) -> Bool {
        guard let h = handed, id(path) == h.id else { return false }
        if FAKE != nil { print("WOULD take over \((path as NSString).lastPathComponent)"); return true }
        return h.item.map { AXUIElementPerformAction($0, kAXPressAction as CFString) == .success } ?? false
    }
    /// looks at the Dock. paths: the apps on the page, only those matter
    func ask(_ paths: [String]) {
        guard FAKE == nil, !asking else { return }
        guard !paths.isEmpty, AXIsProcessTrusted(), let d = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { if handed != nil { handed = nil; onChange() }; return }
        let names = paths.compactMap { p in id(p).map { ($0, FileManager.default.displayName(atPath: p).replacingOccurrences(of: ".app", with: "")) } }, pid = d.processIdentifier
        asking = true
        dock.async {
            let n = Apps.find(pid, names)
            DispatchQueue.main.async { [self] in
                asking = false
                if n?.id == handed?.id, n?.symbol == handed?.symbol { if n != nil { handed = n }; return }
                handed = n; onChange()
                log(n.map { "handoff: from \($0.symbol)" } ?? "handoff: gone")      // not which app: the log can end up in a public report
            }
        }
    }
    private static func find(_ pid: pid_t, _ names: [(String, String)]) -> Handed? {
        func get(_ e: AXUIElement, _ k: String) -> AnyObject? { var v: AnyObject?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        for list in get(app, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
            for i in get(list, kAXChildrenAttribute) as? [AXUIElement] ?? [] where get(i, kAXSubroleAttribute) as? String == "AXHandoffDockItem" {
                let title = get(i, kAXTitleAttribute) as? String ?? "", url = get(i, kAXURLAttribute) as? URL
                guard let id = url.flatMap({ Bundle(url: $0)?.bundleIdentifier }) ?? names.first(where: { title.localizedCaseInsensitiveContains($0.1) })?.0, names.contains(where: { $0.0 == id }) else { continue }
                AXUIElementSetMessagingTimeout(i, 1)
                let t = title.lowercased()
                return Handed(id: id, symbol: t.contains("iphone") ? "iphone" : t.contains("ipad") ? "ipad" : t.contains("mac") ? "laptopcomputer" : t.contains("watch") ? "applewatch" : "laptopcomputer.and.iphone", item: i)
            }
        }
        return nil
    }
    private var badges: [String: CGImage] = [:]
    /// a small round badge with the device, like the one on the Spotify button
    func badge(drawn symbol: String) -> CGImage? {
        if let b = badges[symbol] { return b }
        let n = 128, g = Glass.context(n, n), r = CGRect(x: 0, y: 0, width: n, height: n).insetBy(dx: 5, dy: 5)
        g.setFillColor(CGColor(gray: 0.16, alpha: 0.94)); g.fillEllipse(in: r)
        g.setStrokeColor(CGColor(gray: 1, alpha: 0.45)); g.setLineWidth(4); g.strokeEllipse(in: r)
        if let s = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 58, weight: .semibold).applying(.init(hierarchicalColor: .white))) {
            let k = min(1, 78 / max(s.size.width, s.size.height)), w = s.size.width * k, h = s.size.height * k
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: false)
            s.draw(in: NSRect(x: (Double(n) - w) / 2, y: (Double(n) - h) / 2, width: w, height: h)); NSGraphicsContext.restoreGraphicsState()
        }
        badges[symbol] = g.makeImage(); return badges[symbol]
    }
}

/// an icon in the window, on live glass if it has some. size: its visible side, like the side of the glass
struct IconFace: View {
    let image: CGImage?, glass: Bool, size: CGFloat
    var look = GlassLook()
    var body: some View {
        ZStack {
            if glass { if GlassLayer.works { Sample(look: { var g = look; g.size = 1; return g }(), size: size) } else { Color.clear.frame(width: size, height: size).liquid(.rect(cornerRadius: size * 0.26, style: .continuous)) } }
            if let image { Image(decorative: image, scale: 1).resizable().interpolation(.high).frame(width: size / Apps.body, height: size / Apps.body) }
        }.frame(width: size, height: size)
    }
}
/// the outline of Apple's icons and of our glass: continuous corners; a radius of half the side is a circle or a capsule
func outline(_ r: CGRect, _ radius: CGFloat) -> CGPath {
    let half = min(r.width, r.height) / 2, c = max(0, min(radius, half))
    return Path(roundedRect: r, cornerRadius: c, style: c > half - 0.5 ? .circular : .continuous).cgPath
}
