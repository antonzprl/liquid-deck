// The USB side: packets, the real Stream Deck, and a simulated one for tests.
import AppKit
import IOKit.hid

func le(_ v: Int) -> [UInt8] { [UInt8(v & 255), UInt8((v >> 8) & 255)] }

enum Cmd { static let key: UInt8 = 0x07, bar: UInt8 = 0x0b }

/// One picture as 1024-byte reports: 02 cmd index done size(2) chunk(2) data…
func jpegPackets(cmd: UInt8, index: UInt8, _ jpeg: [UInt8]) -> [[UInt8]] {
    let room = 1024 - 8
    var out: [[UInt8]] = [], off = 0, n = 0
    while off < jpeg.count {
        let len = min(room, jpeg.count - off), last = off + len == jpeg.count
        var p: [UInt8] = [0x02, cmd, index, last ? 1 : 0] + le(len) + le(n) + jpeg[off..<off + len]
        p += [UInt8](repeating: 0, count: 1024 - p.count)
        out.append(p); off += len; n += 1
    }
    return out
}

/// The Mini: pictures as BMP, rows and columns swapped, keys counted from 1. Elgato's text describes the turning differently;
/// this is what two drivers do that are in use on real ones (python-elgato-streamdeck, rust-elgato-streamdeck)
enum Mini {
    static func pixels(_ im: CGImage) -> (Int, [UInt8]) {
        let n = im.width, g = Glass.context(n, n); g.draw(im, in: CGRect(x: 0, y: 0, width: n, height: n))
        return (n, [UInt8](UnsafeRawBufferPointer(start: g.data!, count: n * n * 4)))
    }
    static func bmp(_ im: CGImage) -> [UInt8] {
        let (n, p) = pixels(im), size = n * n * 3
        func le4(_ v: Int) -> [UInt8] { le(v & 0xffff) + le(v >> 16) }
        var out: [UInt8] = [0x42, 0x4d] + le4(54 + size) + le4(0) + le4(54) + le4(40) + le4(n) + le4(n) + le(1) + le(24) + le4(0) + le4(size) + le4(3780) + le4(3780) + le4(0) + le4(0)
        out.reserveCapacity(54 + size)
        for r in 0..<n { for c in 0..<n { let o = (c * n + (n - 1 - r)) * 4; out += [p[o + 2], p[o + 1], p[o]] } }       // BMP rows run from the bottom up
        return out
    }
    static func packets(_ key: Int, _ data: [UInt8]) -> [[UInt8]] {
        let room = 1024 - 16
        return stride(from: 0, to: data.count, by: room).enumerated().map { n, o in
            let part = data[o..<min(o + room, data.count)]
            return [0x02, 0x01, UInt8(n), 0, o + room >= data.count ? 1 : 0, UInt8(key + 1)] + [UInt8](repeating: 0, count: 10) + part + [UInt8](repeating: 0, count: room - part.count)
        }
    }
}
extension Board {
    /// a picture from the engine as packets for this model
    func packets(_ slot: Int, _ im: CGImage, quality: Double = 1) -> [[UInt8]] {
        if mini { return Mini.packets(slot, Mini.bmp(Painter.keyPicture(im, upright: true))) }
        if slot == bar && dials > 0 { return jpegPackets(cmd: Cmd.bar, index: 0, Painter.jpeg(Painter.turned(im, 200 * dials, 100))) }
        return slot == bar && infobar ? jpegPackets(cmd: Cmd.bar, index: 0, Painter.jpeg(Painter.barPicture(im))) : jpegPackets(cmd: Cmd.key, index: UInt8(slot), Painter.jpeg(Painter.keyPicture(im), quality))
    }
    var logo: [UInt8] { mini ? [0x0b, 0x63] : [0x03, 0x02] }
    /// the deck's own sleep timer: seconds until it goes dark by itself, 0 never. It lives in the deck and stays what another program made it
    func nap(_ s: Int) -> [UInt8] { (mini ? [0x0b, 0xa2] : [0x03, 0x0d]) + (0..<4).map { UInt8(s >> (8 * $0) & 255) } }
    var napID: UInt8 { mini ? 0xa3 : 0x0a }
    /// what the deck answers when asked for it: ID, length, seconds. A real Neo sent our own last command back instead (3 8 90): that is no answer
    func nap(_ p: [UInt8]) -> Int? { p.count >= 6 && p[0] == napID && p[1] == 4 ? (0..<4).reduce(0) { $0 | Int(p[2 + $1]) << (8 * $1) } : nil }
    func light(_ v: Int) -> [UInt8] { let b = UInt8(max(5, min(100, v))); return mini ? [0x05, 0x55, 0xaa, 0xd1, 0x01, b] : [0x03, 0x08, b] }
}

