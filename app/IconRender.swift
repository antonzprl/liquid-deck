// Draws your own icons the way Apple's Icon Composer does. The numbers in the shader are measured: pictures made by Apple's
// tool of simple shapes on plain backgrounds, one setting at a time. All lengths are for a canvas of 1024.
import AppKit
import Metal
import MetalPerformanceShaders
import simd

/// what a layer looks like without its color, and how big it is
enum IconArt {
    struct Piece { let image: CGImage, box: CGRect }          // box: where it is on the canvas at its normal size, from the middle, y down
    private static var cache: [String: Piece] = [:]
    static let shapes: [(String, String)] = [("circle", "Circle"), ("square", "Rounded Square"), ("capsule", "Capsule"), ("ring", "Ring"), ("bar", "Bar"), ("triangle.fill", "Triangle"), ("hexagon.fill", "Hexagon"), ("seal.fill", "Seal"),
        ("star.fill", "Star"), ("heart.fill", "Heart"), ("drop.fill", "Drop"), ("cloud.fill", "Cloud"), ("moon.fill", "Moon"), ("bolt.fill", "Bolt"), ("shield.fill", "Shield"), ("bubble.fill", "Bubble")]
    static let weights: [(String, NSFont.Weight)] = [("light", .light), ("regular", .regular), ("medium", .medium), ("semibold", .semibold), ("bold", .bold), ("heavy", .heavy), ("black", .black)]

    /// px: how many pixels its longer side gets
    static func piece(_ l: IconLayer, _ px: CGFloat) -> Piece? {
        if l.kind == "picture", let b = piece(l, sized: 64)?.box, let s = whole[l.content], s / max(b.width, b.height) > 1.3 { return piece(l, sized: min(1536, px * s / max(b.width, b.height))) }
        return piece(l, sized: px)
    }
    private static var whole: [String: CGFloat] = [:]         // the longer side of a picture with what is empty around it
    private static func piece(_ l: IconLayer, sized px: CGFloat) -> Piece? {
        let n = [64, 128, 256, 512, 768, 1024, 1536].first { CGFloat($0) >= px } ?? 1536, id = "\(l.kind)|\(l.content)|\(l.weight ?? "")|\(n)"
        if let c = cache[id] { return c }
        guard let p = make(l, n) else { return nil }
        if cache.count > 160 { cache = [:] }
        cache[id] = p; return p
    }
    static func box(_ l: IconLayer) -> CGRect { piece(l, 256)?.box ?? CGRect(x: -100, y: -100, width: 200, height: 200) }
    /// apps may have a new icon
    static func forget() { cache = cache.filter { !$0.key.hasPrefix("app|") } }

