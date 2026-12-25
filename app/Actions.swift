// What your own buttons can do.
import AppKit

/// the only way to open something outside Liquid Deck. A simulated deck never does: it would take the screen from whoever is working
enum Outside {
    @discardableResult static func open(_ u: URL) -> Bool { stopped(u) || NSWorkspace.shared.open(u) }
    static func show(_ l: [URL]) { if let f = l.first, !stopped(f) { NSWorkspace.shared.activateFileViewerSelecting(l) } }
    static func app(_ path: String, failed: @escaping (String) -> Void) {
        let u = URL(fileURLWithPath: path)
        if !stopped(u) { NSWorkspace.shared.openApplication(at: u, configuration: .init()) { _, e in if let e { DispatchQueue.main.async { failed(e.localizedDescription) } } } }
    }
    private static func stopped(_ u: URL) -> Bool { if FAKE != nil { print("WOULD open \(u.isFileURL ? u.lastPathComponent : u.host ?? u.scheme ?? "")") }; return FAKE != nil }
}

enum Actions {
    static let names: [(String, String)] = [("app", "Open an App"), ("shortcut", "Run a Shortcut"), ("web", "Open a Website"), ("hotkey", "Press a Hotkey"), ("text", "Type Text"),
                                            ("page", "Go to a Page"), ("media", "Control Media"), ("open", "Open a File or Folder"), ("sound", "Play a Sound"),
                                            ("request", "Send a Web Request"), ("window", "Move the Window"), ("saver", "Start the Screensaver")] + (Sidecar.works ? [("ipad", "Connect an iPad")] : []) + [("steps", "Several Steps")]
    static let media: [(String, String, Int)] = [("play", "Play or Pause", 16), ("next", "Next Track", 17), ("prev", "Previous Track", 18), ("mute", "Mute", 7), ("up", "Volume Up", 0), ("down", "Volume Down", 1), ("bright", "Screen Brighter", 2), ("dim", "Screen Darker", 3)]

