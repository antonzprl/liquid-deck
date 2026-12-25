// Buttons for people with more than one display: move the window you are working in to another one, and use an iPad as a display.
import AppKit

/// moves the window in front. Needs the Accessibility permission, like hotkeys
enum Screens {
    struct Place { let id, name: String, frame: CGRect, room: CGRect }          // room: without menu bar and Dock. Both count from the top left, like windows do
    static func all() -> [Place] {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        func turn(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: top - r.maxY, width: r.width, height: r.height) }
        return NSScreen.screens.map { s in
            let n = (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
            let id = CGDisplayCreateUUIDFromDisplayID(n).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String } ?? "\(n)"
            return Place(id: id, name: s.localizedName, frame: turn(s.frame), room: turn(s.visibleFrame))
        }
    }
    /// The next one from left to right, or the one that was chosen. nil: there is none, or the window is there already
    static func goal(_ w: CGRect, _ l: [Place], _ want: String) -> (from: Place, to: Place)? {
        let l = l.sorted { ($0.frame.minX, $0.frame.minY) < ($1.frame.minX, $1.frame.minY) }
        func shared(_ p: Place) -> CGFloat { let r = p.frame.intersection(w); return r.isNull ? 0 : r.width * r.height }
        guard l.count > 1, let i = l.indices.max(by: { shared(l[$0]) < shared(l[$1]) }) else { return nil }
        let to = want.isEmpty || want == "next" ? l[(i + 1) % l.count] : want == "prev" ? l[(i + l.count - 1) % l.count] : l.first { $0.id == want }
        return to.flatMap { $0.id == l[i].id ? nil : (l[i], $0) }
    }
    /// The same place on the other display. A window keeps its size if it fits; one that filled its display fills the new one, also half of it
    static func fit(_ w: CGRect, _ a: CGRect, _ b: CGRect) -> CGRect {
        func side(_ at: CGFloat, _ long: CGFloat, _ a0: CGFloat, _ a: CGFloat, _ b0: CGFloat, _ b: CGFloat, _ full: Bool) -> (CGFloat, CGFloat) {
            let n = full ? long / a * b : min(long, b), free = a - long, part = free > 1 ? max(0, min(1, (at - a0) / free)) : 0
            return ((b0 + part * (b - n)).rounded(), n.rounded())
        }
        let near: CGFloat = 24, left = abs(w.minX - a.minX) < near, right = abs(w.maxX - a.maxX) < near, up = abs(w.minY - a.minY) < near, down = abs(w.maxY - a.maxY) < near
        let tiled = up && down && (left || right)
        let x = side(w.minX, w.width, a.minX, a.width, b.minX, b.width, left && right || tiled), y = side(w.minY, w.height, a.minY, a.height, b.minY, b.height, up && down)
        return CGRect(x: x.0, y: y.0, width: x.1, height: y.1)
    }

    static func move(_ want: String, app: NSRunningApplication?, failed: @escaping (String) -> Void) {
        if FAKE != nil { print("WOULD move the window to \(want.isEmpty ? "next" : want)"); return }
        guard AXIsProcessTrusted() else { return failed("Accessibility is not allowed yet") }
        guard let app else { return failed("no app in front") }
        let l = all()
        // our own window: macOS would move it on the thread that asks, and a window may only be touched on this one
        if app.processIdentifier == getpid() { if let why = ours(l, want) { failed(why) }; return }
        line.async {          // an app that hangs answers late: nobody waits for it. One after the other: leaving full screen takes seconds
            let why = shift(app.processIdentifier, l, want)
            if let why { DispatchQueue.main.async { failed(why) } }
        }
    }
    private static let line = DispatchQueue(label: "windows", qos: .userInitiated)
    private static func ours(_ l: [Place], _ want: String) -> String? {
        guard let w = NSApp.keyWindow ?? NSApp.mainWindow else { return "the app in front has no window" }
        guard l.count > 1 else { return "there is only one display" }
        if w.styleMask.contains(.fullScreen) { return "this window cannot be moved" }
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        func turn(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: top - r.maxY, width: r.width, height: r.height) }
        guard let g = goal(turn(w.frame), l, want) else { return l.contains { $0.id == want } ? nil : "that display is not connected" }
        w.setFrame(turn(fit(turn(w.frame), g.from.room, g.to.room)), display: true); return nil
    }
    private static func shift(_ pid: pid_t, _ l: [Place], _ want: String) -> String? {
        let a = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(a, 1.5)
        func get(_ e: AXUIElement, _ k: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil }
        guard let f = get(a, kAXFocusedWindowAttribute) ?? get(a, kAXMainWindowAttribute), CFGetTypeID(f) == AXUIElementGetTypeID() else { return "the app in front has no window" }
        let w = f as! AXUIElement; AXUIElementSetMessagingTimeout(w, 1.5)
        func frame() -> CGRect? {
            guard let p = get(w, kAXPositionAttribute), let s = get(w, kAXSizeAttribute), CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
            var o = CGPoint.zero, z = CGSize.zero; AXValueGetValue(p as! AXValue, .cgPoint, &o); AXValueGetValue(s as! AXValue, .cgSize, &z); return CGRect(origin: o, size: z)
        }
        func put(_ p: CGPoint) -> Bool { var p = p; return AXValueCreate(.cgPoint, &p).map { AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, $0) == .success } ?? false }
        func size(_ s: CGSize) { var s = s; if let v = AXValueCreate(.cgSize, &s) { AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, v) } }
        guard l.count > 1 else { return "there is only one display" }
        let full = get(w, "AXFullScreen") as? Bool == true, before = frame()
        guard let before, let g = goal(before, l, want) else { return l.contains { $0.id == want } ? nil : "that display is not connected" }       // already there: nothing to do
        if full {          // it leaves its own Space first, and gets one on the other display
            AXUIElementSetAttributeValue(w, "AXFullScreen" as CFString, kCFBooleanFalse)
            for _ in 0..<20 { usleep(100_000); if get(w, "AXFullScreen") as? Bool == false { break } }; usleep(500_000)
        }
        guard let now = frame() else { return "the window does not say where it is" }
        let r = fit(now, g.from.room, g.to.room)
        // Smaller first, then over, then the right size: macOS keeps a window as big as the display it is on allows
        if r.width < now.width || r.height < now.height { size(r.size) }
        guard put(r.origin) else { return "this window cannot be moved" }
        size(r.size); _ = put(r.origin)
        if full { usleep(300_000); AXUIElementSetAttributeValue(w, "AXFullScreen" as CFString, kCFBooleanTrue); usleep(1_000_000) }        // the next one waits until that is over
        return nil
    }
}

