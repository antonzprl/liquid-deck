// Your own wallpapers that move: a video or an animated picture behind all keys. Each is an own photo in walls/ (so everything that
// takes a still picture just works, older versions of the app too) with two more files: video.mp4, small and without sound, and clip.json.
import AVFoundation
import AppKit

extension Walls {
    /// light: how light the brightest parts of it are, 0 to 255. at: the second full.jpg shows. fade: it doesn't end the way it begins
    struct Clip: Codable { var fps = 24.0, light = 0.0, at = 0.0, fade = false }
    private static var clips: [String: Clip?] = [:], lock = NSLock()
    /// what is known about an own wallpaper that moves; nil: it is a photo. Asked for every piece of every frame, so it is remembered
    static func clip(_ w: String) -> Clip? {
        guard w.hasPrefix("photo-") else { return nil }
        lock.lock(); defer { lock.unlock() }
        if let c = clips[w] { return c }
        let there = FileManager.default.fileExists(atPath: video(w).path)
        let c = there ? Safe.read("\(photos)/\(w)/clip.json", Clip.self) ?? Clip() : nil
        clips[w] = .some(c); return c
    }
    static func forgetClips() { lock.lock(); clips = [:]; lock.unlock() }
    static func video(_ w: String) -> URL { URL(fileURLWithPath: "\(photos)/\(w)/video.mp4") }
    /// how much black goes over an own wallpaper. A video gets the same all the time, or it would seem to breathe
    static func dim(_ w: String, _ im: CGImage) -> Double { clip(w).map { dim(light: $0.light) } ?? dim(im) }

    /// a copy of a photo, an animated picture or a video, cut for the keys. nil: this Mac cannot read it
    static func add(_ url: URL) async -> String? {
        let src = CGImageSourceCreateWithURL(url as CFURL, nil), pictures = src.map(CGImageSourceGetCount) ?? 0, moves = src.map(OwnSavers.moves) ?? false
        if pictures > 0, !moves { return add(photo: url) }
        let fm = FileManager.default, id = "photo-\(Int(Date().timeIntervalSince1970 * 10))", tmp = "\(photos)/new-\(UUID().uuidString)"
        for f in (try? fm.contentsOfDirectory(atPath: photos)) ?? [] where f.hasPrefix("new-") {          // begun, but the app was quit
            if let d = (try? fm.attributesOfItem(atPath: photos + "/" + f))?[.modificationDate] as? Date, d.timeIntervalSinceNow < -3600 { try? fm.removeItem(atPath: photos + "/" + f) }
        }
        do {
            try fm.createDirectory(atPath: tmp, withIntermediateDirectories: true)
            let out = URL(fileURLWithPath: tmp + "/video.mp4")
            if let src, moves { try await OwnSavers.film(src, to: out) } else { try await OwnSavers.shrink(url, to: out, most: 30) }
            let a = AVURLAsset(url: out), g = AVAssetImageGenerator(asset: a), long = try await a.load(.duration).seconds
            guard long > 0, let v = try await a.loadTracks(withMediaType: .video).first else { throw CocoaError(.fileReadCorruptFile) }
            g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 10)
            func at(_ t: Double) async throws -> CGImage { try await g.image(at: CMTime(seconds: t, preferredTimescale: 6000)).image }
            var c = Clip(); let average = Double(try await v.load(.nominalFrameRate)).rounded(); c.fps = min(30, max(5, pace(v) ?? average)); c.at = min(2, long / 3)          // many videos begin in black
            let still = try await at(c.at), first = try await at(0), tail = max(0, long - 1.5 / c.fps)
            var lights = [Walls.light(still)]; for i in 0..<9 { if let im = try? await at(long * (Double(i) + 0.5) / 9) { lights.append(Walls.light(im)) } }
            c.light = lights.sorted(by: >)[1]                                        // one flash doesn't count
            g.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 2)          // the very end may have no picture
            if !moves, long > 1, let end = try? await at(tail) { c.fade = Walls.apart(first, end) > 5 }
            guard make(still, tmp, .neo, light: c.light) else { throw CocoaError(.fileWriteUnknown) }
            try Data(Painter.jpeg(still, 0.92)).write(to: URL(fileURLWithPath: tmp + "/full.jpg"))
            if c.fade { try Data(Painter.jpeg(first, 0.92)).write(to: URL(fileURLWithPath: tmp + "/first.jpg")) }
            try JSONEncoder().encode(c).write(to: URL(fileURLWithPath: tmp + "/clip.json"))
            try String(url.deletingPathExtension().lastPathComponent.prefix(24)).write(toFile: tmp + "/name.txt", atomically: true, encoding: .utf8)
            try fm.moveItem(atPath: tmp, toPath: "\(photos)/\(id)")
            return id
        } catch {
            let e = error as NSError; log("own wallpaper: cannot be read, \(e.domain) \(e.code)")          // never the text: it can name the file
            try? fm.removeItem(atPath: tmp); return nil
        }
    }
    /// pictures a second in the parts that move fastest: many animations end with a long pause, so the average says little
    private static func pace(_ v: AVAssetTrack) -> Double? {
        guard let k = v.makeSampleCursorAtFirstSampleInDecodeOrder() else { return nil }
        var d: [Double] = []; repeat { d.append(k.currentSampleDuration.seconds) } while k.stepInDecodeOrder(byCount: 1) == 1 && d.count < 20000
        d = d.filter { $0 > 0.001 }.sorted(); return d.isEmpty ? nil : (1 / d[d.count / 10]).rounded()
    }
    /// what to say when a file could not be added: a full disk looks like a broken file
    static func trouble() -> String {
        let free = (try? URL(fileURLWithPath: BASE).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? .max
        return free < 500_000_000 ? "There isn’t enough free space on this Mac." : "This Mac can’t read that file. Pictures, animated GIFs and videos that play in QuickTime work."
    }
    /// how different two pictures are, 0 to 255
    private static func apart(_ a: CGImage, _ b: CGImage) -> Double {
        let p = [a, b].map { im -> [UInt8] in let g = Glass.context(32, 32); g.interpolationQuality = .high; g.draw(im, in: CGRect(x: 0, y: 0, width: 32, height: 32)); return Array(UnsafeRawBufferPointer(start: g.data!, count: g.bytesPerRow * 32)) }
        return zip(p[0], p[1]).reduce(0.0) { $0 + abs(Double($1.0) - Double($1.1)) } / Double(p[0].count)
    }
}