/// what happens on a dial or on the touch strip
enum DialEvent: Equatable { case turn(Int, Int), push(Int, Bool), tap(Int), flick(Int) }       // dial and ticks (right is plus), dial and down, field, direction
struct DialReader {
    let board: Board
    private var last: [UInt8]
    init(_ b: Board) { board = b; last = [UInt8](repeating: 0, count: b.dials) }
    /// a whole report: 01 command size(2) type ...
    mutating func read(_ p: [UInt8]) -> [DialEvent] {
        let n = board.dials
        guard n > 0, p.count >= 10 else { return [] }
        if p[1] == 0x03, p.count >= 5 + n {
            if p[4] == 1 { return (0..<n).compactMap { let t = Int(Int8(bitPattern: p[5 + $0])); return t == 0 ? nil : .turn($0, t) } }
            guard p[4] == 0 else { return [] }
            let was = last; last = Array(p[5..<5 + n])
            return (0..<n).compactMap { (was[$0] != 0) == (last[$0] != 0) ? nil : .push($0, last[$0] != 0) }
        }
        if p[1] == 0x02 {
            let x = Int(p[6]) | Int(p[7]) << 8
            if p[4] == 3, p.count >= 14 { let d = (Int(p[10]) | Int(p[11]) << 8) - x; return abs(d) < 60 ? [] : [.flick(d > 0 ? 1 : -1)] }
            if p[4] == 1 || p[4] == 2 { return [.tap(max(0, min(n - 1, x / 200)))] }
        }
        return []
    }
}

protocol Link: AnyObject {
    var onDial: ((DialEvent) -> Void)? { get set }
    /// index = keys row by row, then left / right touch point
    var onInput: ((Int, Bool) -> Void)? { get set }
    var onGone: (() -> Void)? { get set }
    func write(_ ps: [[UInt8]]) -> Bool
    /// asks the deck for something, nil: no answer. Nobody waits: it comes later on some thread, after a second at most, or never if the deck is gone
    func ask(_ id: UInt8, _ done: @escaping ([UInt8]?) -> Void)
    /// a command, the same way. There is no way to wait for one, on purpose: a real Neo takes 5 seconds for each, and until then no picture gets through
    func tell(_ head: [UInt8], _ done: @escaping (Bool) -> Void)
    func close()
}

enum OpenResult { case ok(DeckDevice), missing, busy, refused, failed(IOReturn) }

