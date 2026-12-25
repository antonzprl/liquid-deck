// Your own screensavers: a picture or a video, spread over the whole deck. Each is a folder in my-savers/ in the data folder:
// still.jpg (the picture, or one frame of the video), video.mp4 (small, upright and without sound) and name.txt
import AVFoundation
import AppKit
import UniformTypeIdentifiers

enum OwnSavers {
    static let mark = "own:", longest = 600.0                    // seconds of a video that are kept
    static var dir: String { BASE + "/my-savers" }
    static func folder(_ kind: String) -> String? { kind.hasPrefix(mark) ? dir + "/" + kind.dropFirst(mark.count) : nil }
    static func exists(_ kind: String) -> Bool { folder(kind).map { FileManager.default.fileExists(atPath: $0 + "/still.jpg") } == true }
    static func video(_ kind: String) -> URL? { folder(kind).map { URL(fileURLWithPath: $0 + "/video.mp4") }.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil } }
    /// id and name, the oldest first
    static func all() -> [(String, String)] {
        ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasPrefix("saver-") && exists(mark + $0) }.sorted()
            .map { (mark + $0, (try? String(contentsOfFile: "\(dir)/\($0)/name.txt", encoding: .utf8)) ?? "Mine") }
    }
    static func thumb(_ kind: String) -> CGImage? {
        guard let p = folder(kind), let im = Glass.load(p + "/still.jpg") else { return nil }
        let g = Glass.context(256, 160), k = max(256 / CGFloat(im.width), 160 / CGFloat(im.height)), w = CGFloat(im.width) * k, h = CGFloat(im.height) * k
        g.interpolationQuality = .high; g.draw(im, in: CGRect(x: (256 - w) / 2, y: (160 - h) / 2, width: w, height: h)); return g.makeImage()
    }
    /// A copy, so it stays when the original moves. nil: not a picture or video this Mac can read
    static func add(_ url: URL) async -> String? {
        let id = "saver-\(Int(Date().timeIntervalSince1970 * 10))", tmp = "\(dir)/new-\(UUID().uuidString)", fm = FileManager.default
        for f in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] where f.hasPrefix("new-") { try? fm.removeItem(atPath: dir + "/" + f) }       // begun, but the app was quit
        do {
            try fm.createDirectory(atPath: tmp, withIntermediateDirectories: true)
            let out = URL(fileURLWithPath: tmp + "/video.mp4"), src = CGImageSourceCreateWithURL(url as CFURL, nil), still: CGImage?
            if let src, CGImageSourceGetCount(src) > 0 {
                if moves(src) { try await film(src, to: out); still = try await frame(out) } else { still = picture(src) }
            } else { try await shrink(url, to: out); still = try await frame(out) }
            guard let still else { throw CocoaError(.fileReadCorruptFile) }
            try Data(Painter.jpeg(still, 0.92)).write(to: URL(fileURLWithPath: tmp + "/still.jpg"))
            try String(url.deletingPathExtension().lastPathComponent.prefix(24)).write(toFile: tmp + "/name.txt", atomically: true, encoding: .utf8)
            try fm.moveItem(atPath: tmp, toPath: "\(dir)/\(id)")
            return mark + id
        } catch {
            let e = error as NSError; log("own screensaver: cannot be read, \(e.domain) \(e.code)")       // never the text: it can name the file
            try? fm.removeItem(atPath: tmp); return nil
        }
    }
    /// to the Trash, so it can come back
    static func forget(_ kind: String) {
        guard let p = folder(kind) else { return }
        if FAKE != nil { try? FileManager.default.removeItem(atPath: p) } else { try? FileManager.default.trashItem(at: URL(fileURLWithPath: p), resultingItemURL: nil) }
    }

    // ---------- reading files ----------
    private static func picture(_ s: CGImageSource) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 2560] as CFDictionary)
    }
    /// an animated picture. Other files hold several pictures too, a photo with its preview for example
    static func moves(_ s: CGImageSource) -> Bool {
        guard CGImageSourceGetCount(s) > 1, let t = (CGImageSourceGetType(s) as String?).flatMap({ UTType($0) }) else { return false }
        return t == .gif || t == .png || t == .webP
    }
    /// the video alone: upright, without sound, at most as big as Full HD. One with more pictures a second than `most` keeps every second one
    static func shrink(_ url: URL, to out: URL, most fps: Float = 1000) async throws {
        let file = AVURLAsset(url: url); defer { withExtendedLifetime(file) {} }          // a track doesn't keep its file: without this nothing can be read
        let c = AVMutableComposition()
        guard let v = try await file.loadTracks(withMediaType: .video).first,
              let t = c.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw CocoaError(.fileReadCorruptFile) }
        let (all, turn, size) = try await v.load(.timeRange, .preferredTransform, .naturalSize)
        try t.insertTimeRange(CMTimeRange(start: all.start, duration: min(all.duration, CMTime(seconds: longest, preferredTimescale: 600))), of: v, at: .zero); t.preferredTransform = turn
        c.naturalSize = CGRect(origin: .zero, size: size).applying(turn).size           // a phone saves upright videos lying down: without this they are cut off
        guard let s = AVAssetExportSession(asset: c, presetName: AVAssetExportPreset1920x1080) else { throw CocoaError(.featureUnsupported) }
        var how = try await AVVideoComposition.Configuration(for: c); let rate = try await v.load(.nominalFrameRate)
        if rate > fps + 1 { how.frameDuration = CMTime(seconds: Double(((rate - 0.5) / fps).rounded(.up) / rate), preferredTimescale: 60000); how.sourceTrackIDForFrameTiming = kCMPersistentTrackID_Invalid }          // without the last one the length of a frame is ignored
        s.videoComposition = AVVideoComposition(configuration: how)
        try await s.export(to: out, as: .mp4)
    }
    /// an animated picture as a video. A short one is repeated, so it doesn't have to start over all the time
    static func film(_ s: CGImageSource, to out: URL) async throws {
        guard let first = picture(s) else { throw CocoaError(.fileReadCorruptFile) }
        let k = min(1, 1920 / Double(max(first.width, first.height))), w = max(2, Int(Double(first.width) * k) / 2 * 2), h = max(2, Int(Double(first.height) * k) / 2 * 2), n = CGImageSourceGetCount(s)
        let waits = (0..<n).map { i -> Double in
            let p = CGImageSourceCopyPropertiesAtIndex(s, i, nil) as? [CFString: Any] ?? [:]
            let d = [(kCGImagePropertyGIFDictionary, kCGImagePropertyGIFUnclampedDelayTime), (kCGImagePropertyPNGDictionary, kCGImagePropertyAPNGUnclampedDelayTime), (kCGImagePropertyWebPDictionary, kCGImagePropertyWebPUnclampedDelayTime)]
                .lazy.compactMap { ((p[$0.0] as? [CFString: Any])?[$0.1] as? NSNumber)?.doubleValue }.first ?? 0.1
            return d < 0.011 ? 0.1 : d                        // as browsers do it
        }
        let once = waits.reduce(0, +), writer = try AVAssetWriter(outputURL: out, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h])
        let to = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
        writer.add(input); guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero); var at = 0.0
        repeat {
            for i in 0..<n where at < longest {
                while !input.isReadyForMoreMediaData { guard writer.status == .writing else { throw writer.error ?? CocoaError(.fileWriteUnknown) }; try await Task.sleep(nanoseconds: 2_000_000) }
                let ok = autoreleasepool { () -> Bool in
                    var b: CVPixelBuffer?; guard let pool = to.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &b) == kCVReturnSuccess, let b, let im = CGImageSourceCreateImageAtIndex(s, i, nil) else { return false }
                    CVPixelBufferLockBaseAddress(b, []); defer { CVPixelBufferUnlockBaseAddress(b, []) }
                    guard let g = CGContext(data: CVPixelBufferGetBaseAddress(b), width: w, height: h, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b), space: Glass.srgb, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return false }
                    let r = CGRect(x: 0, y: 0, width: w, height: h); g.setFillColor(CGColor(gray: 0, alpha: 1)); g.fill(r); g.interpolationQuality = .high; g.draw(im, in: r)
                    return to.append(b, withPresentationTime: CMTime(seconds: at, preferredTimescale: 6000))
                }
                guard ok else { throw writer.error ?? CocoaError(.fileReadCorruptFile) }
                at += waits[i]
            }
        } while at + once <= 8
        input.markAsFinished(); writer.endSession(atSourceTime: CMTime(seconds: at, preferredTimescale: 6000)); await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }
    /// one frame for the settings and low power: not the very first, many videos begin in black
    private static func frame(_ url: URL) async throws -> CGImage {
        let a = AVURLAsset(url: url), g = AVAssetImageGenerator(asset: a), d = try await a.load(.duration).seconds
        g.requestedTimeToleranceBefore = CMTime(seconds: 1, preferredTimescale: 600); g.requestedTimeToleranceAfter = g.requestedTimeToleranceBefore
        return try await g.image(at: CMTime(seconds: min(2, d / 3), preferredTimescale: 600)).image
    }
}

