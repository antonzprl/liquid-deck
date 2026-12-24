import AppKit
import AVFoundation

/// tests only: films our own window, for the moving picture in the README. Writes every frame as sharp as it is, ffmpeg makes it small
final class Record {
    private let out: AVAssetWriter, input: AVAssetWriterInput, fit: AVAssetWriterInputPixelBufferAdaptor, id: NSWindow
    private var go = true, last = 0.0; private(set) var frames = 0; private let done = DispatchSemaphore(value: 0)
    init?(_ w: NSWindow, _ path: String) {
        guard let p = Shot.of(w) else { return nil }
        try? FileManager.default.removeItem(atPath: path)
        guard let o = try? AVAssetWriter(outputURL: URL(fileURLWithPath: path), fileType: .mov) else { return nil }
        let width = p.width / 2 * 2, height = p.height / 2 * 2
        id = w; out = o; input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.proRes422, AVVideoWidthKey: width, AVVideoHeightKey: height])
        input.expectsMediaDataInRealTime = true
        fit = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height])
        out.add(input); guard out.startWriting() else { return nil }; out.startSession(atSourceTime: .zero)
        let start = CACurrentMediaTime()
        Thread.detachNewThread { [self] in          // beside the main thread, or the film would hold up what it shows
            while go {
                let t = CACurrentMediaTime() - start
                autoreleasepool {
                    var b: CVPixelBuffer?
                    guard input.isReadyForMoreMediaData, let pool = fit.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &b) == kCVReturnSuccess, let b, let i = Shot.of(id) else { return }
                    CVPixelBufferLockBaseAddress(b, [])
                    if let g = CGContext(data: CVPixelBufferGetBaseAddress(b), width: width, height: height, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b), space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
                        g.setFillColor(CGColor(gray: 0, alpha: 1)); g.fill(CGRect(x: 0, y: 0, width: width, height: height)); g.draw(i, in: CGRect(x: 0, y: 0, width: width, height: height))
                    }
                    CVPixelBufferUnlockBaseAddress(b, [])
                    if fit.append(b, withPresentationTime: CMTime(seconds: t, preferredTimescale: 6000)) { frames += 1; last = t }
                }
                Thread.sleep(forTimeInterval: max(0.001, 1 / 30 - (CACurrentMediaTime() - start - t)))
            }
            input.markAsFinished(); out.finishWriting { [self] in done.signal() }
        }
    }
    func stop() -> String { go = false; _ = done.wait(timeout: .now() + 20); return "\(frames) frames, \(String(format: "%.1f", last)) s, \(out.status == .completed ? "saved" : "failed \(out.error?.localizedDescription ?? "")")" }
}
