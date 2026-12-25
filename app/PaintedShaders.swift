// The shaders of the painted screensavers (Painted.swift). `back` paints the whole deck, `thing` one square lying on it. p is in key units, y goes down.
extension Painted {
    static let common = """
    #include <metal_stdlib>
    using namespace metal;
    struct Look { float2 size; float t, rise; float4 more; };
    struct Point { float4 at [[position]]; float2 uv; };
    vertex Point corner(uint i [[vertex_id]]) { float2 p = float2((i << 1) & 2, i & 2); return { float4(p * float2(2, -2) + float2(-1, 1), 0, 1), p }; }
    struct Thing { float4 at, x, y, z, color, deep; };
    struct Spot { float4 at [[position]]; float2 p; uint n [[flat]]; };              // p: from the middle, in key units
    vertex Spot square(uint i [[vertex_id]], uint n [[instance_id]], constant Look& u [[buffer(0)]], const device Thing* all [[buffer(1)]]) {
        float2 p = (float2(i & 1, i >> 1) * 2 - 1) * all[n].at.z * (1 + 1.6 * all[n].at.w), q = (all[n].at.xy + p) / u.size;
        return { float4(q * float2(2, -2) + float2(-1, 1), 0, 1), p, n };
    }
    constexpr sampler soft(filter::linear, mip_filter::linear, address::mirrored_repeat);
    constant float LOOP = 600, TAU = 6.2831853;
    float hash(float n) { return fract(sin(n * 127.1 + 11.7) * 43758.5453); }
    float hash(float2 p) { float3 q = fract(float3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
    float wrap(float a, float n) { return a - n * floor(a / n); }
    /// soft hills between 0 and 1, the same again after n in x
    float noise(float2 p, float n) {
        float2 i = floor(p), f = p - i; f = f * f * (3 - 2 * f); float a = wrap(i.x, n), b = wrap(i.x + 1, n);
        return mix(mix(hash(float2(a, i.y)), hash(float2(b, i.y)), f.x), mix(hash(float2(a, i.y + 1)), hash(float2(b, i.y + 1)), f.x), f.y);
    }
    float clouds(float2 p, float n) { return 0.52 * noise(p, n) + 0.27 * noise(p * 2 + 7.3, n * 2) + 0.14 * noise(p * 4 + 3.1, n * 4) + 0.07 * noise(p * 8 + 1.7, n * 8); }
    float turn(float n, float t) { return fract(n * t / LOOP) * TAU; }                        // n whole times round in a loop
    float grain(float2 p) { return (fract(sin(dot(p, float2(12.9898, 78.233))) * 43758.5453) - 0.5) / 255; }        // no bands in soft gradients
    float smax(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return max(a, b) + h * h * k * 0.25; }
    float smin(float a, float b, float k) { return -smax(-a, -b, k); }

    """
    static let source = ["blossoms": blossomsShader, "neon": neonShader, "pixels": pixelsShader, "clockwork": clockworkShader, "mosaic": mosaicShader]

    // ---------- Pixel Art over another one: each large pixel is the mean of what lies in it, in few colors mixed by dots ----------
    static let mosaicShader = """
    fragment float4 back(Point i [[stage_in]], constant Look& u [[buffer(0)]], texture2d<float> w [[texture(0)]]) {
        constexpr sampler s(filter::linear, address::clamp_to_edge);
        float g = u.more.x; float2 p = i.uv * u.size, cell = floor(p / g); if (hash(cell + 3) > u.rise * 1.02) return w.sample(s, i.uv);          // it comes pixel by pixel
        float3 c = 0; for (int y = 0; y < 4; y++) for (int x = 0; x < 4; x++) c += w.sample(s, (cell + (float2(x, y) + 0.5) / 4) * g / u.size).rgb; c /= 16;
        if (u.more.y > 0.5) {
            const float bayer[16] = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 }; int2 q = int2(cell) & 3; float d = (bayer[q.y * 4 + q.x] + 0.5) / 16 - 0.5;
            float l = dot(c, float3(0.30, 0.59, 0.11)); c = saturate(mix(float3(l), c, 1.18)); c = saturate(floor(c * 14 + 0.5 + d * 0.45) / 14);
        }
        return float4(c, 1);
    }
    """

