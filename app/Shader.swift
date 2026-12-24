// The shader of Render.swift. Compiled when the app starts, so building needs nothing but Apple's command line tools.
extension Render {
    static let shader = """
#include <metal_stdlib>
using namespace metal;
struct Corner { float3 at; float3 normal; };
struct U { float4x4 clip, turn; float4 eye, shell, shape, bar, count, glow, pivot; float4 lampAt[2];
    float4 key;            // a clear key: half its size, its corners, the corners of its hole, how far it rises above the face
    float4 well;           // half the size of the hole in space and straight from the front, the side of a key's picture, how much of the hole lies open in Edit
    float4 show;           // half the size of a key's display in space and straight from the front, and both corners
    float4 grid;           // middle of the first key, from one to the next
    float4 pane, film;     // the glass around the long display: half its size, corners, 1 = it is only the opening; its picture: size, offset, corners of the display
    float4 back;           // z of the flat back, of its rubber, of the floor of the slot, of the seam
    float4 stand, slot;    // middle and half the size of the folded stand or the rubber, and of the slot for the cable
    float4 house;          // the box behind the slab: half its size, corners, z of the slab's back. 0 = there is none
    float4 pit, dial; };   // the trough of the dials: middle and half its size; the first dial, from one to the next, half its width
struct V { float4 at [[position]]; float3 p; float3 n [[centroid_perspective]]; float3 view [[centroid_perspective]]; uint i [[flat]]; };
#ifdef LIGHT
#define EACH centroid_perspective
constant int BOUNCES = 2;
#else
#define EACH sample_perspective
constant int BOUNCES = 4;
#endif
struct K { float4 at [[position]]; float3 p [[EACH]]; float3 n [[EACH]]; float3 view [[EACH]]; uint i [[flat]]; };      // every sample on its own: fine lines in the clear keys
constant float IOR = 1.49;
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
    float bowl = u.pit.z > 0 && in.p.z > -8 && n.z > -0.1 ? box(p - u.pit.xy, u.pit.zw, u.glow.y) : 1e3;          // < 0: in the trough of the dials
    bool front = (n.z > 0.4 && in.p.z > -2.6) || bowl < 0.02;
    float tilted = smoothstep(0.0, 0.8, u.eye.z);
    if (front) {
        if (u.house.x == 0) n = normalize(float3(n.xy * mix(u.shell.r > 0.2 ? 1.5 : 2.6, 1.0, tilted), n.z));          // the hollow is so shallow that straight from the front nothing would show it
        else n = normalize(n + float3(p / u.shape.xy * float2(0.10, 0.17) * (1 - tilted), 0));                                       // and a flat face would be one flat color
        float3 L = light(0).to * R;                                // where the main light is, seen from the deck
        float2 drift = L.xy / max(0.35, L.z);
        float2 at = float2(p.x - u.grid.x, u.grid.y - p.y) / u.grid.zw; int cols = int(u.count.z), rows = int(u.count.x) / cols, x0 = int(floor(at.x)), y0 = int(floor(at.y));
        for (int j = 0; j < 4; j++) {                              // the four keys around this point
            int x = x0 + (j & 1), y = y0 + (j >> 1); if (x < 0 || y < 0 || x >= cols || y >= rows) continue;
            int i = y * cols + x; float2 q = p - keys[i].xy; if (max(abs(q.x), abs(q.y)) > 16) continue;
            float d = box(q, mix(u.well.y, u.well.x, tilted), u.key.z), high = u.key.w + keys[i].z;
            shadow *= mix(1.0, 0.30, 1 - smoothstep(-0.6, 0.5 + high * 0.75, box(q + drift * high * 0.75, u.key.x, u.key.y + 0.2)));
            dark *= 1 - 0.42 * exp(-max(d, 0.0) / 0.9);
            hole = max(hole, 1 - smoothstep(-px, px, d)); if (u.eye.y > 0.5) open = max(open, 1 - smoothstep(-px, px, d + u.well.w));
            float rim = 1 - smoothstep(0.0, 0.42, d); if (d > -0.1 && rim > 0) n = normalize(n - float3(away(q, u.well.x, u.key.z), 0) * rim * 0.75);
        }
        if (u.count.w > 0) {                                       // the dials: their shadow, and it is darker around their feet and down in the trough
            float x = clamp(round((p.x - u.dial.x) / u.dial.z), 0.0, u.count.w - 1); float2 q = p - float2(u.dial.x + x * u.dial.z, u.dial.y);
            shadow *= mix(1.0, 0.25, 1 - smoothstep(-2.5, 5.0, length(q + drift * 2.4) - u.dial.w)); dark *= 1 - 0.6 * exp(-max(length(q) - u.dial.w, 0.0) / 2.2);
            dark *= mix(0.55, 1.0, smoothstep(-6.5, 0.0, in.p.z));
        }
        if (u.bar.z > 0) {                                         // the Infobar lies a little deeper, behind a flat pane. The touch strip lies in a larger piece of black glass
            float2 q = p - u.bar.xy, h = u.bar.zw; float d = box(q, u.pane.xy, u.pane.z); float in_ = 1 - smoothstep(-px, px, d);
            float rim = 1 - smoothstep(0.0, 0.35, d); if (d > -0.1 && rim > 0) n = normalize(n - float3(away(q, u.pane.xy - 0.1, u.pane.z), 0) * rim * 0.75);
            if (in_ > 0) {
                float3 v = -(e * R), r = refract(v, float3(0, 0, 1), 1 / IOR); float2 s = q + v.xy / max(0.2, -v.z) * 0.35 * u.pane.w + r.xy / max(0.2, -r.z) * 0.75;
                float w = box(s, h - 0.14 * (1 - tilted), u.film.w), see = 1 - smoothstep(-px, px, w);
                if (u.eye.y > 0.5) open = in_ * see; else through = bar.sample(smooth, float2(0.5 + (s.x - u.film.z) / u.film.x, 0.5 - s.y / u.film.y)).rgb * see * in_;
                // the wall of the opening mirrors the picture a little
                if (u.eye.y < 0.5 && see < 1 && u.pane.w > 0) { float2 m = s - 2 * w * away(s, h, u.film.w); through += (1 - see) * in_ * 0.10 * bar.sample(smooth, float2(0.5 + (m.x - u.film.z) / u.film.x, 0.5 - m.y / u.film.y), level(2)).rgb; }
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
        dark *= 1 - 0.85 * smoothstep(0.14 + w, 0.14 - w * 0.2, abs(z - u.back.w));
        n = normalize(n + float3(0, 0, 1) * 0.5 * (smoothstep(0.42, 0.14, abs(z - u.back.w)) * sign(z - u.back.w)));
        dark *= mix(1.0, 0.55, smoothstep(-6.0, -22.0, z) * (1 - smoothstep(0.3, 0.9, -in.n.z)));
        if (u.house.x > 0 && in.n.z < -0.5 && z < u.house.w + 0.2) dark *= 1 - 0.65 * exp(-max(box(p, u.house.xy, u.house.z), 0.0) / 2.0);          // the corner between slab and box
        if (z < u.back.y) {                                            // the rubber sole of the folded stand, a little uneven like all rubber, or it would be one flat color
            float2 q = (p - u.stand.xy) / u.stand.zw; paint = u.shell.r > 0.2 ? float3(0.20) : float3(0.0105); rough = 0.85;
            n = normalize(n + float3(q * 0.30, 0)); dark *= 1 + (fract(sin(dot(floor(p * 5), float2(39.346, 11.135))) * 43758.5453) - 0.5) * 0.16 * saturate(1.4 - px * 7);
        }
        else if (z > u.back.x - 0.02 && z < u.back.z) {
            float4 S = u.slot; float sr = min(3.5, min(S.z, S.w)); dark *= 1 - 0.75 * exp(-max(box(p - u.stand.xy, u.stand.zw, u.glow.z), 0.0) / 1.3);
            float2 q = p - S.xy; float d = box(q, S.zw, sr), in_ = 1 - smoothstep(-px, px, d), rim = 1 - smoothstep(0.0, 0.5, d);
            if (d > -0.1 && rim > 0) n = normalize(n - float3(away(q, S.zw, sr), 0) * rim * 0.75);
            if (in_ > 0) {                                         // look into the slot: its walls or its floor
                float3 v = -(e * R), m = float3(0, 0, -1); float l = length(v.xy), t = v.z > 0.02 ? (u.back.z - z) / v.z : 1e5, side = l > 1e-4 ? wall(q, v.xy / l, S.zw, sr) / l : 1e5;
                if (side < t) { t = side; m = float3(-away(q + v.xy * t, S.zw, sr), 0); }
                through = paint * lit(normalize(R * m), 1) * exp(-max(0.0, v.z * t) / 5) * 0.8 * in_; hole = in_;
            }
        }
    }
    float3 N = normalize(R * n), r = reflect(-e, N); float f = fresnel(dot(N, e), 0.04);
    float3 c = (paint * lit(N, shadow) + mirror(r, rough) * mix(f, mix(0.022, 0.0105, tilted), rough) * mix(0.45, 1.0, shadow)) * dark;
    float grain = fract(sin(dot(floor(p * 9), float2(12.9898, 78.233))) * 43758.5453); c *= 1 + (grain - 0.5) * 0.035;
    c = mix(c, float3(0.0018), hole) + through + add;
    if (u.eye.y > 0.5) c = mix(c, add, open);
    return float4(c, 1 - open);
}

// ---------- clear keys ----------
vertex K blockV(uint id [[vertex_id]], uint i [[instance_id]], const device Corner* c [[buffer(0)]], constant U& u [[buffer(1)]], constant float4* keys [[buffer(2)]]) {
    K o; o.p = c[id].at; o.n = c[id].normal; float3 w = o.p + float3(keys[i].xy, keys[i].z); o.view = (u.turn * float4(w - u.pivot.xyz, 0)).xyz; o.i = i; o.at = u.clip * float4(o.view, 1);
    // the hole is only painted on the case, and the hollow top of a flat key goes below it when pressed. So it stays where it is on the screen, but counts as higher:
    // moved towards the eye until it would be 0.5 mm above the case. Straight up would not be enough, seen from the side
    float lift = max(0.0, 0.5 - u.key.w - keys[i].z);
    if (lift > 0) { float3 e = eye(o.view, u) * float3x3(u.turn[0].xyz, u.turn[1].xyz, u.turn[2].xyz); w += e * lift / max(0.15, e.z); float4 a = u.clip * float4((u.turn * float4(w - u.pivot.xyz, 0)).xyz, 1); o.at.z = a.z / a.w * o.at.w; }
    return o;
}
/// what a ray inside the clear block gets to see: rgb of the display, a = how much of it came straight through
static float4 inside(constant U& u, float3 p, float3 d, float down, float half_, float round_, texture2d<float> show, float blur) {
    float floor_ = u.shape.w - 0.8, CAP = u.key.x, ROUND = u.key.y, SIDE = u.well.z, much = 1; float straight = 1;
    for (int k = 0; k < BOUNCES; k++) {                                   // the sides mirror
        if (d.z > -0.02) return 0;
        float l = length(d.xy), to = (floor_ - p.z) / d.z, t = l > 1e-4 ? wall(p.xy, d.xy / l, CAP, ROUND) / l : 1e5;
        if (t >= to) { p += d * to; break; }
        p += d * t; float2 n = -away(p.xy, CAP, ROUND); float c = -dot(d.xy, n), s2 = (1 - c * c) * IOR * IOR;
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
    float3 c = show.sample(smooth, float2(0.5 + at.x / SIDE, 0.5 - at.y / SIDE), bias(blur + mirrored)).rgb;
    return float4(c * much * wet, much * (1 - mirrored) * straight);
}
fragment float4 blockF(K in [[stage_in]], constant U& u [[buffer(1)]], constant float4* keys [[buffer(2)]], texture2d<float> show [[texture(0)]]) {
    float3x3 R = float3x3(u.turn[0].xyz, u.turn[1].xyz, u.turn[2].xyz);
    float3 n = normalize(in.n), e = eye(in.view, u), v = -(e * R), N = normalize(R * n); float down = keys[in.i].z;
    float f = fresnel(dot(N, e), 0.04);
    float3 shine = mirror(reflect(-e, N), 0.02) * f;
    float flat_ = 1 - smoothstep(0.0, 0.8, u.eye.z); float4 got = inside(u, in.p, refract(v, n, 1 / IOR), down, mix(u.show.x, u.show.y, flat_), mix(u.show.z, u.show.w, flat_), show, 0);
    float edge = box(in.p.xy, u.key.x, u.key.y), keep = mix(1.0, smoothstep(-0.16, -0.62, edge), flat_); got *= keep;            // black where the block goes down into the case
    // light that enters at the rim and leaves again: the bright line around every key
    float rim = smoothstep(-1.4, -0.1, edge);
    float3 back = mirror(normalize(N * float3(-1, -1, 1)), 0.25) * 0.05 * rim;
    if (u.eye.y > 0.5) return float4(shine + back, 1 - got.a * (1 - f));
    return float4(got.rgb * (1 - f) + shine + back, 1);
}

// ---------- dials: turned metal, ribbed at the side ----------
struct D { float4 at [[position]]; float3 p; float3 n [[centroid_perspective]]; float3 view [[centroid_perspective]]; float turn [[flat]]; };
vertex D dialV(uint id [[vertex_id]], uint i [[instance_id]], const device Corner* c [[buffer(0)]], constant U& u [[buffer(1)]], constant float4* dials [[buffer(4)]]) {
    D o; o.p = c[id].at; o.n = c[id].normal; o.view = (u.turn * float4(o.p + float3(dials[i].xy, dials[i].z) - u.pivot.xyz, 0)).xyz; o.turn = dials[i].w; o.at = u.clip * float4(o.view, 1); return o;
}
fragment float4 dialF(D in [[stage_in]], constant U& u [[buffer(1)]]) {
    float3x3 R = float3x3(u.turn[0].xyz, u.turn[1].xyz, u.turn[2].xyz);
    float3 n = normalize(in.n), e = eye(in.view, u); float r = length(in.p.xy), px = length(fwidth(in.p.xy)) + 1e-4; float2 o = in.p.xy / max(r, 1e-3);
    float flat_ = 1 - smoothstep(0.0, 0.8, u.eye.z), side = 1 - smoothstep(0.05, 0.3, n.z), dark = 1, spread = mix(0.10, 0.19, flat_);          // straight from the front no light would reach them
    if (side > 0) {                                               // the ribs turn with it. Where they get too fine to see they melt into one
        float a = (atan2(in.p.y, in.p.x) + in.turn) * 72, much = side * smoothstep(1.1, 0.35, px) * smoothstep(11.6, 11.3, in.p.z);
        n = normalize(n + float3(float2(-o.y, o.x) * cos(a) * 0.55 * much, 0)); dark *= 1 - 0.35 * much * (0.5 - 0.5 * sin(a)); spread = 0.02;
    }
    float3 c = 0; bool top = n.z > 0.9 && r < 6.6;
    // fine grooves around the middle: every light becomes a fan
    for (int i = -3; i <= 3; i++) c += mirror(reflect(-e, normalize(R * normalize(n + float3(o * float(i) * spread, 0)))), top ? 0.18 : 0.3) / 7;
    float3 N = normalize(R * n); float groove = top ? 1 + (fract(sin(floor(r * 14) * 78.233) * 43758.5453) - 0.5) * 0.22 * smoothstep(0.12, 0.04, px) : 1;
    float3 paint = u.shell.r > 0.2 ? float3(0.42) : float3(0.016, 0.016, 0.0175);
    dark *= mix(0.25, 1.0, smoothstep(-6.0, 3.0, in.p.z));         // down in the trough
    c = paint * lit(N, 1) + c * mix(fresnel(dot(N, e), 0.05), 0.075, 0.6) * groove * (top ? mix(0.8, 1.7, flat_) : 0.55);
    return float4(c * dark, 1);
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
