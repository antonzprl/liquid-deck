# Renders the logo as two big pieces of clear glass at dusk, in the light of the README pictures (docs/render/neo.py).
#   blender -b -P docs/logo/banner.py -- OUT.png [WIDTH] [SAMPLES]        README: 2560 256
# The name is written on it afterwards with title.swift, so a website can use the picture without it.
import bpy, sys, os, math, re
import numpy as np
from mathutils import Vector, Matrix
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import shape
a = sys.argv[sys.argv.index("--") + 1:]; OUT, WIDTH, SAMPLES = a[0], int(a[1]) if len(a) > 1 else 960, int(a[2]) if len(a) > 2 else 64
bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
SIDE, THICK, SOFT = 10.4, 1.9, 0.8              # how big the logo is, how thick, how round its rim
AT, TURN = Vector((5.9, 0, 0)), math.radians(-13)

def points(d, n=24):
    """the outline of an SVG path as points around the middle, y up"""
    out = []; p = None
    for c, v in re.findall(r"([MLCAZ])([^MLCAZ]*)", d):
        v = [float(x) for x in v.split()]
        if c in "ML": p = tuple(v); out.append(p)
        elif c == "C":
            for i in range(1, n + 1): t = i / n; out.append(tuple((1 - t) ** 3 * p[k] + 3 * (1 - t) ** 2 * t * v[k] + 3 * (1 - t) * t * t * v[2 + k] + t ** 3 * v[4 + k] for k in (0, 1)))
            p = tuple(v[4:])
        elif c == "A":                          # only what shape.py writes: a circle around the middle of the drop
            r, end, on = v[0], tuple(v[5:]), v[4]; m = shape.C; s = math.atan2(p[1] - m[1], p[0] - m[0]); e = math.atan2(end[1] - m[1], end[0] - m[0])
            if on and e <= s: e += 2 * math.pi
            if not on and e >= s: e -= 2 * math.pi
            for i in range(1, 4 * n + 1): w = s + (e - s) * i / (4 * n); out.append((m[0] + r * math.cos(w), m[1] + r * math.sin(w)))
            p = end
    k = SIDE / shape.SIDE; q = []
    for x, y in out:
        x, y = (x - 512) * k, (512 - y) * k
        if not q or math.dist(q[-1], (x, y)) > 1e-3: q.append((x, y))
    if math.dist(q[0], q[-1]) < 1e-3: q.pop()
    return q

def even(p, step=0.05):
    """the same outline with points at even distances"""
    p = np.array(p + [p[0]]); s = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]; n = int(s[-1] / step); t = np.linspace(0, s[-1], n, endpoint=False)
    return np.c_[np.interp(t, s, p[:, 0]), np.interp(t, s, p[:, 1])]

def pebble(name, d, mat, soft, steps=28):
    """a slab with a round rim: the outline moves inwards while it rises"""
    p = even(points(d)); t = np.roll(p, -1, 0) - np.roll(p, 1, 0); t /= np.hypot(*t.T)[:, None]; n = np.c_[t[:, 1], -t[:, 0]]
    if sum(p[:, 0] * np.roll(p[:, 1], -1) - p[:, 1] * np.roll(p[:, 0], -1)) < 0: n = -n
    for _ in range(12): n = (np.roll(n, 1, 0) + 2 * n + np.roll(n, -1, 0)) / 4
    n /= np.hypot(*n.T)[:, None]; N = len(p); v, f = [], []; h = THICK / 2; e = 2.4
    prof = [(i, z) for i, z in ((soft * (1 - max(0, math.sin(w)) ** (2 / e)), h - soft * (1 - max(0, math.cos(w)) ** (2 / e))) for w in np.linspace(0, math.pi / 2, steps))]
    for i, z in prof + [(i, -z) for i, z in reversed(prof)]: v += [(x, y, z) for x, y in p - n * i]
    R = 2 * steps
    for r in range(R - 1): f += [(r * N + i, (r + 1) * N + i, (r + 1) * N + (i + 1) % N, r * N + (i + 1) % N) for i in range(N)]
    f += [tuple(range(N)), tuple(range((R - 1) * N, R * N))[::-1]]
    m = bpy.data.meshes.new(name); m.from_pydata(v, [], f); o = bpy.data.objects.new(name, m); sc.collection.objects.link(o); m.materials.append(mat)
    bpy.context.view_layer.objects.active = o; o.select_set(True); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40)); o.select_set(False)
    o.matrix_world = Matrix.Translation(AT) @ Matrix.Rotation(TURN, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "X"); return o

def glass(name, tint):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"].inputs
    b["Base Color"].default_value = (*tint, 1); b["Roughness"].default_value = 0; b["Transmission Weight"].default_value = 1; b["IOR"].default_value = 1.46; return m

def picture(name, w, h, f):
    y, x = np.mgrid[-1:1:h * 1j, -1:1:w * 1j]; q = np.ones((h, w, 4), np.float32); q[..., :3] = f(x, y).clip(0, None)
    i = bpy.data.images.new(name, w, h, float_buffer=True); i.colorspace_settings.name = "Non-Color"; i.pixels.foreach_set(q.ravel()); i.pack(); return i