    // ---------- Blossoms: dyes are two colors of a petal, its base, its pollen and the bark ----------
    static let blossomsShader = """
    fragment float4 back(Point i [[stage_in]], constant Look& u [[buffer(0)]], constant float4* dyes [[buffer(1)]], texture2d<float> w [[texture(0)]]) {
        float2 p = i.uv * u.size; float3 c = 0;
        // the wallpaper goes out of focus, so the petals stand in front of it
        float r = 7 * u.rise; for (int k = 0; k < 10; k++) { float a = 2.39996 * k, z = r * sqrt((k + 0.5) / 10); c += w.sample(soft, (p + z * float2(cos(a), sin(a))) / u.size, level(2.6 * u.rise)).rgb; }
        c /= 10; c *= 1 - u.more.x * u.rise;
        float2 q = p / u.size.y; float a = atan2(q.x + 0.3, q.y + 0.5);              // light from the top left, in a few wide beams
        float beam = 0.5 + 0.5 * sin(a * 9 + 0.6 * sin(turn(9, u.t))) * sin(a * 5.3 + 1.2 + 0.5 * sin(turn(7, u.t)));
        c += u.rise * mix(dyes[0].rgb, float3(1, 0.93, 0.82), 0.5) * (0.17 * beam * exp(-length(q) * 0.7) + 0.07 * exp(-length(q) * 1.6));
        return float4(saturate(c + grain(i.at.xy)), 1);
    }
    /// how far inside the outline of a petal a point lies: narrow below, round, with a small notch at the tip
    float outline(float2 q) {
        float s = saturate((q.y + 1) * 0.5), wide = 0.80 * pow(s, 0.62) * sqrt(max(0.0, 1 - pow(s, 5.0))) + 0.035;
        float notch = 0.98 - 0.26 * exp(-abs(q.x) * 9) - q.y; return min(min(wide - abs(q.x), notch), q.y + 1.0);
    }
    /// the same as a real distance: its slopes are very different, and edges would show steps
    float inside(float2 q) { float d = outline(q); float2 s = float2(outline(q + float2(0.015, 0)) - d, outline(q + float2(0, 0.015)) - d) / 0.015; return d / max(1.0, length(s)); }
    /// a curved leaf in space, hit by a ray straight from the front. The nearer of both places it goes through is seen
    float4 petal(float2 p, const device Thing& g, float soften, float cup) {
        float3x3 back = transpose(float3x3(g.x.xyz, g.y.xyz, g.z.xyz)); float3 o = back * float3(p, 0), d = back * float3(0, 0, 1);
        const float a = 0.42 * cup, b = 0.26 * cup; float A = a * d.x * d.x + b * d.y * d.y, B = 2 * (a * o.x * d.x + b * o.y * d.y) - d.z, C = a * o.x * o.x + b * o.y * o.y - o.z;
        float2 s; if (abs(A) < 1e-4) s = -C / B; else { float D = B * B - 4 * A * C; if (D < 0) return 0; D = sqrt(D); s = (float2(D, -D) - B) / (2 * A); if (s.x < s.y) s = s.yx; }
        float4 c = 0;
        for (int k = 0; k < 2; k++) {
            float3 q = o + s[k] * d, n = normalize(float3(2 * a * q.x, 2 * b * q.y, -1)); float face = dot(n, d); if (face < 0) n = -n;
            float e = inside(q.xy), seen = smoothstep(-soften, soften, e * max(abs(face), 0.2) - soften * 0.4); if (seen <= 0 || abs(q.z) > 1.5) continue;
            float3 m = float3x3(g.x.xyz, g.y.xyz, g.z.xyz) * n; const float3 l = normalize(float3(-0.55, -0.75, 0.62));
            float lit = dot(m, l), low = saturate((q.y + 1) * 0.5), vein = 0.5 + 0.5 * cos(q.x / (low + 0.22) * 21);
            float3 col = mix(g.deep.rgb, g.color.rgb, smoothstep(0.0, 0.52, low + 0.06 * vein * (1 - low)));
            col = mix(col, float3(1), 0.10 * smoothstep(0.16, 0.0, e) + 0.05 * vein * low);
            float light = 0.80 + 0.30 * max(lit, 0.0) + 0.10 * max(-lit, 0.0);                                                       // it lets light through, so its shade is pink, not grey
            col = col * light * mix(mix(g.deep.rgb, g.color.rgb, 0.45), float3(1), 0.35 + 0.65 * smoothstep(-0.5, 0.7, lit)) + 0.22 * pow(saturate(dot(reflect(-l, m), float3(0, 0, 1))), 10.0);
            float al = seen * 0.96; c.rgb += (1 - c.a) * al * col; c.a += (1 - c.a) * al; if (c.a > 0.93) break;
        }
        return c;
    }
    fragment float4 thing(Spot i [[stage_in]], constant Look& u [[buffer(0)]], constant float4* dyes [[buffer(1)]], const device Thing* all [[buffer(2)]]) {
        const device Thing& g = all[i.n]; float r = g.at.z, kind = g.x.w, px = 0.5 / r; float2 p = i.p / r; float4 c = 0;
        if (kind < 0.5) {
            if (g.at.w < 0.05) c = petal(p, g, px * 1.1, 1);
            else { // out of focus: seen from many places at once
                const int n = 26; for (int k = 0; k < n; k++) { float a = 2.39996 * k, z = g.at.w * sqrt((k + 0.5) / n); c += petal(p + z * float2(cos(a), sin(a)), g, g.at.w * 0.62, g.at.w > 0.15 ? 0.3 : 1) / n; }
            }
            c.rgb = mix(c.rgb, c.a * mix(g.deep.rgb, g.color.rgb, 0.6) * 0.8, g.color.a);
        } else if (kind < 1.5) {          // the middle of a flower: threads with pollen
            float2 q = float2(dot(p, g.x.xy), dot(p, g.y.xy)); float a = atan2(q.y, q.x) + g.y.w, l = length(q); const float n = 11; float k = floor(a / TAU * n), f = fract(a / TAU * n) - 0.5, long_ = 0.52 + 0.34 * hash(k + g.y.w * 9);
            float stem = smoothstep(px * 1.2, 0.0, abs(f) * TAU / n * l - 0.018) * step(l, long_) * step(0.1, l);
            float dot_ = smoothstep(0.10 + px, 0.10 - px, length(float2(f * TAU / n * l, l - long_)));
            float4 heart = float4(g.deep.rgb * 0.8, 1) * smoothstep(0.30, 0.05, l) * 0.8;
            c = heart; c = mix(c, float4(mix(g.deep.rgb, float3(1), 0.55), 1), stem * 0.8); c = mix(c, float4(g.color.rgb * (0.85 + 0.4 * saturate(-f - (l - long_) * 6)), 1), dot_);
        } else if (kind < 2.5) {          // a piece of the branch
            float3 m = g.z.xyz; float2 q = float2(dot(i.p, g.x.xy), dot(i.p, g.y.xy)); float along = clamp(q.x / m.z, -1.0, 1.0), wide = mix(m.x, m.y, along * 0.5 + 0.5);
            float l = length(float2(q.x - along * m.z, q.y)); float rough = noise(i.p * float2(0.35) + g.at.xy * 0.35, 1e5) - 0.5; float d = wide - l + rough * wide * 0.28;
            float3 n = float3(g.y.xy * q.y / max(wide, 0.1), 0); n.z = sqrt(max(0.0, 1 - dot(n, n))); float lit = saturate(dot(n, normalize(float3(-0.5, -0.8, 0.5))));
            float bark = noise(float2(dot(i.p + g.at.xy, g.x.xy) * 0.10, dot(i.p + g.at.xy, g.y.xy) * 0.9), 1e5);
            c = float4(mix(g.deep.rgb, g.color.rgb, 0.15 + 0.85 * lit) * (0.62 + 0.62 * bark) + 0.16 * pow(lit, 6.0), 1) * smoothstep(-0.4, 0.4, d);
        } else {                          // a bud
            float2 q = float2(dot(p, g.x.xy), dot(p, g.y.xy)); float s = (q.y + 1) * 0.5, wide = 0.62 * sqrt(max(0.0, sin(3.1416 * pow(saturate(1 - s), 0.75)))), d = wide - abs(q.x);
            float lit = saturate(0.55 - 0.7 * p.x - 0.5 * p.y); c = float4(mix(mix(g.deep.rgb, g.color.rgb, 0.45 + 0.4 * s), float3(0.36, 0.20, 0.16), smoothstep(0.30, 0.12, 1 - s)) * (0.55 + 0.6 * lit), 1) * smoothstep(-px, px, d);
        }
        return c * g.z.w;
    }
    """