    private static func make(_ l: IconLayer, _ n: Int) -> Piece? {
        switch l.kind {
        case "picture":
            guard let i = NSImage(contentsOfFile: Icons.dir + "/art/" + l.content) else { return nil }
            var s = i.size; if let r = i.representations.first as? NSBitmapImageRep { s = NSSize(width: r.pixelsWide, height: r.pixelsHigh) }        // a point is a pixel, whatever the file says about its resolution
            whole[l.content] = max(s.width, s.height)
            return cut(size: s, n, normal: nil) { i.draw(in: NSRect(origin: .zero, size: $0)) }
        case "app": return Apps.shared.image(l.content).flatMap { im in
            let m = CGFloat(im.width) * (1 - Apps.body) / 2, s = CGFloat(im.width) - 2 * m
            return im.cropping(to: CGRect(x: m, y: m, width: s, height: s)).map { Piece(image: $0, box: CGRect(x: -320, y: -320, width: 640, height: 640)) } }
        case "text", "emoji":
            let t = l.content.isEmpty ? " " : l.content, w = weights.first { $0.0 == (l.weight ?? "bold") }?.1 ?? .bold, base = NSFont.systemFont(ofSize: 200, weight: w)
            let f = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 200) } ?? base
            let a = NSAttributedString(string: t, attributes: [.font: l.kind == "emoji" ? NSFont.systemFont(ofSize: 200) : f, .foregroundColor: NSColor.white]), s = a.size()
            return cut(size: NSSize(width: s.width + 80, height: s.height + 80), n, normal: l.kind == "emoji" ? 600 : t.count == 1 ? 480 : 640) { r in
                let c = NSGraphicsContext.current!.cgContext; c.scaleBy(x: r.width / (s.width + 80), y: r.height / (s.height + 80)); a.draw(at: NSPoint(x: 40, y: 40)) }
        case "shape" where ["circle", "square", "capsule", "ring", "bar"].contains(l.content):
            let s = l.content == "capsule" ? CGSize(width: 600, height: 340) : l.content == "bar" ? CGSize(width: 600, height: 110) : CGSize(width: 560, height: 560)
            return cut(size: s, n, normal: s.width) { r in
                let c = NSGraphicsContext.current!.cgContext, z = CGRect(origin: .zero, size: r); c.setFillColor(.white)
                if l.content == "ring" { c.addEllipse(in: z); c.addEllipse(in: z.insetBy(dx: z.width * 0.17, dy: z.width * 0.17)); c.fillPath(using: .evenOdd) }
                else { c.addPath(l.content == "circle" ? CGPath(ellipseIn: z, transform: nil) : outline(z, l.content == "square" ? z.width * 0.26 : z.height / 2)); c.fillPath() }
            }
        default:
            if l.content == "claude" { return cut(size: NSSize(width: 100, height: 100), n, normal: 560) { r in
                let c = NSGraphicsContext.current!.cgContext; c.setStrokeColor(.white); c.setLineWidth(r.width * 0.087); c.setLineCap(.round); c.addPath(ClaudeMark().path(in: CGRect(origin: .zero, size: r)).cgPath); c.strokePath() } }
            guard let i = NSImage(systemSymbolName: l.content, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 200, weight: .semibold).applying(.init(paletteColors: [.white]))) else { return nil }
            return cut(size: i.size, n, normal: 560) { i.draw(in: NSRect(origin: .zero, size: $0)) }
        }
    }
    /// draws it and cuts away what is empty around it. normal: how long its longer side is on the canvas, nil = as big as it was drawn
    private static func cut(size s: NSSize, _ n: Int, normal: CGFloat?, _ draw: (NSSize) -> Void) -> Piece? {
        guard s.width > 0, s.height > 0 else { return nil }
        let k = CGFloat(n) / max(s.width, s.height), W = max(1, Int((s.width * k).rounded(.up))), H = max(1, Int((s.height * k).rounded(.up))), g = Glass.context(W, H)
        g.clear(CGRect(x: 0, y: 0, width: W, height: H))
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: false)
        draw(NSSize(width: s.width * k, height: s.height * k)); NSGraphicsContext.restoreGraphicsState()
        guard let raw = g.data else { return nil }
        let p = raw.bindMemory(to: UInt8.self, capacity: g.bytesPerRow * H), row = g.bytesPerRow
        var x0 = W, y0 = H, x1 = -1, y1 = -1
        for y in 0..<H { for x in 0..<W where p[y * row + x * 4 + 3] > 2 { if x < x0 { x0 = x }; if x > x1 { x1 = x }; if y < y0 { y0 = y }; y1 = y } }
        guard x1 >= x0, let im = g.makeImage()?.cropping(to: CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1)) else { return nil }
        let w = CGFloat(im.width), h = CGFloat(im.height)
        if let normal { let z = normal / max(w, h); return Piece(image: im, box: CGRect(x: -w * z / 2, y: -h * z / 2, width: w * z, height: h * z)) }
        return Piece(image: im, box: CGRect(x: CGFloat(x0) / k - s.width / 2, y: CGFloat(y0) / k - s.height / 2, width: w / k, height: h / k))
    }
}

