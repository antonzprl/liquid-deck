// "Liquid Deck Mic Level": tiny background app that measures the microphone level for the Infobar waveform.
// It is its own app so the dictation detector can tell it apart. macOS asks for the microphone in the name of Liquid Deck,
// because this app lies inside it: the text for that question must also be in app/Info.plist, or macOS stops us at the start.
// Talks UDP on localhost: sends "pid <pid> <port>", level values "0.123", or "denied";
// quits when the engine stops sending keep-alives (or sends "q").
import AVFoundation
import AppKit
import Foundation

let args = CommandLine.arguments
let plugPort = UInt16(args.count > 1 ? args[1] : "0") ?? 0
let sock = socket(AF_INET, SOCK_DGRAM, 0)
var dest = sockaddr_in()
dest.sin_family = sa_family_t(AF_INET)
dest.sin_port = plugPort.bigEndian
dest.sin_addr.s_addr = inet_addr("127.0.0.1")
func send(_ s: String) {
    var d = dest
    _ = s.withCString { p in
        withUnsafePointer(to: &d) { dp in
            dp.withMemoryRebound(to: sockaddr.self, capacity: 1) { sendto(sock, p, strlen(p), 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
    }
}
// our own port for keep-alives
var me = sockaddr_in()
me.sin_family = sa_family_t(AF_INET); me.sin_port = 0; me.sin_addr.s_addr = inet_addr("127.0.0.1")
_ = withUnsafePointer(to: &me) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
var bound = sockaddr_in(); var blen = socklen_t(MemoryLayout<sockaddr_in>.size)
_ = withUnsafeMutablePointer(to: &bound) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(sock, $0, &blen) } }
let myPort = UInt16(bigEndian: bound.sin_port)
var tv = timeval(tv_sec: 0, tv_usec: 300_000)
setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

var lastPing = Date()
Thread {
    var buf = [UInt8](repeating: 0, count: 64)
    while true {
        let n = recv(sock, &buf, 64, 0)
        if n > 0 { if buf[0] == UInt8(ascii: "q") { exit(0) }; lastPing = Date() }
        if Date().timeIntervalSince(lastPing) > 1.5 { exit(0) }
    }
}.start()
Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in send("pid \(getpid()) \(myPort)") }
send("pid \(getpid()) \(myPort)")

var engineRef: AVAudioEngine? = nil
func start() {
    let engine = AVAudioEngine()
    let input = engine.inputNode
    let fmt = input.outputFormat(forBus: 0)
    var peak: Float = 0
    var lastSend = Date()
    input.installTap(onBus: 0, bufferSize: 512, format: fmt) { buf, _ in
        guard let ch = buf.floatChannelData?[0] else { return }
        let n = Int(buf.frameLength)
        var sum: Float = 0
        for i in 0..<n { sum += ch[i] * ch[i] }
        let rms = sqrtf(sum / Float(max(n, 1)))
        let db = 20 * log10f(max(rms, 1e-7))
        peak = max(peak, max(0, min(1, (db + 55) / 45)))     // -55 dB room ... -10 dB loud speech
        if Date().timeIntervalSince(lastSend) >= 0.033 { send(String(format: "%.3f", peak)); peak = 0; lastSend = Date() }
    }
    do { try engine.start() } catch { send("denied"); exit(4) }
    engineRef = engine
}
switch AVCaptureDevice.authorizationStatus(for: .audio) {
case .authorized: start()
case .notDetermined:
    AVCaptureDevice.requestAccess(for: .audio) { ok in
        if ok { DispatchQueue.main.async { start() } } else { send("denied"); exit(3) }
    }
default: send("denied"); exit(3)
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
app.run()