    // ---------- Neon City: dyes are five colors of light, the sky above and the haze below ----------
    static let neonShader = """
    float box(float2 p, float2 b) { float2 d = abs(p) - b; return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0); }
    float line(float2 p, float2 a, float2 b) { float2 v = b - a, q = p - a; return length(q - v * saturate(dot(q, v) / dot(v, v))); }
    /// a sign nobody can read, 2 wide and 2 high: rings, waves, corners, bars and dots
    float sign_(float2 q, float n) {
        int k = int(n * 6.99); float2 a = float2(abs(q.x), q.y);
        if (k == 0) return abs(length(q) - 0.62);
        if (k == 1) return min(line(a, float2(0, -0.6), float2(0.68, 0.0)), line(a, float2(0, 0.05), float2(0.68, 0.65)));
        if (k == 2) return abs(q.y - 0.32 * sin(q.x * 4.6)) * 0.62 + 4 * max(abs(q.x) - 0.72, 0.0);
        if (k == 3) return min(line(a, float2(0, -0.65), float2(0.70, 0.55)), line(q, float2(-0.70, 0.55), float2(0.70, 0.55)));
        if (k == 4) return min(min(line(q, float2(-0.6, -0.55), float2(0.6, -0.55)), line(q, float2(-0.6, 0), float2(0.2, 0))), line(q, float2(-0.6, 0.55), float2(0.6, 0.55)));
        if (k == 5) return min(abs(box(q, float2(0.62, 0.62))), length(q) - 0.14);
        return min(length(float2(a.x - 0.4, abs(q.y) - 0.4)) - 0.10, abs(length(q) - 0.18));
    }
    float3 tube(float d, float3 c, float wide) { d = max(d, 0.0); return c * (exp(-d * d / (wide * wide * 1.6)) * 1.5 + 0.34 * exp(-d / (wide * 4.2))) + float3(0.9) * exp(-d * d / (wide * wide * 0.30)); }
    /// one row of buildings. q: from the left, and up from the water. over: how much of what is behind it this row covers
    float3 row_(float2 q, int L, constant Look& u, constant float4* dyes, float3 behind) {
        const float wides[3] = { 30, 45, 72 }, tall[3] = { 262, 176, 104 }, count[3] = { 12, 16, 20 };        // so many buildings go past in a loop, then they begin again
        float w = wides[L], n = count[L], x = q.x + u.t * n * w / LOOP + 400 * L; float3 haze = mix(dyes[6].rgb, dyes[5].rgb, 0.25), c = behind, glow = 0;
        float near = L == 0 ? 0.0 : L == 1 ? 0.55 : 1.0, id = floor(x / w), fx = x - id * w - w * 0.5, k = wrap(id, n) + 100 * L, r = hash(k), s = hash(k + 0.37);
        // the building itself, with narrower floors on top
        float half_ = w * (0.33 + 0.16 * hash(k + 0.71)), h = tall[L] * (0.42 + 0.58 * r) * (0.9 + 0.1 * u.rise), step1 = h * (0.62 + 0.2 * s), step2 = h * 0.93;
        float wide = q.y > step2 ? half_ * 0.45 : q.y > step1 && s > 0.35 ? half_ * 0.74 : half_, d = min(wide - abs(fx), h - q.y);
        float mast = s > 0.55 ? min(0.7 - abs(fx - half_ * 0.2), h + 26 * s - q.y) : -1, in_ = smoothstep(-0.25, 0.25, max(d, mast));
        if (in_ > 0) {
            float up = saturate(q.y / tall[L]); float3 wall = mix(haze * (0.42 - 0.12 * L), dyes[5].rgb * (0.85 - 0.28 * L), saturate(up * 1.25));
            wall *= 1 + 0.25 * smoothstep(0.0, -wide, fx); // one side takes a little light
            const float2 cell[3] = { float2(3, 4.4), float2(3.9, 5.6), float2(5.4, 7) }; float2 g = float2(fx + 100 * cell[L].x, q.y) / cell[L], f = fract(g), at = floor(g); float2 key = at + float2(k * 13, k * 7);
            float on = hash(key), lit = step(0.60 - 0.18 * hash(k + at.y * 3.1), on) * step(0.35, hash(float2(k, at.y))); lit *= 1 - step(0.97, hash(key + 5)) * step(0.5, fract(u.t * 60 / LOOP + on));          // a few go on and off
            float2 e = smoothstep(float2(0.14), float2(0.26), f) * smoothstep(float2(0.88, 0.74), float2(0.76, 0.62), f); float pane = e.x * e.y * step(1.5, d) * step(3, q.y);
            float3 warm = mix(float3(1, 0.72, 0.40), mix(dyes[int(hash(k + 0.9) * 4.99)].rgb, float3(1), 0.35), step(0.45, hash(k + 0.21)));
            float3 col = wall + warm * pane * lit * (0.42 + 0.50 * hash(key + 9)) * (0.60 + 0.40 * near) + pane * (1 - lit) * haze * 0.05;
            if (L > 0) {
                float3 rim = dyes[int(hash(k + 0.5) * 4.99)].rgb;
                if (hash(k + 0.63) > 0.45) col += rim * 0.75 * exp(-pow(abs(wide - abs(fx) - 0.9) / 0.6, 2.0)) * step(8, q.y) * step(0, d);                      // tubes of light along the edges
                if (hash(k + 0.83) > 0.4) col += rim * 0.9 * exp(-pow((h - 3 - q.y) / 0.8, 2.0)) * step(0, wide - abs(fx));
            }
            c = mix(c, col, in_);
        }
        if (mast > -2) c += float3(1, 0.12, 0.10) * smoothstep(1.8, 0.2, length(float2(fx - half_ * 0.2, q.y - h - 26 * s))) * step(0.55, s) * (0.25 + 0.75 * step(0.5, fract(u.t * 300 / LOOP + r)));
        if (L > 0) for (int j = -1; j <= 1; j++) {                      // signs reach over to the next building
            float i = id + j, m = wrap(i, n) + 100 * L, a = hash(m + 0.11), hh = tall[L] * (0.42 + 0.58 * hash(m)); if (a > (L == 1 ? 0.62 : 0.86)) continue;
            float z = L == 1 ? 0.62 : 1.0; float3 col = dyes[int(hash(m + 0.31) * 4.99)].rgb, two = dyes[int(hash(m + 0.47) * 4.99)].rgb; float hw = w * (0.33 + 0.16 * hash(m + 0.71)); float2 v = float2(x - i * w - w * 0.5, q.y);
            float flick = 1 - 0.75 * step(0.93, hash(m + 0.77)) * step(0.72, hash(floor(u.t * 12) + m));
            if (a < 0.44) {                // a tall one on the side of the building
                float number = 3 + floor(hash(m + 0.2) * 3), size = 6.2 * z, y0 = hh * 0.86 - number * size * 2.3, side = hash(m + 0.6) > 0.5 ? 1 : -1; float2 o = v - float2(side * (hw - 2 * z), y0 + number * size * 1.15);
                float frame = box(o, float2(size * 1.25, number * size * 1.15 + 2 * z)); if (frame < 26 * z) {
                    c = mix(c, col * 0.05 + dyes[5].rgb * 0.18, smoothstep(0.4, -0.4, frame) * 0.9);
                    float2 g = float2(o.x, o.y + number * size * 1.15) / (size * 2.3); float kth = clamp(floor(g.y), 0.0, number - 1); g.y = (g.y - kth - 0.5) * 2.3; g.x = o.x / size;
                    glow += flick * (tube(sign_(g * 1.12, hash(m * 3 + kth)) * size, col, 0.75 * z) + tube(abs(frame), two, 0.5 * z) * 0.55); }
            } else if (a < 0.66) {         // a wide screen with moving bands of light
                float2 o = v - float2(0, hh * 0.60), half2 = float2(hw * 0.86, 13 * z); float frame = box(o, half2), way = turn(24 + floor(a * 20), u.t);
                if (frame < 34) {
                    float2 e = o - half2 * float2(0.55 * sin(way), 0.25); float disc = length(e) - half2.y * 0.62, bars = e.y < 0 ? smoothstep(-0.2, 0.5, sin(e.y * 1.9 / z) + 0.35 - e.y / half2.y * -0.9) : 1.0;       // a sun over a sea of light
                    float wave = 0.5 + 0.5 * sin(o.y * 0.9 / z + 1.4 * sin(o.x * 0.13 / z + way * 3)); float3 image = mix(two * 0.62, col * 0.34, saturate(o.y / half2.y * 0.6 + 0.5)); image = mix(image, two * (0.35 + 0.8 * wave), step(o.y, -half2.y * 0.36) * 0.75);
                    image = mix(image, mix(col, float3(1), 0.30) * 1.25, smoothstep(0.5, -0.5, disc) * bars * step(-half2.y * 0.36, o.y)); image *= 0.90 + 0.10 * sin(o.y * 6.28 / 1.5);
                    c = mix(c, image, smoothstep(0.4, -0.4, frame)); glow += mix(col, two, 0.5) * (0.30 * exp(-max(frame, 0.0) / 11) * step(0, frame) + 0.5 * exp(-pow(frame / 0.7, 2.0))); }
            } else {                       // a ring over the roof
                float rr = 12 * z; float2 o = v - float2(0, hh + rr + 2); float l = length(o);
                if (l < 50) glow += flick * (tube(abs(l - rr), col, 0.85 * z) + tube(sign_(o / (rr * 0.72), hash(m * 5)) * rr * 0.72, two, 0.7 * z));
            }
        }
        c += glow * u.more.y;
        float fog = exp(-max(q.y, 0.0) / (L == 0 ? 62.0 : L == 1 ? 40.0 : 22.0)); return mix(c, haze * (0.95 + 0.2 * u.more.y), fog * (L == 0 ? 0.80 : L == 1 ? 0.62 : 0.42));        // light in the wet air near the ground
    }
    /// small things that fly between the buildings, each lane at its own height
    float3 traffic(float2 q, float t, float3 c, float3 tail, float lane) {
        float dir = fract(lane * 0.5) < 0.25 ? 1 : -1, gap = 74 + 13 * lane, n = 12, x = q.x * dir - t * gap * n * 2 / LOOP + 31 * lane, id = floor(x / gap); x -= id * gap; id = wrap(id, n);
        float y = q.y - (120 + 34 * lane) - 5 * sin(id * 2.1) ; if (hash(id + lane * 20) < 0.42) return 0; x -= 40;
        float body = exp(-pow(y / 0.9, 2.0)); return c * body * exp(-pow(x / 1.5, 2.0)) * 1.3 + tail * body * 0.65 * smoothstep(-34.0, 0.0, x) * step(x, 0.0) + c * 0.18 * exp(-(x * x * 0.4 + y * y) / 30);
    }
    float3 city(float2 q, constant Look& u, constant float4* dyes) {
        float up = saturate(q.y / 240); float3 c = mix(dyes[6].rgb * 0.92, dyes[5].rgb, pow(up, 0.62));
        float n = clouds(float2(q.x * 0.011 + u.t * 6 / LOOP, q.y * 0.026), 6); c += dyes[6].rgb * 0.40 * smoothstep(0.42, 0.85, n) * (0.35 + up);          // clouds, lit from below
        float2 sun = q - float2(u.size.x / u.size.y * 308 * 0.66, 128); c += mix(dyes[6].rgb, dyes[0].rgb, 0.45) * (0.36 * exp(-length(sun) / 46) + 0.12 * exp(-length(sun) / 130)) * (0.4 + 0.6 * u.more.y);
        c = row_(q, 0, u, dyes, c); c += traffic(q, u.t, float3(1, 0.93, 0.8), dyes[0].rgb, 0) + traffic(q, u.t, float3(1, 0.93, 0.8), dyes[1].rgb, 1);
        c = row_(q, 1, u, dyes, c); c += traffic(q, u.t, float3(1, 0.93, 0.8), dyes[3].rgb, 2) * 0.9;
        return row_(q, 2, u, dyes, c);
    }
    /// The wet ground: every light a long, soft streak. Not the city once more, whose small windows would only be noise down here. y: down from the water's edge
    float3 wet_(float x0, float y, constant Look& u, constant float4* dyes) {
        const float wides[3] = { 30, 45, 72 }, count[3] = { 12, 16, 20 }; float far = 1 - exp(-y / 34); float3 c = mix(dyes[6].rgb * 0.62, dyes[5].rgb * 0.7, saturate(y / 95));
        float bent = y + 9 * noise(float2(x0 * 0.025 + u.t * 60 / LOOP, y * 0.06), 60) + 3 * noise(float2(x0 * 0.09 - u.t * 60 / LOOP, y * 0.2), 60), wave = 0.65 * sin(bent * 1.35 / (1 + 0.6 * far) + turn(130, u.t)) + 0.45 * sin(bent * 0.71 - turn(83, u.t)), slow = sin(y * 0.31 - turn(47, u.t) + x0 * 0.02); x0 += (wave * 0.9 + slow * 2.4) * (0.3 + far);
        for (int L = 0; L < 3; L++) {
            float w = wides[L], n = count[L], x = x0 + u.t * n * w / LOOP + 400 * L, id = floor(x / w), tall = L == 0 ? 110 : L == 1 ? 76 : 58;
            for (int j = -1; j <= 1; j++) {
                float i = id + j, m = wrap(i, n) + 100 * L, a = hash(m + 0.11), d = x - i * w - w * 0.5, hw = w * (0.33 + 0.16 * hash(m + 0.71)), soft_ = 1.5 + 0.10 * y; float3 col = dyes[int(hash(m + 0.31) * 4.99)].rgb, two = dyes[int(hash(m + 0.47) * 4.99)].rgb;
                float body = smoothstep(hw + soft_, hw - soft_, abs(d)); c *= 1 - 0.34 * body * (1 - 0.6 * far);
                float3 warm = mix(float3(1, 0.72, 0.40), mix(dyes[int(hash(m + 0.9) * 4.99)].rgb, float3(1), 0.35), step(0.45, hash(m + 0.21))); float panes = 0.5 + 0.5 * sin(d * TAU / (L == 0 ? 6 : L == 1 ? 7.8 : 10.8)); c += warm * body * (0.015 + 0.075 * panes) * exp(-y / tall);
                if (L > 0) { float rim = hash(m + 0.63) > 0.45 ? 1 : 0; float3 edge = dyes[int(hash(m + 0.5) * 4.99)].rgb; c += edge * rim * 0.36 * exp(-pow((abs(d) - hw) / (0.8 + 0.035 * y), 2.0)) * exp(-y / tall); }
                if (L > 0 && a < (L == 1 ? 0.62 : 0.86)) {
                    float side = hash(m + 0.6) > 0.5 ? 1 : -1, z = L == 1 ? 0.62 : 1.0, at = a < 0.44 ? side * (hw - 2 * z) : 0, wide = (a < 0.44 ? 6 : a < 0.66 ? hw * 0.75 : 10) * z + 0.06 * y, e = (d - at) / wide;
                    c += u.more.y * (mix(col, two, 0.12) * 0.66 * exp(-e * e) + float3(0.05) * exp(-e * e * 7)) * exp(-y / (tall * 0.9)) * smoothstep(-6.0, 14.0, y);
                }
            }
        }
        float2 sun = float2(x0 - u.size.x / u.size.y * 308 * 0.66, y); c += mix(dyes[6].rgb, dyes[0].rgb, 0.45) * 0.20 * exp(-pow(sun.x / 60, 2.0)) * u.more.y;
        float dash = smoothstep(-0.2, 0.9, wave + 0.5 * slow); c = max(mix(float3(dot(c, float3(0.3, 0.59, 0.11))), c, 1.5), 0.0); return c * (0.58 + 0.52 * dash) * (1 - 0.25 * far);
    }
    float rain(float2 q, float t, float w, float h, float falls, float n) {
        q.x += q.y * 0.13; float x = q.x / w, id = floor(x), a = hash(id + n * 91); float y = (q.y + 40 * n) / h + t * floor(falls * (0.85 + 0.3 * a) / 40) * 40 / LOOP + a * 7, k = floor(y); y -= k;
        float b = hash(float2(id, wrap(k, 40) + n * 17)); float across = abs(x - id - 0.2 - 0.6 * b) * w; return smoothstep(0.55, 0.1, across) * smoothstep(0.0, 0.05, y) * smoothstep(0.34, 0.02, y) * step(0.45, b);
    }
    fragment float4 back(Point i [[stage_in]], constant Look& u [[buffer(0)]], constant float4* dyes [[buffer(1)]], texture2d<float> w [[texture(0)]]) {
        float2 p = i.uv * u.size; float k = u.size.y / 308; float2 q = float2(p.x / k, 226 - p.y / k); float3 c;                 // every model shows the same city, wide ones more of it
        q.y -= (1 - u.rise) * -46;
        if (q.y >= 0) c = city(q, u, dyes);
        else {                             // wet ground: the city upside down, drawn long and broken by small waves
            c = wet_(q.x, -q.y, u, dyes);
            c += dyes[6].rgb * 0.45 * exp(q.y / 5);
            float2 g = float2(q.x / 30, q.y / 11), at = floor(g), f = (g - at - 0.5); float t = u.t * 300 / LOOP + hash(at), beat = fract(t), b = hash(at + wrap(floor(t), 300) * 1.7);        // rings where drops fall
            float2 o = (f - 0.25 * (float2(b, hash(b * 9)) - 0.5)) * float2(30, 30); c += u.more.x * mix(dyes[6].rgb, float3(1), 0.4) * 0.34 * step(0.35, b) * (1 - beat) * smoothstep(1.0, 0.0, abs(length(o) - beat * 8));
        }
        float wet = u.more.x; float3 drop = mix(dyes[6].rgb, float3(0.85, 0.92, 1), 0.55);
        if (wet > 0) c += drop * wet * (0.13 * rain(q, u.t, 5, 74, 1500, 1) + 0.20 * rain(q, u.t, 11, 120, 1300, 2) + 0.30 * rain(q, u.t, 29, 210, 1100, 3));
        c = 1 - exp(-c * 1.75); c = mix(w.sample(soft, i.uv).rgb, c, u.rise);
        return float4(saturate(c + grain(i.at.xy)), 1);
    }
    """