final class IconRender {
    static let shared = IconRender()
    static let version = 2                                    // counts up when pictures made earlier have to be made again
    static let blends = ["normal", "multiply", "screen", "overlay", "darken", "lighten", "hard-light", "soft-light", "plus-darker", "plus-lighter"]
    private struct Uniforms {
        var box = SIMD4<Float>(), tint = SIMD4<Float>(), glass = SIMD4<Float>(), shade = SIMD4<Float>()         // glass: clear, blur, light, mixed; shade: how strong, colored, opacity, unit
        var mode = SIMD4<Int32>()                                                                              // style, blend, flipped, step
    }
    private let device: MTLDevice?, queue: MTLCommandQueue?
    private var pipes: [String: MTLComputePipelineState] = [:]
    private var outlines: [Int: MTLTexture] = [:]
    private(set) var time = 0.0                               // of the last picture
    private init() {
        device = Render.shared?.device ?? MTLCreateSystemDefaultDevice(); queue = device?.makeCommandQueue()
        guard let device else { return }
        do {
            let l = try device.makeLibrary(source: IconRender.shader, options: nil)
            for n in ["seed", "flood", "slope", "plate", "lay", "finish"] { pipes[n] = try l.makeComputePipelineState(n, device) }
        } catch { log("icons: \(error)"); pipes = [:] }
    }