final class DeckDevice: Link {
    var onDial: ((DialEvent) -> Void)?
    private var reader: DialReader
    var onInput: ((Int, Bool) -> Void)?      // set before start()
    var onGone: (() -> Void)?
    private let dev: IOHIDDevice
    private let manager: IOHIDManager        // keeps the device object valid
    private let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: 512)
    let board: Board
    private var last: [UInt8]
    private let lock = NSLock()
    private var closed = false
    private let finished = DispatchSemaphore(value: 0), listening = DispatchGroup()       // callbacks need the thread below
    private let questions = DispatchQueue(label: "questions")

    private static func find(_ m: IOHIDManager) -> [(IOHIDDevice, Board)] {
        IOHIDManagerSetDeviceMatchingMultiple(m, Board.all.flatMap { $0.products.map { [kIOHIDVendorIDKey: 0x0fd9, kIOHIDProductIDKey: $0] } } as CFArray)
        return ((IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice>) ?? []).compactMap { d in
            let p = IOHIDDeviceGetProperty(d, kIOHIDProductIDKey as CFString) as? Int
            return Board.all.first { b in p.map(b.products.contains) == true }.map { (d, $0) }
        }
    }
    /// the models plugged in right now
    static func present() -> [Board] { let f = find(IOHIDManagerCreate(kCFAllocatorDefault, 0)).map(\.1); return Board.all.filter { b in f.contains { $0 === b } } }
    static func open(_ model: Board) -> OpenResult {
        let m = IOHIDManagerCreate(kCFAllocatorDefault, 0), all = find(m)
        guard let (d, b) = all.first(where: { $0.1 === model }) else { return .missing }
        switch IOHIDDeviceOpen(d, IOOptionBits(kIOHIDOptionsTypeSeizeDevice)) {
        case kIOReturnSuccess: return .ok(DeckDevice(d, m, b))
        case kIOReturnExclusiveAccess: return .busy
        case kIOReturnNotPermitted: return .refused
        case let r: return .failed(r)
        }
    }
    private init(_ d: IOHIDDevice, _ m: IOHIDManager, _ b: Board) { dev = d; manager = m; board = b; reader = DialReader(b); last = [UInt8](repeating: 0, count: b.keys + (b.touch ? 2 : 0)); listening.enter() }
    deinit { buf.deallocate() }

    func start() {
        let me = Unmanaged.passRetained(self)     // released when the thread ends
        Thread.detachNewThread { [self] in
            let mode = CFRunLoopMode.defaultMode.rawValue
            IOHIDDeviceRegisterInputReportCallback(dev, buf, 512, { ctx, _, _, _, id, p, len in
                let s = Unmanaged<DeckDevice>.fromOpaque(ctx!).takeUnretainedValue()
                if s.board.dials > 0, id == 1, len >= 10, p[1] != 0 { for e in s.reader.read(Array(UnsafeBufferPointer(start: p, count: len))) { s.onDial?(e) }; return }
                let o = s.board.mini ? 1 : 4                 // the Mini sends the keys right away, the others a header first
                guard id == 1, len >= o + s.last.count, s.board.mini || p[1] == 0 else { return }
                for i in s.last.indices where p[o + i] != s.last[i] { s.last[i] = p[o + i]; s.onInput?(i, p[o + i] != 0) }
            }, me.toOpaque())
            IOHIDDeviceRegisterRemovalCallback(dev, { ctx, _, _ in
                Unmanaged<DeckDevice>.fromOpaque(ctx!).takeUnretainedValue().onGone?()
            }, me.toOpaque())
            IOHIDDeviceScheduleWithRunLoop(dev, CFRunLoopGetCurrent(), mode); listening.leave()
            while !isClosed { CFRunLoopRunInMode(.defaultMode, 0.1, false) }
            IOHIDDeviceUnscheduleFromRunLoop(dev, CFRunLoopGetCurrent(), mode)
            IOHIDDeviceClose(dev, 0)
            finished.signal()
            me.release()
        }
    }
    private var isClosed: Bool { lock.lock(); defer { lock.unlock() }; return closed }
    func write(_ ps: [[UInt8]]) -> Bool {
        for p in ps {
            if isClosed || IOHIDDeviceSetReport(dev, kIOHIDReportTypeOutput, CFIndex(p[0]), p, p.count) != kIOReturnSuccess { return false }
        }
        return true
    }
    /// A command nobody waits for. macOS lets only one plain command at a time through to the deck, and one without an answer takes it seconds:
    /// so long no picture gets through either, not even from another thread. This way it doesn't stand in line and gives up after a second
    private final class Later {
        let p = UnsafeMutablePointer<UInt8>.allocate(capacity: 32), done: (IOReturn, [UInt8]) -> Void
        init(_ head: [UInt8], _ d: @escaping (IOReturn, [UInt8]) -> Void) { done = d; for i in 0..<32 { p[i] = i < head.count ? head[i] : 0 } }
        deinit { p.deallocate() }
        static let limit: CFTimeInterval = 1000              // in milliseconds
        static let back: IOHIDReportCallback = { c, r, _, _, _, p, n in Unmanaged<Later>.fromOpaque(c!).takeRetainedValue().done(r, r == kIOReturnSuccess ? Array(UnsafeBufferPointer(start: p, count: max(0, min(32, n)))) : []) }
    }
    /// Asked directly, on a thread of its own: a real Neo answers within 0.1 s. Asking with a callback gave random numbers (2.20.1 to 2.21.0):
    /// macOS first copies unused memory into the buffer, and with a fast deck that comes after the answer
    func ask(_ id: UInt8, _ done: @escaping ([UInt8]?) -> Void) {
        questions.async { [self] in
            var p = [UInt8](repeating: 0, count: 32), n: CFIndex = 32; p[0] = id
            done(!isClosed && IOHIDDeviceGetReport(dev, kIOHIDReportTypeFeature, CFIndex(id), &p, &n) == kIOReturnSuccess ? Array(p.prefix(max(0, n))) : nil)
        }
    }
    func tell(_ head: [UInt8], _ done: @escaping (Bool) -> Void) {
        _ = listening.wait(timeout: .now() + 1); let l = Later(head) { r, _ in done(r == kIOReturnSuccess) }, c = Unmanaged.passRetained(l)
        if isClosed || IOHIDDeviceSetReportWithCallback(dev, kIOHIDReportTypeFeature, CFIndex(head[0]), l.p, 32, Later.limit, Later.back, c.toOpaque()) != kIOReturnSuccess { c.release(); done(false) }
    }
    /// ./neo nap 60: gives the deck a sleep timer of its own, as Elgato's app does, to see whether Liquid Deck switches it off. The app must not run
    static func nap(_ s: Int) -> Int32 {
        guard let b = present().first else { print("No Stream Deck found."); return 1 }
        let d: DeckDevice
        switch open(b) {
        case .ok(let x): d = x
        case .refused: print("macOS doesn't allow it: switch on Liquid Deck under Input Monitoring in System Settings."); return 1
        default: print("Another program is using the Stream Deck. Quit it first."); return 1
        }
        d.start(); defer { d.close() }
        func now() -> Int? {
            for i in 0..<4 { let w = DispatchSemaphore(value: 0); var r: Int?; d.ask(b.napID) { r = $0.flatMap(b.nap); w.signal() }; if w.wait(timeout: .now() + 6) == .timedOut { return nil }; if i > 0, let r { return r } }
            return nil
        }
        func say(_ v: Int?) -> String { v.map { $0 == 0 ? "never" : "after \($0) seconds" } ?? "no proper answer" }
        print("\(b.name) goes dark by itself: \(say(now()))"); let w = DispatchSemaphore(value: 0)
        d.tell(b.nap(s)) { _ in w.signal() }; _ = w.wait(timeout: .now() + 3); Thread.sleep(forTimeInterval: 0.3)
        let v = now(); print("Now: \(say(v))"); return v == s ? 0 : 1
    }
    /// returns once the deck is really free for another program
    func close() {
        lock.lock(); let was = closed; closed = true; lock.unlock()
        if !was { _ = finished.wait(timeout: .now() + 1) }
    }
}