    // ---------- Pixels: dyes are five colors of the sky from the top, cloud in light and shade, far and near hills, trees, light, water ----------
    static let pixelsShader = """
    constant int BAYER[16] = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 };
    float dither(float2 c) { int2 i = int2(c) & 3; return (float(BAYER[i.y * 4 + i.x]) + 0.5) / 16; }
    /// rounded hills: how high they are over column x
    float ridge(float x, float seed) { float a = 0, h = 1; for (int i = 0; i < 3; i++) { float n = noise(float2(x, seed + i * 7), 1e5); a += h * (1 - abs(2 * n - 1)); x *= 2.3; h *= 0.42; } return a / 1.6; }
    /// mountains: how high they are over column x, how far below its peak that is, and whether the side in shade is there
    float3 peaks(float x, float wide) {
        float3 r = float3(0, 99, 0); float id = floor(x / wide);
        for (int j = -2; j <= 2; j++) { float m = id + j, a = hash(m + 300), top = wide * (0.42 + 0.36 * a), o = x - floor((m + 0.25 + 0.5 * hash(m + 360)) * wide), h = floor(top - abs(o) * (0.60 + 0.25 * hash(m + 330)) - 1.6 * hash(floor(x / 2) + 7)); if (h > r.x) r = float3(h, top - h, o > -1 ? 1 : 0); }
        return r;
    }
    /// a round tree top made of steps: 1 lit, 2 in shade, 0 beside it. o: from the foot, up
    int pine(float2 o, float tall) { if (o.y < 0 || o.y >= tall) return 0; if (o.y < 2) return abs(o.x) < 1 ? 2 : 0; float s = tall - o.y, wide = floor(s * 0.30 + wrap(s, 4) * 0.42 + 0.3); return abs(o.x) > wide ? 0 : o.x < -wide * 0.25 ? 1 : 2; }
    /// the loveliest steam train a few pixels can make. o: from its front, y up from the rail. -1: nothing
    int train(float2 o) {
        float x = -o.x, y = o.y; if (x < 0 || y < 0 || x > 74) return -1;
        if (x < 19) {                      // the engine
            if (y < 2) return wrap(x, 5) < 3 && x > 1 && x < 18 ? 9 : -1;
            if (x > 12 && x < 18 && y < 10) return y > 5 && y < 9 && x > 13 && x < 17 ? 10 : 9; if (x > 11 && x < 19 && y == 10) return 9;
            if (x > 1 && y < 7) return y == 5 ? 7 : 9; if (x > 2 && x < 6 && y < 11) return y == 10 ? 7 : 9; if (x > 7 && x < 10 && y == 7) return 7; return x < 2 && y == 4 ? 10 : -1;
        }
        float k = floor((x - 20) / 18), a = x - 20 - k * 18; if (k < 0 || k > 2) return y == 2 ? 9 : -1; if (a > 15) return y == 2 ? 9 : -1;
        if (y < 2) return wrap(a, 12) > 1 && wrap(a, 12) < 5 ? 9 : -1; if (y > 9) return -1; if (y == 9) return a > 0 && a < 15 ? 9 : -1; return y > 4 && y < 8 && wrap(a, 4) > 0 && wrap(a, 4) < 3 ? 10 : y == 3 ? 7 : 8;
    }
    fragment float4 back(Point i [[stage_in]], constant Look& u [[buffer(0)]], constant float4* dyes [[buffer(1)]], texture2d<float> w [[texture(0)]]) {
        float g = u.more.x; float2 p = i.uv * u.size, cell = floor(p / g), full = ceil(u.size / g); if (hash(cell + 3) > u.rise * 1.02) return w.sample(soft, i.uv);           // it comes pixel by pixel
        float k = full.y / 77, shore = floor(full.y * u.more.y), tick = floor(u.t * 8); float2 c = cell; float dark = 0; bool water = c.y > shore;
        if (water) {                       // the lake shows everything once more, in rows that move a pixel to and fro
            float deep = c.y - shore, row = floor(deep); c.y = shore - floor(deep * 1.25) + 1; float s = sin(row * 1.9 + turn(180, tick / 8)) + sin(row * 0.7 - turn(110, tick / 8)); c.x += s > 1.1 ? 1 : s < -1.1 ? -1 : 0; dark = 1;
        }
        float up = shore - c.y, dit = dither(c); float3 o; int n;
        // the sky in five colors that are mixed by dots
        float v = saturate(1 - up / (shore * 1.02)); v = v * v * 0.35 + v * 0.65; float lvl = v * 4; n = int(floor(lvl)); n = min(n + (saturate((fract(lvl) - 0.52) / 0.42) > dit ? 1 : 0), 4); o = dyes[n].rgb;
        if (n < 3 && dyes[0].b < 0.4) {    // stars, some of them blink, and a few big ones. None by day
            float h = hash(c + 40); if (h > 0.9915) { float s = hash(c + 80), on = sin(turn(60 + floor(s * 200), u.t) + s * 40); if (on > -0.55) o = on > 0.35 || s < 0.4 ? dyes[5].rgb : mix(o, dyes[5].rgb, 0.45); }
            float2 a = floor(c / 26), b = floor((a + 0.2 + 0.6 * float2(hash(a + 7), hash(a + 9))) * 26), e = abs(c - b); float on = sin(turn(90, u.t) + a.x * 2 + a.y); if (hash(a + 5) > 0.62 && min(e.x, e.y) == 0 && max(e.x, e.y) <= (on > 0.2 ? 2 : on > -0.6 ? 1 : 0)) o = max(e.x, e.y) < 2 ? dyes[5].rgb : mix(o, dyes[5].rgb, 0.5);
        }
        float2 moon = floor(float2(full.x * 0.72, shore * 0.30)), m = c - moon; float r = floor(9 + 2.5 * k), l = length(m + 0.5);
        if (l < r) { o = dyes[10].rgb; if (length(m - float2(1.6, -1.6) * r / 10) > r * 0.96) o = mix(dyes[10].rgb, dyes[3].rgb, 0.35); float2 z = m * 10 / r; if (length(z - float2(-3, -2)) < 2.1 || length(z - float2(2.4, 3)) < 1.7 || length(z - float2(3, -3.4)) < 1.2) o = mix(dyes[10].rgb, dyes[3].rgb, 0.35); }
        else if (l < r + 3) o = mix(o, dyes[3].rgb, 0.30); else if (l < r + 8) o = mix(o, dyes[3].rgb, 0.13);
        // clouds, flat below. The far ones are slower
        for (int j = 0; j < 2; j++) {
            float wide = j == 0 ? 46 : 62, many = j == 0 ? 8 : 16, x = c.x + floor(u.t * many * wide / LOOP) + 19 * j, id = floor(x / wide); int hit = 0;
            for (int q = -1; q <= 1; q++) {
                float a = wrap(id + q, many) + 50 * j; if (hash(a + 0.4) < 0.36) continue; float2 at = float2((id + q + 0.5) * wide + 14 * (hash(a) - 0.5), floor(shore * (j == 0 ? 0.52 : 0.16 + 0.36 * hash(a + 0.6)))); float2 z = float2(x, c.y) - at; float big = j == 0 ? 0.72 : 1;
                if (z.y > 0 || abs(z.x) > wide) continue;
                float d = -9, e = -9; for (int b = 0; b < 5; b++) { float rr = (3.2 + 4.6 * hash(a * 3 + b) * (1 - abs(b - 2.0) * 0.22)) * big; float2 f = float2((b - 2.0) * 5.6 * big, -rr * 0.35 - 0.5); d = max(d, rr - length((z - f) * float2(0.86, 1))); e = max(e, rr - length((z + float2(1, -2.6) - f) * float2(0.86, 1))); }
                if (d > 0) hit = z.y > -2 ? 3 : e < 0 ? 1 : 2;
            }
            if (hit) { float3 lit = dyes[5].rgb, mid = mix(dyes[5].rgb, dyes[6].rgb, 0.55), low = dyes[6].rgb; if (j == 0) { lit = mix(lit, dyes[3].rgb, 0.5); mid = mix(mid, dyes[3].rgb, 0.5); low = mix(low, dyes[3].rgb, 0.4); } o = hit == 1 ? lit : hit == 2 ? mid : low; }
        }
        // mountains far away, with snow where it is high
        float3 mt = peaks(c.x + 41, floor(34 * k)); if (up < mt.x) {
            bool shade = mt.z > 0.5; float below = mt.x - up + mt.y, edge = 5 * k + 3 * hash(floor(c.x / 2) + 3) + (shade ? 1 : 0); o = shade ? mix(dyes[7].rgb, dyes[8].rgb, 0.55) : dyes[7].rgb;
            if (below < edge) o = shade ? dyes[6].rgb : dyes[5].rgb; else if (up < shore * 0.22) o = mix(o, dyes[4].rgb, 0.10); }
        // hills with trees, and the bridge in front of them
        float hill = floor((0.05 + 0.13 * ridge((c.x + 77) / (70 * k), 9)) * shore), px = floor(c.x / 5), hi = floor((0.05 + 0.13 * ridge((px * 5 + 79) / (70 * k), 9)) * shore); if (up < hill) o = up > hill - 2 ? mix(dyes[8].rgb, dyes[7].rgb, 0.5) : dyes[8].rgb;
        int t = pine(float2(c.x - px * 5 - 2, up - hi + 3), 6 + floor(5 * hash(px + 9))); if (t && hash(px + 5) > 0.42) o = t == 1 ? mix(dyes[8].rgb, dyes[9].rgb, 0.35) : mix(dyes[8].rgb, dyes[9].rgb, 0.75);
        float rail = floor(shore * 0.17), ax = wrap(c.x, 22) - 11; if (up <= rail && up > rail - 3) o = up == rail ? mix(dyes[8].rgb, dyes[7].rgb, 0.65) : dyes[9].rgb; else if (up <= rail - 3 && up > 0 && (abs(ax) > 8 || length(float2(ax, max(0.0, up - rail + 11))) > 8.6)) o = abs(ax) > 9 || up > rail - 5 ? dyes[9].rgb : mix(dyes[8].rgb, dyes[9].rgb, 0.4);
        float way = full.x + 190, front = floor(fract(u.t * 15 / LOOP + 0.31) * way) - 10; float2 z = float2(c.x - front, up - rail - 1); int q = train(z); if (q >= 0) o = q == 10 ? dyes[10].rgb : q == 7 ? mix(dyes[3].rgb, dyes[9].rgb, 0.25) : q == 8 ? mix(dyes[2].rgb, dyes[9].rgb, 0.45) : dyes[9].rgb * 0.7;
        for (int j = 0; j < 7; j++) {      // steam, blown back and up
            float age = j + fract(u.t * 1.5); float2 s = float2(z.x + 4 + age * 6, z.y - 13 - age * 1.7 - 0.13 * age * age); float rr = 1.6 + age * 0.62; if (length(s * float2(0.8, 1)) < rr * (age > 4.5 ? (7 - age) / 2.5 : 1)) o = s.y > 0.4 ? dyes[5].rgb : mix(dyes[5].rgb, dyes[6].rgb, 0.45);
        }
        if (dark) { float deep = cell.y - shore; o = mix(o, dyes[11].rgb, 0.34 + 0.26 * saturate(deep / (full.y - shore))); if (deep < 2) o = mix(o, dyes[5].rgb, deep == 1 ? 0.30 : 0.0); float s = hash(float2(wrap(floor((cell.x + floor(u.t * 2) * (fract(deep / 2) > 0.2 ? 1 : 0)) / 5), 60), deep)); if (s > 0.965 && deep > 2) o = mix(o, dyes[10].rgb, 0.45); }
        // the shore close by, dark, with big trees at both ends and fireflies
        float ground = floor(1 + 3.2 * noise(float2(cell.x / 17, 2), 1e5) + 1.5 * k * pow(abs(cell.x / full.x * 2 - 1), 7.0)), low = full.y - 1 - cell.y; if (low < ground + (hash(cell.x + 1) > 0.6 ? 1 : 0)) o = dyes[9].rgb * 0.74;
        for (int j = 0; j < 3; j++) { float side = j < 2 ? floor(4 + j * 8.0 * k) : floor(full.x - 7), tall = floor((j == 1 ? 13 : 23) * k); int s = pine(float2(cell.x - side, low - ground + 3), tall); if (s) o = dyes[9].rgb * (s == 1 ? 1.15 : 0.74); }
        for (int j = 0; j < 6; j++) { float2 f = floor(float2(full.x * (0.08 + 0.84 * hash(j + 0.2)) + 9 * sin(turn(17 + j, u.t) + j), full.y * 0.93 - 9 - 10 * hash(j + 0.7) - 3 * sin(turn(29 + 2 * j, u.t)))); if (all(cell == f) && sin(turn(70 + 9 * j, u.t) + j) > -0.2) o = dyes[10].rgb; }
        return float4(o, 1);
    }
    """

