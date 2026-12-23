// The shader of Render.swift. Compiled when the app starts, so building needs nothing but Apple's command line tools.
extension Render {
    static let shader = """
#include <metal_stdlib>
using namespace metal;
struct Corner { float3 at; float3 normal; };
struct U { float4x4 clip, turn; float4 eye, shell, shape, bar, count, glow, pivot; float4 lampAt[2]; };
struct V { float4 at [[position]]; float3 p; float3 n [[centroid_perspective]]; float3 view [[centroid_perspective]]; uint i [[flat]]; };
#ifdef LIGHT
#define EACH centroid_perspective
constant int BOUNCES = 2;
#else
#define EACH sample_perspective
constant int BOUNCES = 4;
#endif
struct K { float4 at [[position]]; float3 p [[EACH]]; float3 n [[EACH]]; float3 view [[EACH]]; uint i [[flat]]; };      // every sample on its own: fine lines in the clear keys
constant float FACE = -2.2, CAP = 8.6, IOR = 1.49;
constant float BACK = -24.9, SOLE = -28.55; constant float4 STAND = float4(0, -0.5, 45, 29), SLOT = float4(0, 20, 3.5, 17);          // the back, as in Solid.swift: middle and half the size of the folded stand and of the slot for the cable
constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(8));

static float box(float2 p, float2 h, float r) { float2 q = abs(p) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
static float2 away(float2 p, float2 h, float r) {                 // direction out of a rounded box
    float2 q = abs(p) - h + r, s = float2(p.x < 0 ? -1 : 1, p.y < 0 ? -1 : 1);
    return q.x > 0 && q.y > 0 ? normalize(q) * s : q.x > q.y ? float2(s.x, 0) : float2(0, s.y);
}

// ---------- the room: soft lights that stay where they are while the deck turns ----------
struct Light { float3 to, side, up; float2 half_; float3 color; };
static Light light(int i) {
    if (i == 0) { float3 z = normalize(float3(-0.22, 0.97, 0.16)), x = normalize(cross(float3(0, 0, 1), z)); return { z, x, cross(z, x), float2(0.95, 0.22), float3(1.0, 0.985, 0.965) * 3.4 }; }
    if (i == 1) { float3 z = normalize(float3(-0.96, 0.10, 0.34)), x = normalize(cross(float3(0, 1, 0), z)); return { z, x, cross(z, x), float2(0.16, 0.75), float3(0.90, 0.94, 1.0) * 1.5 }; }
    float3 z = normalize(float3(0.95, 0.26, 0.10)), x = normalize(cross(float3(0, 1, 0), z)); return { z, x, cross(z, x), float2(0.14, 0.7), float3(0.80, 0.86, 1.0) * 1.2 };
}
static float3 sky(float3 d) { return mix(float3(0.035, 0.035, 0.040), float3(0.15, 0.155, 0.17), smoothstep(-0.5, 1.0, d.y)); }
static float3 mirror(float3 d, float soft) {
    float3 c = sky(d);
    for (int i = 0; i < 3; i++) {
        Light l = light(i); float a = dot(d, l.to); if (a <= 0.02) continue;
        float2 q = float2(dot(d, l.side), dot(d, l.up)) / a;
        float e = box(q, l.half_, 0.12), s = 0.03 + soft * 0.85, area = min(1.0, (l.half_.x * l.half_.y) / (s * s) * 1.6);
        c += l.color * (1 - smoothstep(-s, s, e)) * mix(1.0, area, soft);
    }
    return c;
}
static float3 lit(float3 n, float shadow) {
    float3 c = mix(float3(0.10, 0.10, 0.115), float3(0.30, 0.305, 0.32), n.y * 0.5 + 0.5) + 0.32 * max(0.0, dot(n, normalize(float3(-0.35, 0.45, 0.82)))) * mix(0.55, 1.0, shadow);
    for (int i = 0; i < 3; i++) { Light l = light(i); float w = l.half_.x * l.half_.y; c += l.color * max(0.0, (dot(n, l.to) + 0.12) / 1.12) * w * 1.5 * (i == 0 ? shadow : 1.0); }
    return c;
}
static float fresnel(float c, float f0) { return f0 + (1 - f0) * pow(1 - saturate(c), 5.0); }

/// follows a ray to the wall of a rounded box
static float wall(float2 p, float2 d, float2 h, float r) { 
    float t = dot(d, away(p, h, r)) < 0 ? 0.08 : 0;             // from the wall inwards: get off it first
    for (int i = 0; i < 12; i++) { float s = -box(p + d * t, h, r); if (s < 0.004) break; t += s; } return t;
}

// ---------- case ----------
vertex V shellV(uint id [[vertex_id]], const device Corner* c [[buffer(0)]], constant U& u [[buffer(1)]]) {
    V o; o.p = c[id].at; o.n = c[id].normal; o.view = (u.turn * float4(o.p - u.pivot.xyz, 0)).xyz; o.i = 0; o.at = u.clip * float4(o.view, 1); return o;
}
static float3 eye(float3 v, constant U& u) { return normalize(float3(-v.xy * u.eye.x, 1 - v.z * u.eye.x)); }

fragment float4 shellF(V in [[stage_in]], constant U& u [[buffer(1)]], constant float4* keys [[buffer(2)]], constant float4* lamps [[buffer(3)]], texture2d<float> bar [[texture(0)]]) {
    float3 n = normalize(in.n), e = eye(in.view, u); float2 p = in.p.xy; float px = length(fwidth(p)) * 0.7 + 1e-4;
    float3x3 R = float3x3(u.turn[0].xyz, u.turn[1].xyz, u.turn[2].xyz);
    float3 paint = u.shell.rgb, add = 0; float rough = u.shell.w, shadow = 1, open = 0, hole = 0, dark = 1; float3 through = 0;
    bool front = n.z > 0.4 && in.p.z > -2.6;
    if (front) {
        n = normalize(float3(n.xy * mix(u.shell.r > 0.2 ? 1.5 : 2.6, 1.0, smoothstep(0.0, 0.8, u.eye.z)), n.z));          // the hollow is so shallow that straight from the front nothing would show it
        float3 L = light(0).to * R;                                // where the main light is, seen from the deck
        float2 drift = L.xy / max(0.35, L.z);
        for (int i = 0; i < int(u.count.x); i++) {
            float2 q = p - keys[i].xy; if (max(abs(q.x), abs(q.y)) > 16) continue;
            float d = box(q, mix(9.12, 8.9, smoothstep(0.0, 0.8, u.eye.z)), 4.9), high = 1.9 + keys[i].z;
            shadow *= mix(1.0, 0.30, 1 - smoothstep(-0.6, 0.5 + high * 0.75, box(q + drift * high * 0.75, 8.6, 4.8)));
            dark *= 1 - 0.42 * exp(-max(d, 0.0) / 0.9);
            hole = max(hole, 1 - smoothstep(-px, px, d)); if (u.eye.y > 0.5) open = max(open, 1 - smoothstep(-px, px, d + 0.45));
            float rim = 1 - smoothstep(0.0, 0.42, d); if (d > -0.1 && rim > 0) n = normalize(n - float3(away(q, 8.9, 4.9), 0) * rim * 0.75);
        }
        if (u.bar.z > 0) {                                         // the Infobar lies a little deeper, behind a flat pane
            float2 q = p - u.bar.xy, h = u.bar.zw; float d = box(q, h + 0.1, 1.7); float in_ = 1 - smoothstep(-px, px, d);
            float rim = 1 - smoothstep(0.0, 0.35, d); if (d > -0.1 && rim > 0) n = normalize(n - float3(away(q, h, 1.7), 0) * rim * 0.75);
            if (in_ > 0) {
                float3 v = -(e * R), r = refract(v, float3(0, 0, 1), 1 / IOR); float2 s = q + v.xy / max(0.2, -v.z) * 0.35 + r.xy / max(0.2, -r.z) * 0.75;
                float w = box(s, h - 0.14 * (1 - smoothstep(0.0, 0.8, u.eye.z)), 1.6), see = 1 - smoothstep(-px, px, w);
                if (u.eye.y > 0.5) open = in_ * see; else through = bar.sample(smooth, float2(0.5 + (s.x - 0.457) / 37.79, 0.5 - s.y / 8.838)).rgb * see * in_;
                // the wall of the opening mirrors the picture a little
                if (u.eye.y < 0.5 && see < 1) { float2 m = s - 2 * w * away(s, h, 1.6); through += (1 - see) * in_ * 0.10 * bar.sample(smooth, float2(0.5 + (m.x - 0.457) / 37.79, 0.5 - m.y / 8.838), level(2)).rgb; }
                float f = fresnel(e.z * 1.0, 0.04); add += in_ * mirror(reflect(-e, R * float3(0, 0, 1)), 0.03) * min(f, 0.5) * 0.8; hole = max(hole, in_);
            }
        }
        for (int i = 0; i < int(u.count.y); i++) {
            float2 q = p - u.lampAt[i].xy; float d = box(q, float2(5.35, 0.85), 0.85), in_ = 1 - smoothstep(-px, px, d + 0.1);
            float x = saturate(q.x / 10.5 + 0.5) * 7; int a = int(x); float3 c = mix(lamps[i * 8 + a].rgb, lamps[i * 8 + min(7, a + 1)].rgb, x - a);
            dark *= 1 - 0.5 * exp(-max(d, 0.0) / 0.35) * (1 - in_);
            float g = u.glow.x; add += c * g * (0.16 * exp(-max(d, 0.0) / 1.1) + 0.045 * exp(-max(d, 0.0) / 4.5)) * (1 - in_);
            through += c * in_ * (1 - 0.18 * smoothstep(0.35, 0.85, abs(q.y))); hole = max(hole, in_);
            float2 k = q - float2(0, -5.3); float r = length(k) / 0.85;           // the bump to feel
            if (r < 1.35) { if (r < 1) { n = normalize(float3(k / 0.85 * 0.85, sqrt(max(0.05, 1 - r * r * 0.72)))); } else dark *= mix(0.45, 1.0, smoothstep(1.0, 1.35, r)); }
        }
    } else {
        float z = in.p.z, w = fwidth(z) + 1e-4;                    // the seam around the side
        dark *= 1 - 0.85 * smoothstep(0.14 + w, 0.14 - w * 0.2, abs(z + 4.62));
        n = normalize(n + float3(0, 0, 1) * 0.5 * (smoothstep(0.42, 0.14, abs(z + 4.62)) * sign(z + 4.62)));
        dark *= mix(1.0, 0.55, smoothstep(-6.0, -22.0, z) * (1 - smoothstep(0.3, 0.9, -in.n.z)));
        if (z < SOLE) {                                            // the rubber sole of the folded stand, a little uneven like all rubber, or it would be one flat color
            float2 q = (p - STAND.xy) / STAND.zw; paint = u.shell.r > 0.2 ? float3(0.20) : float3(0.0105); rough = 0.85;
            n = normalize(n + float3(q * 0.30, 0)); dark *= 1 + (fract(sin(dot(floor(p * 5), float2(39.346, 11.135))) * 43758.5453) - 0.5) * 0.16 * saturate(1.4 - px * 7);
        }
        else if (z > BACK - 0.02 && z < -14.5) {
            dark *= 1 - 0.75 * exp(-max(box(p - STAND.xy, STAND.zw, 9), 0.0) / 1.3);
            float2 q = p - SLOT.xy; float d = box(q, SLOT.zw, 3.5), in_ = 1 - smoothstep(-px, px, d), rim = 1 - smoothstep(0.0, 0.5, d);
            if (d > -0.1 && rim > 0) n = normalize(n - float3(away(q, SLOT.zw, 3.5), 0) * rim * 0.75);
            if (in_ > 0) {                                         // look into the slot: its walls or its floor
                float3 v = -(e * R), m = float3(0, 0, -1); float l = length(v.xy), t = v.z > 0.02 ? (-14.5 - z) / v.z : 1e5, side = l > 1e-4 ? wall(q, v.xy / l, SLOT.zw, 3.5) / l : 1e5;
                if (side < t) { t = side; m = float3(-away(q + v.xy * t, SLOT.zw, 3.5), 0); }
                through = paint * lit(normalize(R * m), 1) * exp(-max(0.0, v.z * t) / 5) * 0.8 * in_; hole = in_;
            }
        }
    }
    float3 N = normalize(R * n), r = reflect(-e, N); float f = fresnel(dot(N, e), 0.04);
    float3 c = (paint * lit(N, shadow) + mirror(r, rough) * mix(f, mix(0.022, 0.0105, smoothstep(0.0, 0.8, u.eye.z)), rough) * mix(0.45, 1.0, shadow)) * dark;
    float grain = fract(sin(dot(floor(p * 9), float2(12.9898, 78.233))) * 43758.5453); c *= 1 + (grain - 0.5) * 0.035;
    c = mix(c, float3(0.0018), hole) + through + add;
    if (u.eye.y > 0.5) c = mix(c, add, open);
    return float4(c, 1 - open);
}

// ---------- clear keys ----------
vertex K blockV(uint id [[vertex_id]], uint i [[instance_id]], const device Corner* c [[buffer(0)]], constant U& u [[buffer(1)]], constant float4* keys [[buffer(2)]]) {
    K o; o.p = c[id].at; o.n = c[id].normal; float3 w = o.p + float3(keys[i].xy, keys[i].z); o.view = (u.turn * float4(w - u.pivot.xyz, 0)).xyz; o.i = i; o.at = u.clip * float4(o.view, 1); return o;
}
/// what a ray inside the clear block gets to see: rgb of the display, a = how much of it came straight through
static float4 inside(float3 p, float3 d, float down, float half_, float round_, texture2d<float> show, float blur) {
    float floor_ = FACE - 0.8, much = 1; float straight = 1;
    for (int k = 0; k < BOUNCES; k++) {                                   // the sides mirror
        if (d.z > -0.02) return 0;
        float l = length(d.xy), to = (floor_ - p.z) / d.z, t = l > 1e-4 ? wall(p.xy, d.xy / l, CAP, 4.6) / l : 1e5;
        if (t >= to) { p += d * to; break; }
        p += d * t; float2 n = -away(p.xy, CAP, 4.6); float c = -dot(d.xy, n), s2 = (1 - c * c) * IOR * IOR;
        much *= s2 >= 1 ? 0.93 : fresnel(sqrt(1 - s2), 0.05); straight = 0;
        d.xy -= 2 * dot(d.xy, n) * n; p.xy += n * 0.02; if (k == BOUNCES - 1) return 0;
    }
    float3 o = refract(d, float3(0, 0, 1), IOR); if (o.z > -0.02) return 0;
    // the glossy black shaft below, with the display at its end
    float rim = box(p.xy, half_ + 0.1, round_ + 0.1); if (rim > 0) { much *= max(0.0, 1 - rim * 9); if (much <= 0) return 0; }
    float deep = 1.8 + down; float2 s = p.xy + o.xy / -o.z * deep; float w = box(s, half_, round_);
    float2 at = s; float mirrored = 0;
    if (w > 0) { at = s - 2 * w * away(s, half_, round_); mirrored = smoothstep(0.0, 0.06, w); }
    float wet = mix(1.0, fresnel(abs(length(o.xy)) , 0.05) * 0.9 + 0.05, mirrored);
    float3 c = show.sample(smooth, float2(0.5 + at.x / (96 / 6.3), 0.5 - at.y / (96 / 6.3)), bias(blur + mirrored)).rgb;
    return float4(c * much * wet, much * (1 - mirrored) * straight);
}
fragment float4 blockF(K in [[stage_in]], constant U& u [[buffer(1)]], constant float4* keys [[buffer(2)]], texture2d<float> show [[texture(0)]]) {
    float3x3 R = float3x3(u.turn[0].xyz, u.turn[1].xyz, u.turn[2].xyz);
    float3 n = normalize(in.n), e = eye(in.view, u), v = -(e * R), N = normalize(R * n); float down = keys[in.i].z;
    float f = fresnel(dot(N, e), 0.04);
    float3 shine = mirror(reflect(-e, N), 0.02) * f;
    float flat_ = 1 - smoothstep(0.0, 0.8, u.eye.z); float4 got = inside(in.p, refract(v, n, 1 / IOR), down, mix(7.0, 7.47, flat_), mix(1.9, 2.75, flat_), show, 0);
    float edge = box(in.p.xy, CAP, 4.6), keep = mix(1.0, smoothstep(-0.16, -0.62, edge), flat_); got *= keep;            // black where the block goes down into the case
    // light that enters at the rim and leaves again: the bright line around every key
    float rim = smoothstep(7.2, 8.5, -box(in.p.xy, CAP, 4.6) * -1 + 8.6);
    float3 back = mirror(normalize(N * float3(-1, -1, 1)), 0.25) * 0.05 * rim;
    if (u.eye.y > 0.5) return float4(shine + back, 1 - got.a * (1 - f));
    return float4(got.rgb * (1 - f) + shine + back, 1);
}

// ---------- shadow below the deck ----------
struct S { float4 at [[position]]; float2 q; };
vertex S shadeV(uint id [[vertex_id]], constant U& u [[buffer(1)]]) {
    float t = u.eye.z; float2 h = u.shape.xy + 45, c = float2(id & 1 ? 1 : -1, id & 2 ? 1 : -1) * h; S o; o.q = c;
    float3 w = (u.turn * float4(float3(c, mix(-10.0, -30.0, t)) - u.pivot.xyz, 0)).xyz; w.y -= mix(3.2, 12.0, t); o.at = u.clip * float4(w, 1); return o;
}
fragment float4 shadeF(S in [[stage_in]], constant U& u [[buffer(1)]]) {
    float t = u.eye.z, s = mix(8.0, 26.0, t), d = box(in.q, u.shape.xy - 1, u.shape.z); float a = 1 - smoothstep(-s, s, d);
    float n = fract(sin(dot(in.at.xy, float2(12.9898, 78.233))) * 43758.5453);          // without steps in the dark
    a *= smoothstep(0.02, 0.34, abs(u.turn[2].z));               // seen from the side it would be a dark line
    return float4(0, 0, 0, a * a * mix(0.62, 0.66, t) + (n - 0.5) / 90 * a);
}
"""
}
