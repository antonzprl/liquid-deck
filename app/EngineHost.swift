// Starts the engine (engine/src, run by Node) and talks to it over a local WebSocket.
import Foundation
import Network

final class EngineHost {
    var onMessage: (([String: Any]) -> Void)?     // both called on the main thread
    var onReady: (() -> Void)?
    var onStopped: (() -> Void)?
    private(set) var connected = false
    private let dir: String
    var env: [String: String]                     // for the next start
    private let q = DispatchQueue(label: "engine")
    private var listener: NWListener?, conn: NWConnection?, proc: Process?
    private var token = "", wanted = false, quickExits = 0, startedAt = Date(), generation = 0

    init(dir: String, env: [String: String]) { self.dir = dir; self.env = env }

    /// the Node inside the app (downloaded version), the one that built it, or a newer one that took its place
    static var node: String? {
        let built = (try? String(contentsOfFile: (Bundle.main.resourcePath ?? "") + "/node.txt", encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return [Bundle.main.bundlePath + "/Contents/Helpers/node", built, "/opt/homebrew/bin/node", "/usr/local/bin/node"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }
    private(set) var noNode = false

    func start() {
        if wanted { return }
        wanted = true; quickExits = 0; launch()
    }
    private func launch() {
        guard wanted else { return }
        generation += 1
        let gen = generation
        token = UUID().uuidString       // only our own engine knows it
        let ws = NWProtocolWebSocket.Options(); ws.autoReplyPing = true; ws.maximumMessageSize = 16 << 20
        let p = NWParameters.tcp
        p.defaultProtocolStack.applicationProtocols.insert(ws, at: 0)
        p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        guard let l = try? NWListener(using: p) else { log("could not open the local port"); retry(); return }
        listener = l
        l.newConnectionHandler = { [weak self] c in self?.accept(c, gen) }
        l.stateUpdateHandler = { [weak self] s in
            switch s {
            case .ready: if let port = l.port?.rawValue { DispatchQueue.main.async { self?.spawn(port, gen) } }
            case .failed(let e): log("local port: \(e)"); DispatchQueue.main.async { if gen == self?.generation { self?.retry() } }
            default: break
            }
        }
        l.start(queue: q)
    }
    private func spawn(_ port: UInt16, _ gen: Int) {
        guard wanted, gen == generation else { return }
        guard let node = EngineHost.node else { noNode = true; log("Node.js not found"); retry(); return }
        noNode = false
        let p = Process()
        p.executableURL = URL(fileURLWithPath: node)
        p.arguments = ["\(dir)/engine.js", "-port", String(port), "-engineUUID", token, "-registerEvent", "registerEngine", "-info", "{}"]
        p.currentDirectoryURL = URL(fileURLWithPath: dir)
        p.environment = ProcessInfo.processInfo.environment.merging(env) { $1 }
        p.standardInput = FileHandle.nullDevice
        let pipe = Pipe(); p.standardOutput = pipe; p.standardError = pipe
        pipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil } else { log("engine: " + String(decoding: d, as: UTF8.self).trimmingCharacters(in: .newlines)) }
        }
        p.terminationHandler = { [weak self] x in DispatchQueue.main.async { self?.exited(x, gen) } }
        do { try p.run() } catch { log("engine did not start: \(error.localizedDescription)"); retry(); return }
        proc = p; startedAt = Date()
        log("engine started, pid \(p.processIdentifier)")
    }
    private func exited(_ p: Process, _ gen: Int) {
        guard gen == generation else { return }
        log("engine exited, code \(p.terminationStatus)")
        cleanUp()
        onStopped?()
        if wanted { quickExits = Date().timeIntervalSince(startedAt) < 20 ? quickExits + 1 : 0; retry() }
    }
    private func retry() {
        cleanUp()
        let wait = min(30, 1 << min(5, quickExits))
        let gen = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(wait)) { if self.wanted && gen == self.generation { self.launch() } }
    }
    private func cleanUp() {
        connected = false
        listener?.cancel(); listener = nil
        q.sync { conn?.cancel(); conn = nil }
        proc = nil
    }
    /// closing the connection makes the engine quit by itself, together with its helper
    func stop() {
        guard wanted else { return }
        wanted = false; generation += 1
        let p = proc
        cleanUp()
        if let p, p.isRunning {
            let end = Date().addingTimeInterval(1.5)
            while p.isRunning && Date() < end { usleep(20_000) }
            if p.isRunning { p.terminate() }
        }
        log("engine stopped")
    }

    // ---------- WebSocket ----------
    private func accept(_ c: NWConnection, _ gen: Int) {        // on q
        let expected = token
        c.start(queue: q)
        c.receiveMessage { [weak self] d, _, _, _ in
            guard let self, let d, let m = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
                  m["event"] as? String == "registerEngine", m["uuid"] as? String == expected, self.conn == nil
            else { c.cancel(); return }
            self.conn = c
            DispatchQueue.main.async { if gen == self.generation { self.connected = true; self.onReady?() } }
            self.receive(c, gen)
        }
    }
    private func receive(_ c: NWConnection, _ gen: Int) {
        c.receiveMessage { [weak self] d, _, _, err in
            guard let self, err == nil, let d, !d.isEmpty else { return }
            if let m = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] {
                DispatchQueue.main.async { if gen == self.generation { self.onMessage?(m) } }
            }
            self.receive(c, gen)
        }
    }
    func send(_ o: [String: Any]) {
        guard let d = try? JSONSerialization.data(withJSONObject: o) else { return }
        q.async {
            let ctx = NWConnection.ContentContext(identifier: "m", metadata: [NWProtocolWebSocket.Metadata(opcode: .text)])
            self.conn?.send(content: d, contentContext: ctx, isComplete: true, completion: .contentProcessed { _ in })
        }
    }
}