    // ---------- Clockwork: dyes are five metals, the plate behind and the light ----------
    static let clockworkShader = """
    /// metal turned on a lathe: light runs over it in two wide beams, whichever way it turns itself
    float turned(float2 o, float sharp, float t) { float a = atan2(o.y, o.x), l = -2.2 + 0.22 * sin(turn(11, t)); return pow(abs(cos(a - l)), sharp) + 0.55 * pow(abs(cos(a - l - 1.15)), sharp * 2.2); }
    fragment float4 back(Point i [[stage_in]], constant Look& u [[buffer(0)]], constant float4* dyes [[buffer(1)]], texture2d<float> w [[texture(0)]]) {
        float2 p = i.uv * u.size; const float step_ = 13; float3 c = 0; float top = 0;
        // the plate, polished in small overlapping circles as watchmakers do it
        float2 g = p / step_; for (int j = 1; j >= -1; j--) for (int k = 1; k >= -1; k--) { float2 at = floor(g) + float2(k, j), o = p - (at + 0.5 + float2(0.5 * wrap(at.y, 2) - 0.25, 0)) * step_; float l = length(o); if (l < step_ * 0.80) { top = turned(o, 5, u.t) * (0.75 + 0.25 * sin(l * 4.2)) * smoothstep(step_ * 0.80, step_ * 0.74, l) + 0.1; } }
        float2 q = i.uv - float2(0.24, 0.12); float warm = exp(-dot(q, q) * 1.9), old = clouds(p * 0.018, 1e5);
        c = dyes[5].rgb * (0.46 + 0.36 * top) * (0.30 + 0.95 * warm); c *= 1 - 0.5 * u.more.x * smoothstep(0.42, 0.7, old); c += dyes[6].rgb * 0.05 * warm;
        c = mix(w.sample(soft, i.uv).rgb, c, u.rise); return float4(saturate(c + grain(i.at.xy)), 1);
    }
    struct Wheel { float d, cut, hub; };                    // how far inside the metal a point lies; the holes alone; the raised middle
    /// o: from the middle, turned along with the wheel
    Wheel wheel(float2 o, float teeth, float m, float seed) {
        float l = length(o), a = atan2(o.y, o.x), r = m * teeth * 0.5, one = TAU / teeth, f = abs(fract(a / one + 0.5) - 0.5) * one * l;       // f: from the middle of the next tooth
        float up = (l - r) / m, half_ = m * (0.745 - 0.40 * up - 0.16 * up * up), side = (half_ - f) * 0.93, tip = r + 0.92 * m - l, root = r - 1.12 * m - l;
        Wheel v; v.d = smax(root, smin(side, tip, 0.5 * m), 0.7 * m);
        float rim = r - 1.12 * m - max(1.9 * m, r * 0.10), hub = clamp(r * 0.20, 1.9 * m, 3.7 * m); v.hub = hub * 0.92 - l; v.cut = -1e3;
        if (teeth > 22) {                  // spokes: straight ones that get thinner towards the rim, or bent ones, or round holes
            float k = seed > 0.80 && teeth < 45 ? 2.0 : seed > 0.38 ? 1.0 : 0.0, n = teeth > 55 ? 8 : teeth > 38 ? 6 : 5; float b = a + (k == 1 ? 0.55 * (l / r) : 0), part = TAU / n, e = (fract(b / part + 0.5) - 0.5) * part;
            if (k == 2) { float ring = (rim + hub) * 0.5, big = (rim - hub) * 0.40; float2 h = float2(l * cos(e) - ring, l * sin(e)); v.cut = min(big, ring * sin(part / 2) - 0.7 * m) - length(h); }
            else { float s = abs(l * sin(e)) - mix(1.35, 0.85, l / r) * m; v.cut = smin(smin(rim - l, l - hub, 1.6 * m), s, 2.2 * m); }
        } else if (teeth > 14) { const float n = 6; float part = TAU / n, e = (fract(a / part + 0.5) - 0.5) * part, ring = (r - m + hub) * 0.53; v.cut = min(m * 0.75, (rim - hub) * 0.8) - length(float2(l * cos(e) - ring, l * sin(e))); }
        v.d = min(v.d, -v.cut); return v;
    }
    fragment float4 thing(Spot i [[stage_in]], constant Look& u [[buffer(0)]], constant float4* dyes [[buffer(1)]], const device Thing* all [[buffer(2)]]) {
        const device Thing& g = all[i.n]; float2 o = i.p, dir = g.x.xy; float teeth = g.x.z, m = g.y.x, layer = g.y.y, r = m * teeth * 0.5, seed = g.y.w, clear = g.z.w; bool on = g.z.y > 0.5;
        #define ROLL(v) float2(dot(v, dir), dot(v, float2(-dir.y, dir.x)))
        if (g.x.w > 0.5) {                 // its shadow
            o -= float2(4, 8) * (on ? 0.5 : 0.45 + 0.42 * layer); float2 q = ROLL(o); float soft_ = 3.0 + 2.6 * layer, d = wheel(q, teeth, m, seed).d; return float4(0, 0, 0, 0.62 * clear * smoothstep(-soft_, soft_, d));
        }
        float2 q = ROLL(o); Wheel v = wheel(q, teeth, m, seed); float seen = smoothstep(-0.3, 0.3, v.d); float l = length(o); if (seen <= 0 && l > r * 0.3) return 0;
        const float e = 0.5; float2 slope = float2(wheel(ROLL(o + float2(e, 0)), teeth, m, seed).d, wheel(ROLL(o + float2(0, e)), teeth, m, seed).d) - v.d; slope /= e; slope /= max(length(slope), 1e-3);
        float3 metal = dyes[int(g.z.x)].rgb; float edge = 0.30 * m + 0.5, bevel = saturate(1 - v.d / edge); const float2 sun = normalize(float2(-0.6, -0.8));
        // the flat side: fine grooves from the lathe, rings of them on the rim and the hub
        float groove = noise(float2(l * 2.6, seed * 50), 1e5) * 0.5 + noise(float2(l * 0.8, seed * 90), 1e5) * 0.5, shine = turned(o, 3.4, u.t) * (0.60 + 0.65 * groove);
        float far = layer < 0.5 ? 0.52 : layer < 1.5 ? 0.78 : 1.0, light = 0.26 + 0.60 * shine; float3 c = metal * light; c += dyes[6].rgb * 0.17 * shine * shine;
        float ring = r - 1.12 * m - max(1.9 * m, r * 0.10) * 0.45, line_ = exp(-pow((l - ring) / 0.55, 2.0)) + exp(-pow((l - clamp(r * 0.20, 1.9 * m, 3.7 * m) * 1.12) / 0.5, 2.0)); c *= 1 - 0.38 * line_; c += metal * 0.30 * exp(-pow((l - ring - 1.0) / 0.5, 2.0)) * (0.4 + shine);
        // what the years did to it: green in the corners, brown on the rest
        float old = clouds(q * (0.055 / max(0.6, m / 5)) + seed * 40, 1e5), fine = noise(q * 0.9 + seed * 9, 1e5), deep = exp(-max(v.d, 0.0) / (0.75 * m)), green = u.more.x * smoothstep(0.50, 0.78, old + 0.20 * deep + 0.10 * (fine - 0.5)), brown = u.more.x * smoothstep(0.36, 0.72, 1 - old + 0.22 * deep);
        c = mix(c, c * float3(0.50, 0.36, 0.26), 0.62 * brown); c = mix(c, float3(0.13, 0.33, 0.28) * (0.40 + 0.75 * light) * (0.8 + 0.4 * fine), 0.62 * green);
        // the cut edge catches the light
        float lit = -dot(slope, -sun); c = mix(c, metal * (0.34 + 0.95 * saturate(-lit)) + dyes[6].rgb * 0.55 * pow(saturate(-lit), 3.0), bevel * 0.82);
        // the raised middle, with a ruby the axle turns in
        float hub = on ? 0 : v.hub; if (hub > -1.2) { float in_ = smoothstep(-0.3, 0.3, hub), rim = exp(-pow((hub - 1.1) / 0.8, 2.0)); float3 h = metal * (0.42 + 0.62 * turned(o, 5, u.t)) + metal * rim * (0.30 + 0.75 * saturate(dot(o / max(l, 0.1), sun))); c = mix(c * (1 - 0.35 * exp(-max(-hub, 0.0) / 1.0) * (1 - in_)), h, in_ * 0.92); }
        float stone = clamp(r * 0.105, 1.25 * m, 2.1 * m) * (teeth < 14 ? 0.8 : 1); if (l < stone * 1.7) {
            float cup = smoothstep(0.3, -0.3, l - stone * 1.36); c = mix(c, dyes[1].rgb * (0.36 + 0.85 * saturate(0.5 + 0.7 * dot(o / max(l, 0.1), sun * (l > stone * 1.17 ? 1 : -1)))), cup);
            float in_ = smoothstep(0.3, -0.3, l - stone); float2 z = o / stone; float3 ruby = mix(float3(0.30, 0.00, 0.05), float3(0.86, 0.04, 0.16), saturate(0.42 + 0.55 * dot(z, -sun) + 0.15 * (1 - dot(z, z)))); ruby += float3(1, 0.72, 0.74) * 0.95 * exp(-dot(z - sun * 0.50, z - sun * 0.50) * 16) + float3(0.9, 0.2, 0.3) * 0.35 * exp(-dot(z + sun * 0.5, z + sun * 0.5) * 6);
            c = mix(c, ruby, in_); float axle = smoothstep(0.3, -0.3, l - stone * 0.30); c = mix(c, float3(0.62, 0.60, 0.58) * (0.4 + 0.8 * saturate(0.5 + dot(z, sun))), axle);
            seen = max(seen, cup);
        }
        float2 at = g.at.xy + o, s = at / u.size - float2(0.24, 0.12); float warm = exp(-dot(s, s) * 1.35); c *= (0.60 + 0.66 * warm) * far * mix(float3(1), dyes[6].rgb, 0.45);
        c = c * 1.45; c = c / (1 + 0.32 * c); return float4(saturate(c + grain(i.at.xy)), 1) * seen * clear;
    }
    """
}
