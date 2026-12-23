# Makes docs/neo-desk.jpg: takes a picture an AI image generator made from our desk render, and puts the render's exact displays and monitor back on it.
#   blender -b -Y -P docs/render/photo.py -- AI.png RENDER.png OUTLINE.json OUT.png
# RENDER.png is the look `desk` of neo.py, OUTLINE.json what neo.py writes for the same look with NEO_OUTLINE=OUTLINE.json. The generator got the render as its reference, so
# both have the same view, about a pixel apart: `fit` finds the rest. It makes up text on displays and keys, never use its picture without this.
import bpy, sys, json, math, numpy as np
AI, RE, JS, OUT = sys.argv[sys.argv.index("--") + 1:][:4]
def load(p, w=None):
    i = bpy.data.images.load(p)
    if w and i.size[0] != w: i.scale(w, round(w * i.size[1] / i.size[0]))
    q = np.empty(i.size[0] * i.size[1] * 4, np.float32); i.pixels.foreach_get(q); return q.reshape(i.size[1], i.size[0], 4)[::-1, :, :3].astype(np.float64)
A = load(AI); h, w = A.shape[:2]; R = load(RE); H, W = R.shape[:2]; J = json.load(open(JS))
def blur(a, s):
    r = max(1, int(3 * s)); k = np.exp(-np.arange(-r, r + 1) ** 2 / (2 * s * s)); k /= k.sum(); f = lambda m, ax: np.apply_along_axis(lambda v: np.convolve(np.pad(v, r, mode="edge"), k, "valid"), ax, m); return f(f(a, 0), 1)
def sample(I, x, y):
    hh, ww = I.shape[:2]; x = np.clip(x, 0, ww - 1.001); y = np.clip(y, 0, hh - 1.001); a, b = x.astype(int), y.astype(int); u, v = (x - a), (y - b)
    if I.ndim == 3: u, v = u[..., None], v[..., None]
    return (I[b, a] * (1 - u) + I[b, a + 1] * u) * (1 - v) + (I[b + 1, a] * (1 - u) + I[b + 1, a + 1] * u) * v
if W > w * 1.3: Rs = np.stack([blur(R[..., c], 0.42 * W / w) for c in range(3)], -1)
else: Rs = R
def edges(I): g = I.mean(-1); gy, gx = np.gradient(blur(g, 1.0)); return np.hypot(gx, gy)
EA = edges(A); yy, xx = np.mgrid[0:h, 0:w].astype(float); Rw = sample(Rs, (xx + 0.5) / w * W - 0.5, (yy + 0.5) / h * H - 0.5); ER = edges(Rw)
def fit(box, name):
    x0, y0, x1, y1 = [int(v) for v in (box[0] * w, box[1] * h, box[2] * w, box[3] * h)]; x0, y0, x1, y1 = max(x0, 2), max(y0, 2), min(x1, w - 2), min(y1, h - 2)
    X, Y = np.meshgrid(np.arange(x0, x1), np.arange(y0, y1)); T = EA[y0:y1, x0:x1]; T = T - T.mean(); cx, cy = (x0 + x1) / 2, (y0 + y1) / 2; best = (-9, 0, 0, 1, 0)
    def score(p):
        dx, dy, s, r = p; c, d = math.cos(r) * s, math.sin(r) * s; u, v = X - cx, Y - cy; q = sample(ER, cx + c * u - d * v + dx, cy + d * u + c * v + dy); q = q - q.mean(); return (q * T).sum() / math.sqrt((q * q).sum() * (T * T).sum() + 1e-9)
    p = np.zeros(4); p[2] = 1; step = np.array([w / 60, w / 60, 0.02, 0.02]); sc_ = score(p)
    for _ in range(60):
        moved = False
        for i in range(4):
            for sg in (1, -1):
                q = p.copy(); q[i] += sg * step[i]; t = score(q)
                if t > sc_: p, sc_, moved = q, t, True
        if not moved: step /= 2
        if step[0] < 0.02: break
    print("FIT %-6s dx %.2f dy %.2f scale %.4f turn %.4f match %.3f" % (name, *p, sc_)); return p, (cx, cy)
def mask(poly, soft):
    P = np.array(poly) * [w, h]; m = np.zeros((h, w)); n = 3
    x0, x1 = int(max(0, P[:, 0].min() - 2)), int(min(w, P[:, 0].max() + 3)); y0, y1 = int(max(0, P[:, 1].min() - 2)), int(min(h, P[:, 1].max() + 3))
    if x1 <= x0 or y1 <= y0: return m
    X, Y = np.meshgrid(np.arange(x0 * n, x1 * n) / n + 0.5 / n, np.arange(y0 * n, y1 * n) / n + 0.5 / n); ins = np.zeros(X.shape, bool)
    for (a, b), (c, d) in zip(P, np.roll(P, -1, 0)):
        t = (b > Y) != (d > Y); ins ^= t & (X < (c - a) * (Y - b) / ((d - b) or 1e-9) + a)
    m[y0:y1, x0:x1] = ins.reshape(y1 - y0, n, x1 - x0, n).mean((1, 3)); return blur(m, soft) if soft else m
def lay(polys, box, name, soft):
    global A
    p, (cx, cy) = fit(box, name); c, d = math.cos(p[3]) * p[2], math.sin(p[3]) * p[2]; u, v = xx - cx, yy - cy; X, Y = cx + c * u - d * v + p[0], cy + d * u + c * v + p[1]
    src = sample(Rs, (X + 0.5) / w * W - 0.5, (Y + 0.5) / h * H - 0.5); m0 = sum(mask(q, 0) for q in polys).clip(0, 1); m = sample(blur(m0, soft) if soft else m0, X, Y)[..., None]; A = A * (1 - m) + src * m
def box(ps, pad): q = np.array([v for p in ps for v in p]).clip(0, 1); return (q[:, 0].min() - pad, q[:, 1].min() - pad, q[:, 0].max() + pad, q[:, 1].max() + pad)
face = J["keys"] + [J["bar"]] + J["lights"]; lay(face, box([J["body"]], 0.01), "neo", w / 900)
grain = lambda I: float(np.median(np.abs(I.mean(-1) - blur(I.mean(-1), 1.5)))) * 1.48
if J["screen"]:
    Rs = np.stack([blur(Rs[..., c], 1.3 * Rs.shape[1] / w) for c in range(3)], -1)          # it is out of focus anyway, and must not be the only thing with grain
    lay([J["screen"]], (0.0, 0.0, 0.54, 0.31), "screen", w / 1600)
print("GRAIN monitor %.4f wall %.4f" % (grain(A[int(h * 0.02):int(h * 0.13), int(w * 0.35):int(w * 0.46)]), grain(A[int(h * 0.05):int(h * 0.2), int(w * 0.84):int(w * 0.99)])))
N = blur(np.random.default_rng(7).normal(0, 1, (h, w)), 0.6); N /= N.std(); A = A + (N * 0.0075 * (1.25 - A.mean(-1).clip(0, 1)))[..., None]          # the same fine grain over everything
w, h = int(w * 0.985) // 16 * 16, int(w * 0.985) // 16 * 9; A = A[:h, :w]          # without the cut off keys at the bottom
o = bpy.data.images.new("o", w, h); q = np.ones((h, w, 4), np.float32); q[..., :3] = np.clip(A, 0, 1)[::-1]; o.pixels.foreach_set(q.ravel()); o.filepath_raw = OUT; o.file_format = "PNG"; o.save()