/// An iPad as a display (Sidecar). Apple has no official way to begin that, only the one its own menu uses. It may be gone in any new macOS:
/// everything is looked up first, and without it the button is not offered
enum Sidecar {
    private static let manager: NSObject? = {
        guard FAKE == nil, dlopen("/System/Library/PrivateFrameworks/SidecarCore.framework/SidecarCore", RTLD_NOW) != nil, let c = NSClassFromString("SidecarDisplayManager") as? NSObject.Type,
              c.responds(to: NSSelectorFromString("sharedManager")), let m = c.perform(NSSelectorFromString("sharedManager"))?.takeUnretainedValue() as? NSObject,
              ["devices", "connectedDevices", "connectToDevice:completion:", "disconnectFromDevice:completion:"].allSatisfy({ m.responds(to: NSSelectorFromString($0)) }) else { return nil }
        return m
    }()
    static var works: Bool { FAKE != nil || manager != nil }
    private static func list(_ k: String) -> [NSObject] { (manager?.perform(NSSelectorFromString(k))?.takeUnretainedValue() as? [NSObject]) ?? [] }
    private static func text(_ d: NSObject, _ k: String) -> String { d.responds(to: NSSelectorFromString(k)) ? d.perform(NSSelectorFromString(k))?.takeUnretainedValue().description ?? "" : "" }
    /// the ones nearby, connected or not: id and name
    static func devices() -> [(String, String)] {
        if FAKE != nil { return [("fake-1", "iPad"), ("fake-2", "iPad Pro")] }
        var seen = Set<String>(); return (list("connectedDevices") + list("devices")).map { (text($0, "identifier"), text($0, "name")) }.filter { !$0.0.isEmpty && seen.insert($0.0).inserted }
    }
    private static var waiting = false
    /// connects it, or disconnects it if it is. id "": the one that is connected, or the first one nearby
    static func toggle(_ id: String, tries: Int = 3, failed: @escaping (String) -> Void) {
        if FAKE != nil { print("WOULD connect \(id.isEmpty ? "any iPad" : id)"); return }
        guard let m = manager else { return failed("this macOS has no way to connect an iPad") }
        if waiting { return }                                 // a second press while it connects
        let on = list("connectedDevices").first { id.isEmpty || text($0, "identifier") == id }
        guard let d = on ?? list("devices").first(where: { id.isEmpty || text($0, "identifier") == id }) else {
            if tries == 0 { return failed("no iPad nearby") }          // asked for the first time, macOS only begins to look
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { toggle(id, tries: tries - 1, failed: failed) }; return
        }
        let s = NSSelectorFromString(on != nil ? "disconnectFromDevice:completion:" : "connectToDevice:completion:")
        typealias Call = @convention(c) (NSObject, Selector, NSObject, @escaping @convention(block) (NSError?) -> Void) -> Void
        guard let f = m.method(for: s) else { return failed("this macOS has no way to connect an iPad") }
        waiting = true; DispatchQueue.main.asyncAfter(deadline: .now() + 20) { waiting = false }          // if macOS never answers
        unsafeBitCast(f, to: Call.self)(m, s, d) { e in
            DispatchQueue.main.async { waiting = false; if let e { failed("macOS refused, \(e.domain) \(e.code)") } }       // never the text: it can name the iPad
        }
    }
}