/// Simulated deck: puts the packets back together the way the device does and draws the whole panel.
/// Controlled over stdin: down N, up N, snap NAME, unplug, plug, sleep, wake, quit
final class FakeDeck: Link {
    let board: Board
    var onDial: ((DialEvent) -> Void)?
    private var reader: DialReader
    init(_ b: Board) { board = b; reader = DialReader(b) }
    /// a report as a real one sends it
    func report(_ p: [UInt8]) { for e in reader.read(p + [UInt8](repeating: 0, count: 64 - p.count)) { onDial?(e) } }
    var onInput: ((Int, Bool) -> Void)?
    var onGone: (() -> Void)?
    private var parts: [Int: [UInt8]] = [:], next: [Int: Int] = [:]
    private(set) var pics: [Int: CGImage] = [:], count: [Int: Int] = [:], errors = 0
    private var strips: [Int: CGImage] = [:]                  // the touch lights, lit by pictures
    private(set) var nap = 900                                // its own sleep timer, as another program left it
    private var says = 900                                    // what it answers: like the real Neo, for a moment still the old time
    static var mute = false                                   // like a real Neo: plain commands take 5 seconds, are obeyed, but called refused. Its sleep timer cannot be written
    private var memory: [UInt8] = [3, 8, 90]                  // like a real one it answers one question late: first comes what was left in there
    private(set) var bright = 0
    private let lock = NSLock()
    private var closed = false