    static var saver: () -> Void = {}
    static var front: () -> NSRunningApplication? = { NSWorkspace.shared.frontmostApplication }          // the app whose window is moved
    static func run(_ a: Act, page: @escaping (String) -> Void, shortcut: @escaping (String) -> Void, failed: @escaping (String) -> Void) {
        switch a.kind {
        case "app":
            guard !a.value.isEmpty, FileManager.default.fileExists(atPath: a.value) else { return failed("no app chosen, or it was moved") }
            if !Apps.shared.takeOver(a.value) { Outside.app(a.value, failed: failed) }
        case "shortcut": a.value.isEmpty ? failed("no shortcut chosen") : shortcut(a.value)
        case "web":
            guard let u = url(a.value) else { return failed("no valid address") }
            if !Outside.open(u) { failed("nothing can open this address") }
        case "hotkey": a.name.isEmpty ? failed("no hotkey recorded") : allowed(failed) { press(a.code, a.mods) }
        case "text": a.value.isEmpty ? failed("no text") : allowed(failed) { type(a.value); if a.code == 36 { press(36, 0) } }       // code 36: Return afterwards
        case "open":
            guard !a.value.isEmpty, FileManager.default.fileExists(atPath: a.value) else { return failed("no file chosen, or it was moved") }
            Outside.open(URL(fileURLWithPath: a.value))
        case "sound":
            if let p = playing, p.isPlaying { p.stop(); playing = nil; return }          // a second press stops it, like a soundboard
            guard !a.value.isEmpty, let s = NSSound(contentsOfFile: a.value, byReference: true) else { return failed("no sound chosen, or it was moved") }
            if FAKE != nil { print("WOULD play \((a.value as NSString).lastPathComponent)"); return }
            playing = s; s.play()
        case "request": request(a, failed)
        case "page": page(a.value)
        case "window": Screens.move(a.value, app: front(), failed: failed)
        case "saver":            // a moment later: starting it lets go of every key, also of the one this comes from
            if Prefs.shared.saver == nil { failed("no screensaver chosen") } else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: saver) }
        case "ipad": Sidecar.toggle(a.value, failed: failed)
        case "media": if let m = media.first(where: { $0.0 == a.value }) { allowed(failed) { mediaKey(m.2) } } else { failed("nothing chosen") }
        case "steps":
            func next(_ i: Int) {
                guard let s = a.steps, i < s.count else { return }
                let wait = s[i].kind == "wait" ? min(60, max(0, Double(s[i].value.replacingOccurrences(of: ",", with: ".")) ?? 1)) : 0.3
                if s[i].kind != "wait" { run(s[i], page: page, shortcut: shortcut, failed: failed) }
                DispatchQueue.main.asyncAfter(deadline: .now() + wait) { next(i + 1) }
            }
            next(0)
        default: break
        }
    }
    private static var playing: NSSound?
    /// in the background, nothing opens; only http and https
    private static func request(_ a: Act, _ failed: @escaping (String) -> Void) {
        guard let u = url(a.value), ["http", "https"].contains(u.scheme?.lowercased() ?? "") else { return failed("no valid address") }
        var r = URLRequest(url: u, timeoutInterval: 15)
        r.httpMethod = ["GET", "POST", "PUT", "DELETE"].contains(a.name) ? a.name : "GET"
        if let b = a.body, !b.isEmpty, r.httpMethod != "GET" {
            r.httpBody = Data(b.utf8)
            r.setValue(b.trimmingCharacters(in: .whitespaces).hasPrefix("{") ? "application/json" : "text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        }
        if FAKE != nil { print("WOULD send \(r.httpMethod!) to \(u.host ?? "")"); return }
        URLSession.shared.dataTask(with: r) { _, res, e in
            let code = (res as? HTTPURLResponse)?.statusCode ?? 0
            if e != nil || code >= 400 { DispatchQueue.main.async { failed(e?.localizedDescription ?? "the server answered \(code)") } }
        }.resume()
    }
    static func url(_ s: String) -> URL? {
        let t = s.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return nil }
        let u = URL(string: t.range(of: "^[a-zA-Z][a-zA-Z0-9+.-]*:", options: .regularExpression) != nil && !t.hasPrefix("localhost:") ? t : "https://" + t)
        return u?.isFileURL == true || u?.scheme?.lowercased() == "javascript" ? nil : u
    }
    private static func allowed(_ failed: (String) -> Void, _ go: () -> Void) {
        if FAKE != nil { print("WOULD press keys"); return }
        AXIsProcessTrusted() ? go() : failed("Accessibility is not allowed yet")
    }
    private static func press(_ code: Int, _ mods: UInt) {
        let f = NSEvent.ModifierFlags(rawValue: mods), src = CGEventSource(stateID: .privateState)
        var flags: CGEventFlags = []
        if f.contains(.command) { flags.insert(.maskCommand) }; if f.contains(.option) { flags.insert(.maskAlternate) }
        if f.contains(.control) { flags.insert(.maskControl) }; if f.contains(.shift) { flags.insert(.maskShift) }; if f.contains(.function) { flags.insert(.maskSecondaryFn) }
        for d in [true, false] { let e = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(code), keyDown: d); e?.flags = flags; e?.post(tap: .cghidEventTap) }
    }
    private static func type(_ s: String) {
        let src = CGEventSource(stateID: .privateState)
        // in small pieces: some apps drop longer ones. Never cut a character (an emoji) in half
        var part: [UniChar] = []
        func flush() {
            if part.isEmpty { return }
            for d in [true, false] { let e = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: d); e?.flags = []; e?.keyboardSetUnicodeString(stringLength: part.count, unicodeString: part); e?.post(tap: .cghidEventTap) }
            part = []
        }
        for c in s { let u = Array(String(c).utf16); if part.count + u.count > 16 { flush() }; part += u }
        flush()
    }
    private static func mediaKey(_ k: Int) {
        for d in [true, false] {
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: d ? 0xa00 : 0xb00), timestamp: 0, windowNumber: 0, context: nil,
                               subtype: 8, data1: k << 16 | (d ? 0xa : 0xb) << 8, data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
    static func hotkeyName(_ e: NSEvent) -> String {
        let f = e.modifierFlags, special: [UInt16: String] = [36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 117: "⌦", 123: "←", 124: "→", 125: "↓", 126: "↑", 115: "Home", 119: "End", 116: "Page Up", 121: "Page Down",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12"]
        return (f.contains(.control) ? "⌃" : "") + (f.contains(.option) ? "⌥" : "") + (f.contains(.shift) ? "⇧" : "") + (f.contains(.command) ? "⌘" : "")
            + (special[e.keyCode] ?? (e.charactersIgnoringModifiers ?? "").uppercased())
    }
    static func shortcuts(_ done: @escaping ([String]) -> Void) {
        DispatchQueue.global().async {
            let p = Process(), o = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts"); p.arguments = ["list"]; p.standardOutput = o; p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return }
            let d = o.fileHandleForReading.readDataToEndOfFile()
            let l = String(decoding: d, as: UTF8.self).split(separator: "\n").map(String.init).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            DispatchQueue.main.async { done(l) }
        }
    }
}