/// Reads a video frame by frame, over and over. Without a player: that would keep the Mac's display on. Always on the same thread
final class Film {
    private let asset: AVURLAsset
    private var track: AVAssetTrack?, skip: Double
    private(set) var long = 0.0
    /// the second of the video that was asked for last
    var position: Double { last - began }
    private var reader: AVAssetReader?, out: AVAssetReaderTrackOutput?
    private var next: CMSampleBuffer?, now: CVPixelBuffer?, began = 0.0, last = 0.0
    private let cover: (Int, Int)?
    private var size: [String: Any] = [:]
    /// from: where it begins the first time, afterwards it runs from the start. cover: the frames come just big enough to fill this; the decoder does that for nearly nothing
    init?(_ url: URL, from: Double = 0, cover: (Int, Int)? = nil) {
        skip = from; self.cover = cover; asset = AVURLAsset(url: url); let d = DispatchSemaphore(value: 0)
        Task.detached { [self] in
            track = try? await asset.loadTracks(withMediaType: .video).first; long = (try? await asset.load(.duration).seconds) ?? 0
            if let (w, h) = cover, let n = try? await track?.load(.naturalSize), n.width > 0, n.height > 0 {
                let k = min(1, max(Double(w) / n.width, Double(h) / n.height)); if k < 1 { size = [kCVPixelBufferWidthKey as String: Int((n.width * k).rounded(.up)), kCVPixelBufferHeightKey as String: Int((n.height * k).rounded(.up))] }
            }
            // in sRGB like all our pictures, or the video is darker than its own still picture
            if cover != nil { size[AVVideoColorPropertiesKey] = [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_IEC_sRGB, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2] }
            d.signal()
        }
        d.wait(); if track == nil || !(long > 0) { return nil }
    }
    private func open(_ t: Double) -> Bool {
        reader?.cancelReading(); next = nil; out = nil
        guard let track, let r = try? AVAssetReader(asset: asset) else { reader = nil; return false }
        let o = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferMetalCompatibilityKey as String: true].merging(size) { $1 })
        if skip > 0 { r.timeRange = CMTimeRange(start: CMTime(seconds: skip, preferredTimescale: 6000), duration: .positiveInfinity) }
        o.alwaysCopiesSampleData = false; r.add(o); guard r.startReading() else { reader = nil; return false }
        reader = r; out = o; began = t - skip; skip = 0; return true
    }
    /// the frame to show at a time that only ever grows. nil: it cannot be read
    func frame(at t: Double) -> CVPixelBuffer? {
        if t - last > 1 { began += t - last }               // it was paused: go on where it stopped, don't read everything in between
        last = t
        if reader == nil || t - began >= long, !open(t) { return now }
        while true {
            if next == nil { next = out?.copyNextSampleBuffer() }
            guard let n = next else { if reader?.status == .failed { reader = nil }; return now }       // the last one stays until it is over
            if now != nil, CMSampleBufferGetPresentationTimeStamp(n).seconds > t - began { return now }
            if let b = CMSampleBufferGetImageBuffer(n) { now = b }
            next = nil
        }
    }
}