    func write(_ ps: [[UInt8]]) -> Bool {
        lock.lock(); defer { lock.unlock() }
        if closed { return false }
        if board.mini {
            for p in ps {
                let slot = Int(p[5]) - 1
                if p.count != 1024 || p[0] != 2 || p[1] != 1 || Int(p[2]) != next[slot, default: 0] || !board.slots.contains(slot) { errors += 1; continue }
                parts[slot, default: []] += p[16...]; next[slot] = Int(p[2]) + 1
                if p[4] == 1 {
                    if let s = CGImageSourceCreateWithData(Data(parts[slot]!) as CFData, nil), let im = CGImageSourceCreateImageAtIndex(s, 0, nil), im.width == board.px, im.height == board.px, let up = FakeDeck.swapped(im) { pics[slot] = up; count[slot, default: 0] += 1 } else { errors += 1 }
                    parts[slot] = []; next[slot] = 0
                }
            }
            return true
        }
        for p in ps {
            let touch = p[1] == Cmd.key && board.touch && Int(p[2]) >= board.keys && Int(p[2]) < board.keys + 2       // a touch light's strip
            let slot = p[1] == Cmd.bar ? board.bar : touch ? 100 + Int(p[2]) : Int(p[2]), len = Int(p[4]) | Int(p[5]) << 8, n = Int(p[6]) | Int(p[7]) << 8
            if p.count != 1024 || p[0] != 2 || len > 1016 || n != next[slot, default: 0] || !touch && (!board.slots.contains(slot) || p[1] == Cmd.key && slot >= board.keys) { errors += 1; continue }
            parts[slot, default: []] += p[8..<8 + len]; next[slot] = n + 1
            if p[3] == 1 {
                if touch {
                    if let s = CGImageSourceCreateWithData(Data(parts[slot]!) as CFData, nil), let im = CGImageSourceCreateImageAtIndex(s, 0, nil), im.width == board.px, im.height == board.px {
                        strips[slot - 100] = im } else { errors += 1 }
                    parts[slot] = []; next[slot] = 0; continue
                }
                let side = board.turn == 90, want = slot != board.bar ? (board.px, board.px) : board.dials == 0 ? (248, 58) : side ? (100, 200 * board.dials) : (200 * board.dials, 100)
                if let s = CGImageSourceCreateWithData(Data(parts[slot]!) as CFData, nil), let im = CGImageSourceCreateImageAtIndex(s, 0, nil),
                   (im.width, im.height) == want { pics[slot] = side ? FakeDeck.back(im) : im; count[slot, default: 0] += 1 } else { errors += 1 }
                parts[slot] = []; next[slot] = 0
            }
        }
        return true
    }
    private func obey(_ h: [UInt8]) -> Bool {
        memory = h
        if Array(h.prefix(2)) == Array(board.nap(0).prefix(2)) { if FakeDeck.mute { return false }; nap = board.nap([board.napID, 4] + h[2...]) ?? -1; DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { [self] in lock.lock(); says = nap; lock.unlock() }; return true }
        if h.prefix(h.count - 1) == board.light(5).dropLast() { bright = Int(h.last!); return true }
        if board.mini { if h[0] == 0x0b { pics = [:] }; return true }
        if h[1] == 0x02 { pics = [:] }
        return true
    }
    func ask(_ id: UInt8, _ done: @escaping ([UInt8]?) -> Void) {
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.01) { [self] in
            lock.lock(); let a = closed ? nil : memory + [0, 0, 0, 0]; memory = id == board.napID ? [id, 4] + board.nap(says)[2...] : [id]; lock.unlock(); done(a)
        }
    }
    func tell(_ h: [UInt8], _ done: @escaping (Bool) -> Void) {
        DispatchQueue.global().asyncAfter(deadline: .now() + (FakeDeck.mute ? 1 : 0)) { [self] in
            if FakeDeck.mute { print("TOLD \(h[0]) \(h[1])") }
            lock.lock(); let ok = !closed && obey(h) && !FakeDeck.mute; lock.unlock(); done(ok)
        }
    }
    /// rows and columns swapped back
    private static func swapped(_ im: CGImage) -> CGImage? {
        let (n, p) = Mini.pixels(im), g = Glass.context(n, n), out = g.data!.bindMemory(to: UInt8.self, capacity: n * n * 4)
        for y in 0..<n { for x in 0..<n { for c in 0..<4 { out[(y * n + x) * 4 + c] = p[(x * n + y) * 4 + c] } } }
        return g.makeImage()
    }
    /// turned back by 90 degrees
    private static func back(_ im: CGImage) -> CGImage {
        let g = Glass.context(im.height, im.width); g.translateBy(x: 0, y: CGFloat(im.width)); g.rotate(by: -.pi / 2)
        g.draw(im, in: CGRect(x: 0, y: 0, width: im.width, height: im.height)); return g.makeImage()!
    }
    func close() { lock.lock(); closed = true; lock.unlock(); print("LET GO nap=\(nap)") }
    func snap(_ path: String) {
        lock.lock(); let p = pics, c = count, e = errors, st = strips; count = [:]; lock.unlock()
        let W = board.panel.width, H = board.panel.height
        let cg = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                           bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let up = board.mini || board.turn != 180
        if !up { cg.translateBy(x: W, y: H); cg.rotate(by: .pi) }         // the panel hangs upside down, so the pictures come out upright
        // in turned coordinates: origin = top right, x to the left, y down
        for (s, im) in p {
            let z = CGFloat(board.px) / 96, q = board.place(s), r = CGRect(x: board.first.x + (q.minX - board.place(0).minX) * z, y: board.first.y + (q.minY - 9) * z, width: q.width * z, height: q.height * z)
            cg.draw(im, in: up ? CGRect(x: r.minX, y: H - r.maxY, width: r.width, height: r.height) : CGRect(x: W - r.maxX, y: r.minY, width: r.width, height: r.height))
        }
        for (s, im) in st { cg.draw(im, in: CGRect(x: s == board.keys ? 381 : 3, y: 283, width: 96, height: 16)) }      // turned like the keys, so it comes out the right way
        try? NSBitmapImageRep(cgImage: cg.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
        print("SNAP \(path) pictures=\(c.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value)" }.joined(separator: " ")) lights=\(st.keys.sorted().map { "\($0):strip" }.joined(separator: " ")) packetErrors=\(e)")
    }
}