/// draws the frames of an own wallpaper that moves. Begins with the frame the still picture shows, so nothing jumps when a page appears
final class ClipMover: Mover {
    private let id: String, clip: Walls.Clip, bright: Double          // bright: what is left of the light, see Walls.dim
    private var film: Film?, still: CGImage?, first: CGImage?, size = (0, 0), began = false
    /// in low power nothing is read: what is there stays
    var rests = false
    init(_ w: String) { id = w; clip = Walls.clip(w) ?? Walls.Clip(); bright = 1 - Walls.dim(light: clip.light) }
    func frame(_ b: Board, k: Double, at t: Double, _ s: LivingSky.State) -> CGImage {
        let (W, H) = Walls.size(b), w = Int(Double(W) * k), h = Int(Double(H) * k)
        if size != (w, h) { size = (w, h); film = Film(Walls.video(id), from: clip.at, cover: size); first = clip.fade ? picture("first.jpg") : nil; still = nil; began = false }
        if !rests || began, let film, let p = film.frame(at: t), let im = ClipMover.image(p) {
            began = true
            let g = canvas(im), soft = min(0.8, film.long / 5), left = film.long - film.position          // at the end the beginning shows through, so it doesn't jump
            if let first, left < soft { g.setAlpha(min(1, max(0, 1 - left / soft))); g.draw(first, in: CGRect(x: 0, y: 0, width: w, height: h)) }
            return g.makeImage()!
        }
        if still == nil { still = picture("full.jpg") }
        return still ?? Glass.context(w, h).makeImage()!
    }
    private func picture(_ file: String) -> CGImage? { Glass.load("\(Walls.photos)/\(id)/\(file)").flatMap { canvas($0).makeImage() } }
    /// over the whole deck and as dark as Walls.make makes it
    private func canvas(_ im: CGImage) -> CGContext {
        let g = Glass.context(size.0, size.1), W = Double(size.0), H = Double(size.1), s = max(W / Double(im.width), H / Double(im.height)), same = abs(s - 1) < 0.004
        let w = Double(im.width) * (same ? 1 : s), h = Double(im.height) * (same ? 1 : s)
        g.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)); g.fill(CGRect(x: 0, y: 0, width: W, height: H))
        g.interpolationQuality = same ? .none : .medium; g.setAlpha(bright); g.draw(im, in: CGRect(x: ((W - w) / 2).rounded(), y: ((H - h) / 2).rounded(), width: w, height: h)); g.setAlpha(1)
        return g
    }
    private static func image(_ p: CVPixelBuffer) -> CGImage? {
        CVPixelBufferLockBaseAddress(p, .readOnly); defer { CVPixelBufferUnlockBaseAddress(p, .readOnly) }
        return CGContext(data: CVPixelBufferGetBaseAddress(p), width: CVPixelBufferGetWidth(p), height: CVPixelBufferGetHeight(p), bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(p), space: Glass.srgb,
                         bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage()
    }
}
