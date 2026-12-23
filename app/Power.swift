// Full or low power. Low power keeps the live glass, but wallpapers that move hold still, the solid Neo is drawn with fewer
// calculations, and everything that moves gets 30 pictures a second. The app decides by itself, or you do in the settings.
import AppKit
import IOKit.ps

final class Power: ObservableObject {
    static let shared = Power()
    enum Mode: String { case auto, full, low }
    enum Why: String { case chosen, saving, hot, battery, slow }
    /// what speaks for low power. frame, light: ms the graphics chip needs for the solid Neo, in full and drawn simply; sky: ms for a frame of a moving wallpaper. 0: not measured
    struct Signs: Equatable {
        var saving = false, hot = false, battery = false, frame = 0.0, light = 0.0, sky = 0.0
        var slow: Bool { frame > Power.most || sky > 40 }        // a moving wallpaper has 83 ms per frame, and other things to do in them
    }
    static var most = 10.0                          // of the 16 ms a frame may take, the window needs some too
    @Published private(set) var why: Why?           // nil: full
    var signs = Signs() { didSet { if signs != oldValue { decide() } } }
    var onChange: () -> Void = {}                   // full or low, not every measurement
    private var could = true
    static var low: Bool { shared.why != nil }
    /// seconds between two pictures of something that moves
    static var pause: Double { low ? 0.03 : 0.008 }
    /// Try may show the solid Neo: you didn't switch it off, and this Mac can draw at least the simple one
    static var solid: Bool { Prefs.shared.solid && (Prefs.shared.power == .full || shared.signs.light <= 2 * most) }

    static func decide(_ m: Mode, _ s: Signs, onBattery: Bool) -> Why? {
        switch m {
        case .full: return nil
        case .low: return .chosen
        case .auto: return s.saving ? .saving : s.hot ? .hot : s.battery && onBattery ? .battery : s.slow ? .slow : nil
        }
    }
    func decide() {
        let n = Power.decide(Prefs.shared.power, signs, onBattery: Prefs.shared.battery)
        if could != Power.solid { could = Power.solid; objectWillChange.send() }
        if n != why { why = n; log("power: \(n.map { "low, \($0.rawValue)" } ?? "full")"); onChange() }
    }

    // ---------- what the Mac says ----------
    /// simulated decks don't listen: a test must not depend on the Mac it runs on
    func start() {
        decide()
        guard FAKE == nil else { return }
        let c = NotificationCenter.default
        for n in [Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification] { c.addObserver(forName: n, object: nil, queue: .main) { [unowned self] _ in look() } }
        if let s = IOPSNotificationCreateRunLoopSource({ _ in DispatchQueue.main.async { Power.shared.look() } }, nil)?.takeRetainedValue() { CFRunLoopAddSource(CFRunLoopGetMain(), s, .defaultMode) }
        look()
    }
    private func look() {
        let p = ProcessInfo.processInfo; var n = signs
        n.saving = p.isLowPowerModeEnabled; n.hot = p.thermalState == .serious || p.thermalState == .critical; n.battery = Power.source == kIOPSBatteryPowerValue
        signs = n
    }
    private static var source: String? { IOPSCopyPowerSourcesInfo().map { $0.takeRetainedValue() }.flatMap { IOPSGetProvidingPowerSourceType($0)?.takeUnretainedValue() as String? } }
    static let hasBattery: Bool = {
        guard let i = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let l = IOPSCopyPowerSourcesList(i)?.takeRetainedValue() as? [CFTypeRef] else { return false }
        return l.contains { (IOPSGetPowerSourceDescription(i, $0)?.takeUnretainedValue() as? [String: Any])?[kIOPSTypeKey] as? String == kIOPSInternalBatteryType }
    }()

    // ---------- what we measure ----------
    private var measuring = false
    /// the window is there: how well does this Mac draw the solid Neo in this size? A bad result has to come twice, maybe another program was just busy
    func measure(_ size: CGSize) {
        guard !measuring, size.width > 1, let r = Render.shared else { return }
        measuring = true
        func done(_ f: Double, _ l: Double) { measuring = false; var n = signs; n.frame = f; n.light = l; signs = n; log(String(format: "3D: %.1f ms a frame", f) + (l > 0 ? String(format: ", %.1f ms drawn simply", l) : "")) }
        r.time(size, light: false) { a in
            guard a > Power.most else { return done(a, 0) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { r.time(size, light: false) { b in
                guard min(a, b) > Power.most else { return done(min(a, b), 0) }
                r.time(size, light: true) { done(min(a, b), $0) }
            } }
        }
    }
}