def dusk(x, y):
    """orange low on the right behind the glass, then pink, violet, and night on the left behind the name"""
    d = np.hypot((x - 0.30) * 1.45, (y + 0.22) * 1.0); at = [0, 0.12, 0.30, 0.55, 0.95]; c = np.array([(1.00, 0.36, 0.12), (0.80, 0.16, 0.20), (0.30, 0.05, 0.27), (0.075, 0.020, 0.150), (0.018, 0.006, 0.045)])
    u = np.linspace(-1, 3, 4001); g = np.exp(-0.5 * (np.arange(-300, 301) / 55) ** 2); g /= g.sum()          # softened, or the eye sees a ring where the slope changes
    return np.stack([np.interp(d, u, np.convolve(np.pad(np.interp(abs(u), at, c[:, k]), 300, mode="edge"), g, "valid")) for k in range(3)], -1)
def lamp(loc, w, h, power, color):
    l = bpy.data.lights.new("light", "AREA"); l.energy = power; l.color = color; l.shape = "RECTANGLE"; l.size = w; l.size_y = h
    o = bpy.data.objects.new("light", l); sc.collection.objects.link(o); o.location = loc; o.rotation_euler = (AT - Vector(loc)).to_track_quat("-Z", "Y").to_euler(); o.visible_camera = o.visible_transmission = False

L, D = shape.shapes()
pebble("keys", L, glass("clear", (1, 1, 1)), SOFT); pebble("drop", D, glass("drop", (1, 1, 1)), SOFT * 1.15)
m = bpy.data.materials.new("sky"); m.use_nodes = True; t = m.node_tree; t.nodes.clear(); e = t.nodes.new("ShaderNodeEmission"); i = t.nodes.new("ShaderNodeTexImage"); i.image = picture("sky", 1024, 512, dusk); i.interpolation = "Cubic"; i.extension = "EXTEND"
o = t.nodes.new("ShaderNodeOutputMaterial"); e.inputs["Strength"].default_value = 1.0; t.links.new(i.outputs["Color"], e.inputs["Color"]); t.links.new(e.outputs["Emission"], o.inputs["Surface"])
s = bpy.data.meshes.new("sky"); s.from_pydata([(-300, 45, -150), (300, 45, -150), (300, 45, 150), (-300, 45, 150)], [], [(0, 1, 2, 3)]); s.uv_layers.new(); s.materials.append(m)
for l, uv in zip(s.uv_layers.active.data, [(-2, -2), (3, -2), (3, 3), (-2, 3)]): l.uv = uv
sc.collection.objects.link(bpy.data.objects.new("sky", s))
w = bpy.data.worlds.new("world"); w.use_nodes = True; sc.world = w; w.node_tree.nodes["Background"].inputs[0].default_value = (0.10, 0.07, 0.20, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.25
lamp((-16, -14, 20), 26, 3, 9000, (0.94, 0.92, 1.0)); lamp((-26, 4, 2), 3, 26, 7000, (0.55, 0.40, 1.0)); lamp((34, 6, -2), 4, 26, 9000, (1.0, 0.50, 0.28)); lamp((6, 16, 24), 30, 5, 8000, (1.0, 0.85, 0.86))
c = bpy.data.cameras.new("camera"); c.lens = 60; o = bpy.data.objects.new("camera", c); sc.collection.objects.link(o); sc.camera = o; o.location = (0, -40, 0); o.rotation_euler = (math.pi / 2, 0, 0)

sc.render.engine = "CYCLES"; cy = sc.cycles; p = bpy.context.preferences.addons["cycles"].preferences
try: p.compute_device_type = "METAL"; p.get_devices(); [setattr(d, "use", d.type == "METAL") for d in p.devices]; cy.device = "GPU"
except Exception as x: print("no GPU:", x)
cy.samples = SAMPLES; cy.use_adaptive_sampling = True; cy.adaptive_threshold = 0.01; cy.use_denoising = True; cy.max_bounces = 20; cy.transmission_bounces = 16; cy.caustics_refractive = cy.caustics_reflective = False; cy.sample_clamp_indirect = 6
r = sc.render; r.resolution_x = WIDTH; r.resolution_y = WIDTH // 2; r.filepath = OUT; r.image_settings.file_format = "PNG"; r.image_settings.color_depth = "16"; r.dither_intensity = 1.5; sc.view_settings.view_transform = "Standard"
bpy.ops.render.render(write_still=True)

# what is bright glows a little, and fine grain keeps the dark sky free of steps
im = bpy.data.images.load(OUT); im.colorspace_settings.name = "Non-Color"; w, h = im.size; q = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(q); I = q.reshape(h, w, 4)[..., :3].astype(np.float64); k = w / 2400
fy, fx = np.fft.fftfreq(2 * h)[:, None], np.fft.rfftfreq(2 * w)[None]
def blur(a, s): p = np.pad(a, ((h // 2, h - h // 2), (w // 2, w - w // 2)), mode="symmetric"); return np.fft.irfft2(np.fft.rfft2(p) * np.exp(-2 * (math.pi * s) ** 2 * (fx ** 2 + fy ** 2)), s=p.shape)[h // 2: h // 2 + h, w // 2: w // 2 + w]
hot = I * np.clip((I.max(-1, keepdims=True) - 0.55) / 0.45, 0, 1)
for z, r in ((0.14, 7), (0.12, 28), (0.10, 110)): I = 1 - (1 - I) * (1 - (z * np.stack([blur(hot[..., c], r * k) for c in range(3)], -1)).clip(0, 1))
I += (blur(np.random.default_rng(5).normal(0, 1, (h, w)), 0.5) * 0.006)[..., None]
q.reshape(h, w, 4)[..., :3] = np.clip(I, 0, 1); o = bpy.data.images.new("done", w, h); o.pixels.foreach_set(q); o.filepath_raw = OUT; o.file_format = "PNG"; o.save()