    /// the icon as a square without its outline. Without a background where the glass shines through
    func picture(_ i: Icon, _ n: Int) -> CGImage? {
        let t0 = Date(); defer { time = -t0.timeIntervalSinceNow }
        let u = CGFloat(n) / 1024, style = i.worn, bright = !i.glass && IconRender.luma(i.back) > 0.6
        let back = style == .dark ? i.dark ?? IconRender.night : style == .tinted ? Fill("gradient", IconRender.times(i.tint, 0.237), IconRender.times(i.tint, 0.105)) : i.back
        let groups = i.parts.reversed().filter { !$0.hidden }.compactMap { p in sheet(p, i, n, bright) }
        guard let device, let queue, pipes.count == 6, let b = queue.makeCommandBuffer() else { return flat(i.onGlass ? nil : back, groups, n) }
        func texture(_ f: MTLPixelFormat, _ cpu: Bool = false) -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: n, height: n, mipmapped: false); d.usage = [.shaderRead, .shaderWrite]; d.storageMode = cpu ? (device.hasUnifiedMemory ? .shared : .managed) : .private
            return device.makeTexture(descriptor: d)!
        }
        func load(_ c: CGContext) -> MTLTexture { let t = texture(.rgba8Unorm, true); t.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0, withBytes: c.data!, bytesPerRow: c.bytesPerRow); return t }
        func run(_ name: String, _ t: [MTLTexture?], _ v: Uniforms) {
            let e = b.makeComputeCommandEncoder()!, p = pipes[name]!; var v = v
            e.setComputePipelineState(p); for (k, x) in t.enumerated() { e.setTexture(x, index: k) }; e.setBytes(&v, length: MemoryLayout<Uniforms>.stride, index: 0)
            let w = p.threadExecutionWidth, h = p.maxTotalThreadsPerThreadgroup / w
            e.dispatchThreadgroups(MTLSize(width: (n + w - 1) / w, height: (n + h - 1) / h, depth: 1), threadsPerThreadgroup: MTLSize(width: w, height: h, depth: 1)); e.endEncoding()
        }
        /// for every pixel, how far away the edge of a shape is, and in which direction
        func edges(_ shape: MTLTexture) -> MTLTexture {
            var a = texture(.rg32Float), z = texture(.rg32Float), v = Uniforms(); v.shade.w = Float(u)
            run("seed", [shape, a], v)
            var s = 1; while CGFloat(s) < 128 * u { s *= 2 }
            var steps: [Int] = []; while s >= 1 { steps.append(s); s /= 2 }
            for s in steps + [1] { v.mode.w = Int32(s); run("flood", [a, z], v); swap(&a, &z) }
            let o = texture(.rgba16Float); run("slope", [a, shape, o], v); return o
        }
        func blurred(_ t: MTLTexture, _ sigma: CGFloat, _ edge: MPSImageEdgeMode) -> MTLTexture {
            let o = texture(.rgba16Float), k = MPSImageGaussianBlur(device: device, sigma: Float(max(0.3, sigma))); k.edgeMode = edge
            k.encode(commandBuffer: b, sourceTexture: t, destinationTexture: o); return o
        }
        var now = texture(.rgba16Float), v = Uniforms(); v.shade.w = Float(u)
        if i.onGlass { v.mode.x = -1; run("plate", [load(clean(n)), nil, now], v) }
        else {
            let g = clean(n); IconRender.paint(back, CGRect(x: 0, y: 0, width: n, height: n), g, whole: true)
            let o = clean(n); o.setFillColor(.white); o.addPath(outline(CGRect(x: 0, y: 0, width: n, height: n), CGFloat(n) * GlassLook().round / 2)); o.fillPath()
            let e = outlines[n] ?? edges(load(o)); if outlines[n] == nil { if outlines.count > 4 { outlines = [:] }; outlines[n] = e }
            run("plate", [load(g), e, now], v)
        }
        for s in groups {
            let p = s.part, art = load(s.art), shape = load(s.shape), next = texture(.rgba16Float)
            var w = Uniforms()
            w.box = SIMD4(Float(s.box.minX), Float(s.box.minY), Float(max(1, s.box.width)), Float(max(1, s.box.height)))
            w.glass = SIMD4(Float(p.clear), Float(p.blur), p.light ? 1 : 0, s.share == nil ? 0 : 1)
            w.shade = SIMD4(p.shadow == "none" ? 0 : Float(p.depth), p.shadow == "color" ? 1 : 0, Float(p.opacity), Float(u))
            let c = IconRender.rgb(i.tint); w.tint = SIMD4(Float(c[0]), Float(c[1]), Float(c[2]), 1)
            let blend = p.blend == "normal" && p.layers.count == 1 ? p.layers[0].blend : p.blend
            w.mode = SIMD4(style == .clear ? 1 : style == .tinted ? 2 : 0, Int32(IconRender.blends.firstIndex(of: blend) ?? 0), bright && (style == .clear || style == .tinted) ? 1 : 0, 0)
            run("lay", [now, p.blur > 0 ? blurred(now, 60 * p.blur * u, .clamp) : now, art, shape, s.share.map(load) ?? shape, edges(shape), p.shadow == "none" ? art : blurred(art, 20.5 * u, .zero), next], w)
            now = next
        }
        let out = texture(.rgba8Unorm, true); run("finish", [now, out], v)
        if !device.hasUnifiedMemory, let e = b.makeBlitCommandEncoder() { e.synchronize(resource: out); e.endEncoding() }
        b.commit(); b.waitUntilCompleted()
        let g = clean(n); out.getBytes(g.data!, bytesPerRow: g.bytesPerRow, from: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0)
        return g.makeImage()
    }
    /// the icon in its outline with the room around it that Apple's icons have, so it can be used like the icon of an app. n: with that room
    func framed(_ i: Icon, _ n: Int, fine: Bool = true) -> CGImage? {
        let s = CGFloat(n) * Apps.body
        guard let im = picture(i, fine ? max(824, Int(s)) : Int(s)) else { return nil }
        let g = clean(n), r = CGRect(x: (CGFloat(n) - s) / 2, y: (CGFloat(n) - s) / 2, width: s, height: s)
        g.addPath(outline(r, s / 2 * GlassLook().round)); g.clip(); g.interpolationQuality = .high; g.draw(im, in: r)
        return g.makeImage()
    }

    // ---------- the flat pictures of a group ----------
    private struct Sheet { let part: IconPart, art, shape: CGContext, share: CGContext?, box: CGRect }          // shape: its glass; share: how much of the front is glass, if not all of it
    private func clean(_ n: Int) -> CGContext { let c = Glass.context(n, n); c.clear(CGRect(x: 0, y: 0, width: n, height: n)); c.interpolationQuality = .high; return c }
    /// where a layer is on the canvas, y down
    static func rect(_ l: IconLayer, _ p: IconPart) -> CGRect {
        let b = IconArt.box(l), s = l.scale * p.scale, x = 512 + p.x + l.x * p.scale, y = 512 + p.y + l.y * p.scale
        return CGRect(x: x + b.minX * s, y: y + b.minY * s, width: b.width * s, height: b.height * s)
    }
    private func sheet(_ p: IconPart, _ i: Icon, _ n: Int, _ bright: Bool) -> Sheet? {
        let ls = p.layers.filter { !$0.hidden }, u = CGFloat(n) / 1024
        guard !ls.isEmpty else { return nil }
        let art = clean(n), shape = clean(n), mixed = Set(ls.map(\.glass)).count > 1, share = mixed ? clean(n) : nil
        var box = CGRect.null
        for l in ls.reversed() {
            let r = IconRender.rect(l, p); if l.glass { box = box.union(r) }
            let f = CGRect(x: r.minX * u, y: (1024 - r.maxY) * u, width: r.width * u, height: r.height * u)
            guard let im = IconArt.piece(l, max(f.width, f.height))?.image else { continue }
            func put(_ c: CGContext, _ color: (CGContext) -> Void) { c.beginTransparencyLayer(in: f.insetBy(dx: -2, dy: -2), auxiliaryInfo: nil); c.draw(im, in: f); c.setBlendMode(.sourceIn); color(c); c.endTransparencyLayer() }
            let fill = IconRender.fill(l, i)
            art.saveGState(); art.setAlpha(l.opacity); if ls.count > 1 { art.setBlendMode(IconRender.mode(l.blend)) }
            if fill.kind == "own" { art.draw(im, in: f) }
            else if i.worn == .dark, l.dark == nil, fill != l.fill, fill == i.back { put(art) { IconRender.paint(fill, CGRect(x: 0, y: 0, width: n, height: n), $0, whole: true) } }
            else { put(art) { IconRender.paint(fill, f, $0) } }
            art.restoreGState()
            if l.glass { put(shape) { $0.setFillColor(.white); $0.fill(f.insetBy(dx: -2, dy: -2)) } }
            if let share { put(share) { $0.setFillColor(l.glass ? .white : .black); $0.fill(f.insetBy(dx: -2, dy: -2)) } }
        }
        return Sheet(part: p, art: art, shape: shape, share: share, box: box.isNull ? CGRect(x: 0, y: 0, width: n, height: n) : CGRect(x: box.minX * u, y: box.minY * u, width: box.width * u, height: box.height * u))
    }
    static let day = Fill("gradient", "#ffffff", "#ececec"), night = Fill("gradient", "#313131", "#141414")        // Apple's own backgrounds
    /// the colors a layer has in the style the icon wears
    static func fill(_ l: IconLayer, _ i: Icon) -> Fill { i.worn != .dark ? l.fill : l.dark ?? (i.dark == nil && !i.glass ? night(l.fill, i.back) : nil) ?? l.fill }
    /// Dark: white takes the color the background had, as Apple does it. Black would be lost, it turns white
    private static func night(_ f: Fill, _ back: Fill) -> Fill? {
        guard f.kind == "color" else { return nil }
        let c = rgb(f.a), b = luma(back)
        if c.min()! > 0.93, b > 0.25, b < 0.93 { return back }
        return c.max()! < 0.2 && b > 0.6 ? Fill("color", "#ffffff") : nil
    }
    private static func mode(_ b: String) -> CGBlendMode {
        ["multiply": .multiply, "screen": .screen, "overlay": .overlay, "darken": .darken, "lighten": .lighten, "hard-light": .hardLight, "soft-light": .softLight, "plus-darker": .plusDarker, "plus-lighter": .plusLighter][b] ?? .normal
    }
    static func rgb(_ h: String) -> [Double] { let v = h.dropFirst(); return stride(from: 0, to: 6, by: 2).map { k in v.count >= 6 ? Double(Int(v.dropFirst(k).prefix(2), radix: 16) ?? 0) / 255 : 0 } }
    static func hex(_ c: [Double]) -> String { "#" + c.map { String(format: "%02x", Int((max(0, min(1, $0)) * 255).rounded())) }.joined() }
    static func alpha(_ h: String) -> Double { h.count == 9 ? Double(Int(h.suffix(2), radix: 16) ?? 255) / 255 : 1 }
    private static func times(_ h: String, _ k: Double) -> String { hex(rgb(h).map { $0 * k }) }
    private static func color(_ c: [Double], _ a: Double) -> CGColor { CGColor(srgbRed: c[0], green: c[1], blue: c[2], alpha: a) }
    static func luma(_ f: Fill) -> Double { func l(_ h: String) -> Double { let c = rgb(h); return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2] }; return f.kind == "gradient" ? (l(f.a) + l(f.b)) / 2 : l(f.a) }
    /// fills a rectangle; y goes up in c, down in the fill. whole: the background, whose gradients start and end a tenth inside; those of layers start and end softly
    static func paint(_ f: Fill, _ r: CGRect, _ c: CGContext, whole: Bool = false) {
        let a = rgb(f.a), aa = alpha(f.a)
        guard f.kind == "soft" || f.kind == "gradient" else { c.setFillColor(color(a, aa)); c.fill(r.insetBy(dx: -2, dy: -2)); return }
        var cs: [CGColor] = [], at: [CGFloat] = [], from = f.from, to = f.to
        if f.kind == "soft" {
            from = [0.5, 0]; to = [0.5, 1]
            for k in 0...6 { let t = Double(k) / 6, m = 0.215 * (1 - t * t * (3 - 2 * t)); cs.append(color(a.map { $0 + (1 - $0) * m }, aa)); at.append(0.75 * t) }
        } else {
            let b = rgb(f.b), ba = alpha(f.b)
            if whole { cs = [color(a, aa), color(b, ba)]; at = [0, 1]; from = from.map { 0.1 + 0.8 * $0 }; to = to.map { 0.1 + 0.8 * $0 } }
            else { for k in 0...8 { let t = Double(k) / 8, m = t * t * (3 - 2 * t); cs.append(color((0..<3).map { a[$0] + (b[$0] - a[$0]) * m }, aa + (ba - aa) * m)); at.append(t) } }
        }
        func p(_ v: [Double]) -> CGPoint { CGPoint(x: r.minX + v[0] * r.width, y: r.maxY - v[1] * r.height) }
        guard let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: cs as CFArray, locations: at) else { return }
        c.drawLinearGradient(g, start: p(from), end: p(to), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    /// a Mac without Metal: the same without glass
    private func flat(_ back: Fill?, _ gs: [Sheet], _ n: Int) -> CGImage? {
        let c = clean(n), r = CGRect(x: 0, y: 0, width: n, height: n)
        if let back { IconRender.paint(back, r, c, whole: true) }
        for s in gs { if let im = s.art.makeImage() { c.saveGState(); c.setAlpha(s.part.opacity * (1 - 0.4 * s.part.clear)); c.draw(im, in: r); c.restoreGState() } }
        return c.makeImage()
    }

    // ---------- on the graphics chip ----------
    // Everything in the values pictures are saved with (sRGB), as Apple does it, and already multiplied with their opacity.
    static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct U { float4 box, tint, glass, shade; int4 mode; };
    constexpr sampler smooth_(coord::pixel, filter::linear, address::clamp_to_edge);
    static float at(texture2d<float> t, int2 p) { int2 m = int2(t.get_width(), t.get_height()) - 1; return any(p < 0) || any(p > m) ? 0 : t.read(uint2(p)).a; }

    // the pixels on the edge remember where exactly it runs through them
    kernel void seed(texture2d<float> shape [[texture(0)]], texture2d<float, access::write> o [[texture(1)]], uint2 g [[thread_position_in_grid]]) {
        if (g.x >= o.get_width() || g.y >= o.get_height()) return;
        int2 p = int2(g); float a = at(shape, p); bool in = a >= 0.5, whole = a < 0.02 || a > 0.98, edge = false;
        const int2 next[4] = {int2(1, 0), int2(-1, 0), int2(0, 1), int2(0, -1)};
        for (int k = 0; k < 4; k++) { float b = at(shape, p + next[k]); edge |= (b >= 0.5) != in && !(whole && b > 0.02 && b < 0.98); }       // next to a half covered pixel only that one knows where the edge is
        if (!edge) { o.write(float4(-1e5), g); return; }
        float2 n = 0; for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) n += float2(x, y) * at(shape, p + int2(x, y)) * (x == 0 || y == 0 ? 2 : 1);
        n = length(n) > 1e-4 ? normalize(n) : float2(0);
        o.write(float4(float2(g) + 0.5 - n * (a - 0.5), 0, 0), g);
    }
    kernel void flood(texture2d<float> i [[texture(0)]], texture2d<float, access::write> o [[texture(1)]], constant U &u [[buffer(0)]], uint2 g [[thread_position_in_grid]]) {
        if (g.x >= o.get_width() || g.y >= o.get_height()) return;
        float2 c = float2(g) + 0.5, best = i.read(g).xy; float d = distance_squared(best, c); int2 m = int2(i.get_width(), i.get_height()) - 1;
        for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
            int2 q = int2(g) + int2(x, y) * u.mode.w; if (any(q < 0) || any(q > m)) continue;
            float2 s = i.read(uint2(q)).xy; float e = distance_squared(s, c); if (e < d) { d = e; best = s; }
        }
        o.write(float4(best, 0, 0), g);
    }
    // The direction comes from how the distance changes around a pixel. Straight from the nearest pixel of the edge it jumps, and the light gets tiny hairs.
    static float deep(texture2d<float> i, texture2d<float> shape, int2 p) {
        int2 q = clamp(p, int2(0), int2(i.get_width(), i.get_height()) - 1); float d = distance(i.read(uint2(q)).xy, float2(q) + 0.5);
        return (at(shape, q) >= 0.5 ? d : -d) - length(float2(p - q));
    }
    kernel void slope(texture2d<float> i [[texture(0)]], texture2d<float> shape [[texture(1)]], texture2d<float, access::write> o [[texture(2)]], constant U &u [[buffer(0)]], uint2 g [[thread_position_in_grid]]) {
        if (g.x >= o.get_width() || g.y >= o.get_height()) return;
        float2 v = i.read(g).xy - float2(g) - 0.5, n = 0; int2 p = int2(g); int r = max(1, int(round(4 * u.shade.w)));
        for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) if (x != 0 || y != 0) n -= float2(x, y) * deep(i, shape, p + int2(x, y) * r) * (x == 0 || y == 0 ? 2 : 1);
        n = length(n) > 0.8 * r ? normalize(n) : length(v) > 1e-4 ? normalize(v) : float2(0);
        o.write(float4(length(v), n, 0), g);
    }
    // the light comes from the top left
    constant float2 LIGHT = float2(-0.70711, -0.70711);

    // the background and the light along the outline of the icon
    kernel void plate(texture2d<float> back [[texture(0)]], texture2d<float> edge [[texture(1)]], texture2d<float, access::write> o [[texture(2)]], constant U &u [[buffer(0)]], uint2 g [[thread_position_in_grid]]) {
        if (g.x >= o.get_width() || g.y >= o.get_height()) return;
        float4 c = back.read(g);
        if (u.mode.x >= 0) {
            float3 e = edge.read(g).xyz; float d = e.x, k = dot(e.yz, LIGHT);
            float a = 0.0706 + (k > 0 ? 0.592 * pow(k, 1.25) : 0.4 * pow(-k, 1.94));
            c.rgb += a * max(0.0, 1 - d / (21.5 * u.shade.w)) * pow(max(0.0, 1 - c.rgb), 0.85);
        }
        o.write(c, g);
    }
    static float3 mixed(int m, float3 b, float3 s) {
        switch (m) {
        case 1: return b * s;
        case 2: return b + s - b * s;
        case 3: return select(1 - 2 * (1 - b) * (1 - s), 2 * b * s, b < 0.5);
        case 4: return min(b, s);
        case 5: return max(b, s);
        case 6: return select(1 - 2 * (1 - b) * (1 - s), 2 * b * s, s < 0.5);
        case 7: { float3 d = select(sqrt(b), ((16 * b - 12) * b + 4) * b, b <= 0.25); return select(b + (2 * s - 1) * (d - b), b - (1 - 2 * s) * b * (1 - b), s <= 0.5); }
        case 8: return max(0.0, b + s - 1);
        case 9: return min(1.0, b + s);
        default: return s;
        }
    }
    // how bright a color is: weighed in Display P3
    static float bright(float3 c) {
        float3 l = select(pow((c + 0.055) / 1.055, 2.4), c / 12.92, c <= 0.04045);
        l = float3(dot(l, float3(0.82246, 0.17754, 0)), dot(l, float3(0.03319, 0.96681, 0)), dot(l, float3(0.01708, 0.07240, 0.91052)));
        l = select(1.055 * pow(l, 1 / 2.4) - 0.055, l * 12.92, l <= 0.0031308);
        return dot(l, float3(0.2126, 0.7152, 0.0722));
    }
    // one group on top of what is there already
    kernel void lay(texture2d<float> now [[texture(0)]], texture2d<float> soft [[texture(1)]], texture2d<float> art [[texture(2)]], texture2d<float> shape [[texture(3)]], texture2d<float> share [[texture(4)]],
                    texture2d<float> edge [[texture(5)]], texture2d<float> shadow [[texture(6)]], texture2d<float, access::write> o [[texture(7)]], constant U &u [[buffer(0)]], uint2 g [[thread_position_in_grid]]) {
        if (g.x >= o.get_width() || g.y >= o.get_height()) return;
        float unit = u.shade.w, cover = shape.read(g).a, glass = u.glass.w > 0 ? share.read(g).r : 1; float2 here = float2(g) + 0.5;
        float4 a = art.read(g), below = mix(now.read(g), soft.read(g), cover * glass);
        if (u.mode.x > 0 && a.a > 0) {
            float l = bright(a.rgb / a.a); if (u.mode.z) l = 1 - l;
            a = u.mode.x == 1 ? float4(a.a * l) : float4(u.tint.rgb * (0.1 + 0.9 * l) * a.a, a.a);
        }
        // its shadow falls down and to the right. It takes away light instead of covering what is there
        if (u.shade.x > 0) {
            float4 s = shadow.sample(smooth_, here - 16 * unit);
            if (s.a > 0) {
                bool own = u.shade.y > 0 && u.mode.x == 0; float3 c = own ? s.rgb / s.a : 0; float k = s.a * u.shade.x * u.shade.z * (own ? 0.5 : 0.1);
                float free = (1 - below.a) * k * (own ? 1 : 2);
                below = float4(max(0.0, below.rgb - (1 - c) * k * below.a) + c * free, below.a + free);
            }
        }
        float3 e = edge.read(g).xyz; float d = e.x / unit; float2 n = e.yz;
        // more and more see-through towards the bottom; near the edge the glass bends, and what is there comes from the other side
        if (u.glass.x > 0) {
            float t = saturate((here.y - u.box.y) / u.box.w), m = saturate(1 - d / 25.6), s = mix(t, 0.787 - 0.574 * t, m);
            float clear = smoothstep(0.0, 1.0, u.glass.x * s), thin = pow(m, 1.6) * saturate(u.glass.x * 50) * (n.y > 0 ? mix(0.1 + 0.17 * u.glass.x, 0.34, n.y) : (0.1 + 0.17 * u.glass.x) * (1 + n.y));
            a *= 1 - glass * cover * (1 - (1 - clear) * (1 - thin));
        }
        a *= u.shade.z;
        float3 c = a.rgb;
        if (u.mode.y > 0 && a.a > 0 && below.a > 0) c = mix(a.rgb, mixed(u.mode.y, saturate(below.rgb / below.a), a.rgb / a.a) * a.a, below.a);
        float4 r = float4(c + below.rgb * (1 - a.a), a.a + below.a * (1 - a.a));
        // light along the edge: a thin line a little inside it, and a soft glow
        if (u.glass.z > 0 && cover > 0) {
            float k = clamp(0.139 + 0.2157 * dot(n, LIGHT), 0.072, 0.341);
            float line = smoothstep(5.0, 7.5, d) * max(0.0, 1 - max(0.0, d - 7.5) * 0.0713) * (1 - smoothstep(17.6, 19.0, d));
            float l = (k * line + 0.0306 * exp(-d * d / 3364)) * cover * glass;
            r = float4(r.rgb + l * (u.mode.x == 2 ? u.tint.rgb : 1), r.a + l * (1 - r.a));
        }
        o.write(float4(min(r.rgb, r.a), r.a), g);
    }
    kernel void finish(texture2d<float> i [[texture(0)]], texture2d<float, access::write> o [[texture(1)]], uint2 g [[thread_position_in_grid]]) {
        if (g.x >= o.get_width() || g.y >= o.get_height()) return;
        float4 c = saturate(i.read(g)); o.write(float4(min(c.rgb, c.a), c.a), g);
    }
    """
}
private extension MTLLibrary {
    func makeComputePipelineState(_ name: String, _ d: MTLDevice) throws -> MTLComputePipelineState { try d.makeComputePipelineState(function: makeFunction(name: name)!) }
}
