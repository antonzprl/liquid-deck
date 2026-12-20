// The USB side: packets, the real Neo, and a simulated one for tests.
import AppKit
import IOKit.hid

func le(_ v: Int) -> [UInt8] { [UInt8(v & 255), UInt8((v >> 8) & 255)] }

enum Cmd { static let key: UInt8 = 0x07, bar: UInt8 = 0x0b }

/// One picture as 1024-byte reports: 02 cmd index done size(2) chunk(2) data…
func packets(cmd: UInt8, index: UInt8, _ jpeg: [UInt8]) -> [[UInt8]] {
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

protocol Link: AnyObject {
    /// index 0-7 = keys, 8 / 9 = left / right touch point
    var onInput: ((Int, Bool) -> Void)? { get set }
    var onGone: (() -> Void)? { get set }
    func write(_ ps: [[UInt8]]) -> Bool
    func feature(_ head: [UInt8]) -> Bool
    func close()
}

enum OpenResult { case ok(Link), missing, busy, refused, failed(IOReturn) }

final class NeoDevice: Link {
    var onInput: ((Int, Bool) -> Void)?      // set before start()
    var onGone: (() -> Void)?
    private let dev: IOHIDDevice
    private let manager: IOHIDManager        // keeps the device object valid
    private let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: 512)
    private var last = [UInt8](repeating: 0, count: 10)
    private let lock = NSLock()
    private var closed = false
    private let finished = DispatchSemaphore(value: 0)

    static func open() -> OpenResult {
        let m = IOHIDManagerCreate(kCFAllocatorDefault, 0)
        IOHIDManagerSetDeviceMatching(m, [kIOHIDVendorIDKey: 0x0fd9, kIOHIDProductIDKey: 0x009a] as CFDictionary)
        guard let d = (IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice>)?.first else { return .missing }
        switch IOHIDDeviceOpen(d, IOOptionBits(kIOHIDOptionsTypeSeizeDevice)) {
        case kIOReturnSuccess: return .ok(NeoDevice(d, m))
        case kIOReturnExclusiveAccess: return .busy
        case kIOReturnNotPermitted: return .refused
        case let r: return .failed(r)
        }
    }
    private init(_ d: IOHIDDevice, _ m: IOHIDManager) { dev = d; manager = m }
    deinit { buf.deallocate() }

    func start() {
        let me = Unmanaged.passRetained(self)     // released when the thread ends
        Thread.detachNewThread { [self] in
            let mode = CFRunLoopMode.defaultMode.rawValue
            IOHIDDeviceRegisterInputReportCallback(dev, buf, 512, { ctx, _, _, _, id, p, len in
                let s = Unmanaged<NeoDevice>.fromOpaque(ctx!).takeUnretainedValue()
                guard id == 1, len >= 14, p[1] == 0 else { return }
                for i in 0..<10 where p[4 + i] != s.last[i] { s.last[i] = p[4 + i]; s.onInput?(i, p[4 + i] != 0) }
            }, me.toOpaque())
            IOHIDDeviceRegisterRemovalCallback(dev, { ctx, _, _ in
                Unmanaged<NeoDevice>.fromOpaque(ctx!).takeUnretainedValue().onGone?()
            }, me.toOpaque())
            IOHIDDeviceScheduleWithRunLoop(dev, CFRunLoopGetCurrent(), mode)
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
    func feature(_ head: [UInt8]) -> Bool {
        let p = head + [UInt8](repeating: 0, count: 32 - head.count)
        return !isClosed && IOHIDDeviceSetReport(dev, kIOHIDReportTypeFeature, CFIndex(p[0]), p, p.count) == kIOReturnSuccess
    }
    /// returns once the Neo is really free for another program
    func close() {
        lock.lock(); let was = closed; closed = true; lock.unlock()
        if !was { _ = finished.wait(timeout: .now() + 1) }
    }
}

/// Simulated Neo: puts the packets back together the way the device does and draws the whole panel.
/// Controlled over stdin: down N, up N, snap NAME, unplug, plug, sleep, wake, quit
final class FakeNeo: Link {
    var onInput: ((Int, Bool) -> Void)?
    var onGone: (() -> Void)?
    private var parts: [Int: [UInt8]] = [:], next: [Int: Int] = [:]
    private(set) var pics: [Int: CGImage] = [:], lights: [Int: [UInt8]] = [:], count: [Int: Int] = [:], errors = 0
    private let lock = NSLock()
    private var closed = false

    func write(_ ps: [[UInt8]]) -> Bool {
        lock.lock(); defer { lock.unlock() }
        if closed { return false }
        for p in ps {
            let slot = p[1] == Cmd.bar ? 8 : Int(p[2]), len = Int(p[4]) | Int(p[5]) << 8, n = Int(p[6]) | Int(p[7]) << 8
            if p.count != 1024 || p[0] != 2 || len > 1016 || n != next[slot, default: 0] || slot > 8 { errors += 1; continue }
            parts[slot, default: []] += p[8..<8 + len]; next[slot] = n + 1
            if p[3] == 1 {
                let want = slot == 8 ? (248, 58) : (96, 96)
                if let s = CGImageSourceCreateWithData(Data(parts[slot]!) as CFData, nil), let im = CGImageSourceCreateImageAtIndex(s, 0, nil),
                   (im.width, im.height) == want { pics[slot] = im; count[slot, default: 0] += 1 } else { errors += 1 }
                parts[slot] = []; next[slot] = 0
            }
        }
        return true
    }
    func feature(_ h: [UInt8]) -> Bool {
        lock.lock(); defer { lock.unlock() }
        if closed { return false }
        if h[1] == 0x06 { lights[Int(h[2])] = Array(h[3...5]) }
        if h[1] == 0x05 || h[1] == 0x02 { pics = [:] }
        return true
    }
    func close() { lock.lock(); closed = true; lock.unlock() }
    func snap(_ path: String) {
        lock.lock(); let p = pics, l = lights, c = count, e = errors; count = [:]; lock.unlock()
        let cg = CGContext(data: nil, width: 480, height: 320, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                           bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        cg.translateBy(x: 480, y: 320); cg.rotate(by: .pi)         // the panel hangs upside down, so the pictures come out upright
        // in turned coordinates: origin = top right, x to the left, y down
        for (s, im) in p {
            let r = s == 8 ? CGRect(x: 116, y: 262, width: 248, height: 58) : CGRect(x: 3 + s % 4 * 126, y: 9 + s / 4 * 126, width: 96, height: 96)
            cg.draw(im, in: CGRect(x: 480 - r.maxX, y: r.minY, width: r.width, height: r.height))
        }
        for (s, v) in l where s > 7 {
            cg.setFillColor(CGColor(srgbRed: CGFloat(v[0]) / 255, green: CGFloat(v[1]) / 255, blue: CGFloat(v[2]) / 255, alpha: 1))
            cg.fill(CGRect(x: s == 8 ? 381 : 3, y: 283, width: 96, height: 16))
        }
        try? NSBitmapImageRep(cgImage: cg.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
        print("SNAP \(path) pictures=\(c.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value)" }.joined(separator: " ")) lights=\(l.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value)" }.joined(separator: " ")) packetErrors=\(e)")
    }
}
