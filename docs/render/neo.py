# Builds a Stream Deck Neo in Blender and renders it with a real picture of Liquid Deck's glass on its display. The look `family` shows all models.
#   NEO_WALL=WALLPAPER.png blender -b -P docs/render/neo.py -- SCREEN.png OUT.png [look] [width] [samples] [black|white] [save.blend]
# SCREEN.png is what the test command `room` writes (NEO_UNIT=4 or 8, NEO_CLOCK=9:41), 480 x 320 key units. Looks: see LOOKS at the end.
# README: `hero` and `close` (2560 128), `app` and `window` (2560 80), which need a picture of the window as NEO_WALL, taken with NEO_ZOOM=2. The looks on a desk need a picture for the monitor as NEO_WALL, and NEO_KIT: a folder with
# free scans from polyhaven.com (CC0), which are not part of this project: room/lythwood_room_8k.hdr, oak/oak_veneer_01_{diff,rough,nor_gl}_4k.jpg,
# potted_plant_04/ and binder_notebook/ (Blender files in 2k with their textures).
# Body: x right, y up, z out of the face, in millimetres, 0,0 = middle of the face. 107 x 78 x 26 mm is Elgato's number,
# the rest was measured on photos of a real one. The app builds the same shape in app/Solid.swift: change both together.
# The other models are not written down here: `LiquidDeck --solid FOLDER` writes their shapes as MODEL.json, and `family` builds them from that.
import bpy, sys, math, os
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
SCREEN, OUT = a[0], a[1]
LOOK = a[2] if len(a) > 2 else "hero"
WIDTH = int(a[3]) if len(a) > 3 else 960
SAMPLES = int(a[4]) if len(a) > 4 else 64
BLACK = len(a) < 6 or a[5] == "black"
S = 0.1                       # 1 Blender unit = 1 cm
U = 20 / 126                  # mm per key unit: keys are 20 mm apart
W, H = 107, 78
FACE = -2.2                   # the middle of the face lies this much below its edge
TOP = FACE + 1.9              # the clear keys stick out this much
COLS, ROWS = [-30, -10, 10, 30], [18.2, -1.8]
BAR_Y, DOTS_Y = -18.9, -24.2
TILT = math.radians(50)

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

# ---------- shapes ----------
def ring(w, h, r, n=12, e=2.25, bow=0.0):
    """rounded rectangle, counterclockwise; e > 2 makes the corners continuous like Apple's, bow bends the sides outwards"""
    p = []
    for k, (sx, sy) in enumerate([(1, 1), (-1, 1), (-1, -1), (1, -1)]):
        for i in range(n + 1):
            t = math.pi / 2 * i / n
            c, s = math.cos(t) ** (2 / e), math.sin(t) ** (2 / e)
            if k % 2: c, s = s, c
            p.append((sx * (w / 2 - r + r * c), sy * (h / 2 - r + r * s)))
    q = []                    # points along the sides too, for the bow
    for i, (x, y) in enumerate(p):
        q.append((x, y))
        if i % (n + 1) == n:
            X, Y = p[(i + 1) % len(p)]
            q += [(x + (X - x) * j / 12, y + (Y - y) * j / 12) for j in range(1, 12)]
    return [(x + bow * (x / (w / 2)) * (1 - (2 * y / h) ** 2), y + bow * (y / (h / 2)) * (1 - (2 * x / w) ** 2)) for x, y in q]

def even(p, n):
    """the same outline with n points at equal distances: uneven ones make reflections wavy"""
    d = [0]
    for i in range(len(p)): d.append(d[-1] + math.dist(p[i], p[(i + 1) % len(p)]))
    q, i = [], 0
    for k in range(n):
        t = d[-1] * k / n
        while d[i + 1] <= t: i += 1
        u = (t - d[i]) / (d[i + 1] - d[i]); (x, y), (X, Y) = p[i], p[(i + 1) % len(p)]; q.append((x + (X - x) * u, y + (Y - y) * u))
    return q

def mesh(name, v, f, mat, smooth=35):
    m = bpy.data.meshes.new(name); m.from_pydata([[c * S for c in p] for p in v], [], f); m.validate(); m.update()
    o = bpy.data.objects.new(name, m); sc.collection.objects.link(o)
    if mat: m.materials.append(mat)
    if smooth:
        m.polygons.foreach_set("use_smooth", [True] * len(m.polygons)); m.set_sharp_from_angle(angle=math.radians(smooth))
    return o

def loft(name, rings, mat, smooth=35):
    """rings: lists of 3D points of the same length, from the top to the bottom, closed at both ends"""
    n = len(rings[0]); v = [p for r in rings for p in r]
    f = [(i * n + j, (i + 1) * n + j, (i + 1) * n + (j + 1) % n, i * n + (j + 1) % n) for i in range(len(rings) - 1) for j in range(n)]
    f += [tuple(range(n)), tuple(reversed(range((len(rings) - 1) * n, len(rings) * n)))]
    return mesh(name, v, f, mat, smooth)

def slab(name, x, y, w, h, r, prof, mat, e=2.25, smooth=35, n=200):
    """prof: (inset, z) from the top to the bottom"""
    return loft(name, [[(x + px, y + py, z) for px, py in even(ring(w - 2 * i, h - 2 * i, max(0.05, r - i), n=90, e=e), n)] for i, z in prof], mat, smooth)

def plane(name, x, y, z, w, h, mat, uv=None, of=(480, 320)):
    o = mesh(name, [(x - w / 2, y - h / 2, z), (x + w / 2, y - h / 2, z), (x + w / 2, y + h / 2, z), (x - w / 2, y + h / 2, z)], [(0, 1, 2, 3)], mat, 0)
    if uv:
        l = o.data.uv_layers.new(); x0, y0, x1, y1 = uv
        for i, c in enumerate([(x0, y1), (x1, y1), (x1, y0), (x0, y0)]): l.data[i].uv = (c[0] / of[0], 1 - c[1] / of[1])
    return o

def cut(o, tools):
    for t in tools:
        m = o.modifiers.new("cut", "BOOLEAN"); m.operation = "DIFFERENCE"; m.solver = "EXACT"; m.object = t
    dg = bpy.context.evaluated_depsgraph_get(); new = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
    o.modifiers.clear(); o.data = new; new.set_sharp_from_angle(angle=math.radians(35))
    for t in tools: bpy.data.objects.remove(t)

# ---------- materials ----------
def principled(name, color, rough, **kw):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1); b.inputs["Roughness"].default_value = rough
    for k, v in kw.items(): b.inputs[k.replace("_", " ")].default_value = v
    return m

def grain(m, scale, strength, dist=0.002):
    t = m.node_tree; n = t.nodes.new("ShaderNodeTexNoise"); b = t.nodes.new("ShaderNodeBump"); c = t.nodes.new("ShaderNodeTexCoord")
    n.inputs["Scale"].default_value = scale; n.inputs["Detail"].default_value = 2; b.inputs["Strength"].default_value = strength; b.inputs["Distance"].default_value = dist
    t.links.new(c.outputs["Object"], n.inputs["Vector"]); t.links.new(n.outputs["Fac"], b.inputs["Height"]); t.links.new(b.outputs["Normal"], t.nodes["Principled BSDF"].inputs["Normal"])
    return m

shell = grain(principled("black shell", (0.021, 0.021, 0.022), 0.46) if BLACK else principled("white shell", (0.80, 0.80, 0.80), 0.42, Subsurface_Weight=0.05, Subsurface_Scale=0.05), 420, 0.05)
black = principled("black plastic", (0.004, 0.004, 0.005), 0.22)
matte = principled("display edge", (0.002, 0.002, 0.002), 0.6)
rubber = principled("rubber", (0.02, 0.02, 0.022), 0.8)
glass = principled("clear key", (1, 1, 1), 0.0, Transmission_Weight=1, IOR=1.49)

def glow(name, strength, color=None, image=None):
    m = bpy.data.materials.new(name); m.use_nodes = True; t = m.node_tree; t.nodes.clear()
    e = t.nodes.new("ShaderNodeEmission"); o = t.nodes.new("ShaderNodeOutputMaterial"); e.inputs["Strength"].default_value = strength
    if color: e.inputs["Color"].default_value = (*color, 1)
    if image:
        i = t.nodes.new("ShaderNodeTexImage"); i.image = image; i.interpolation = "Cubic"; i.extension = "EXTEND"; t.links.new(i.outputs["Color"], e.inputs["Color"])
    t.links.new(e.outputs["Emission"], o.inputs["Surface"])
    return m

def lcd(strength):
    """the display as a camera sees it: its real 480 x 320 pixels with dark lines between the rows, a backlight that is never quite black, dimmer from the side"""
    import numpy as np
    i = bpy.data.images.load(SCREEN); w, h = i.size; f = w // 480; q = np.empty(w * h * 4, np.float32); i.pixels.foreach_get(q); q = q.reshape(h, w, 4)[: 320 * f, : 480 * f].reshape(320, f, 480, f, 4).mean((1, 3))
    small = bpy.data.images.new("pixels", 480, 320); small.pixels.foreach_set(q.ravel()); small.pack()
    m = glow("lcd", strength, image=small); t = m.node_tree; n, k = t.nodes.new, t.links.new; e = t.nodes["Emission"]; im = t.nodes["Image Texture"]; im.interpolation = "Closest"
    def math_(op, x, y=None, z=None):
        o = n("ShaderNodeMath"); o.operation = op
        for v, c in zip((x, y, z), o.inputs):
            if v is None: continue
            if isinstance(v, (int, float)): c.default_value = v
            else: k(v, c)
        return o.outputs[0]
    sep = n("ShaderNodeSeparateXYZ"); k(n("ShaderNodeTexCoord").outputs["UV"], sep.inputs[0])
    row = math_("SMOOTH_MIN", math_("PINGPONG", math_("MULTIPLY", sep.outputs[1], 320), 0.5), 0.30, 0.1); col = math_("SMOOTH_MIN", math_("PINGPONG", math_("MULTIPLY", sep.outputs[0], 480), 0.5), 0.22, 0.1)
    grid = math_("MULTIPLY", math_("MULTIPLY_ADD", row, 3.0, 0.25), math_("MULTIPLY_ADD", col, 1.6, 0.70))
    fw = n("ShaderNodeLayerWeight"); fw.inputs[0].default_value = 0.5; side = math_("SUBTRACT", 1.0, math_("MULTIPLY", fw.outputs["Facing"], 0.55))
    k(math_("MULTIPLY", math_("MULTIPLY", grid, side), strength), e.inputs["Strength"])
    a = n("ShaderNodeMix"); a.data_type = "RGBA"; a.blend_type = "ADD"; a.inputs["Factor"].default_value = 1; a.inputs["B"].default_value = (0.010, 0.012, 0.018, 1); k(im.outputs["Color"], a.inputs["A"]); k(a.outputs["Result"], e.inputs["Color"])
    return m

def smooth_loft(name, w, h, r, prof, mat, n=360, bow=0.0, e=2.3, angle=30):
    """prof: (inset, z). The rings keep their points above each other, so light runs over them without waves"""
    return loft(name, [[(x, y, z) for x, y in even(ring(w - 2 * i, h - 2 * i, max(2, r - i * 0.8), n=60, e=e, bow=bow * max(0, 1 - i / 18)), n)] for i, z in prof], mat, angle)

def key(x, y, img, w=17.2, r=4.6, top=TOP, face=FACE, dip=0.12, uv=None, of=(480, 320), side=96 * U, corner=1.9):
    """a clear block with a rounded, slightly raised rim. It sits on a glossy black shaft with the display at its end"""
    def at(i): return even(ring(w - 2 * i, w - 2 * i, max(0.6, r - i), n=90, e=2.4), 288)
    rim = [(0.5 * (1 - math.sin(t * math.pi / 2 / 12)), top - 0.5 * (1 - math.cos(t * math.pi / 2 / 12))) for t in range(13)]      # a quarter of a circle
    inner = at(0.5); soft = lambda u: u * u * u * (u * (6 * u - 15) + 10); sink = lambda t: top - dip * (1 - soft(max(0, (t - 0.5) / 0.5)))          # flat in the middle and without a kink at the rim, or the picture below gets hooks
    rings = [[(x + px * t, y + py * t, sink(t)) for px, py in inner] for t in [0.02] + [i / 26 for i in range(1, 26)]] + [[(x + px, y + py, z) for px, py in at(i)] for i, z in rim]
    rings += [[(x + px, y + py, z) for px, py in at(i)] for i, z in [(0, face - 0.2), (0, face - 0.7), (0.12, face - 0.82)]]
    cap = loft("key", rings, glass, 40)
    if not uv: q = (3 + 126 * COLS.index(x), 9 + 126 * ROWS.index(y)); uv = (q[0], q[1], q[0] + 96, q[1] + 96)
    d = plane("picture", x, y, face - 2.6, side, side, img, uv, of)
    m = slab("shaft", x, y, w + 0.4, w + 0.4, r + 0.2, [(0, face - 0.9), (0, face - 2.7)], black); o = w - 3.2
    cut(m, [slab("t", x, y, o, o, corner, [(-0.15, face), (-0.15, face - 0.95), (0, face - 1.2), (0, face - 4)], None)])
    return [cap, d, m]

def build(screen_light, lights):
    display = lcd(screen_light) if PHOTO else glow("display", screen_light, image=bpy.data.images.load(SCREEN))
    # a crisp edge, from there a shallow dish that gets flat towards the keys; vertical sides, the seam, a deep round back
    dish = [(1.0 + 12.5 * t / 24, -0.02 + FACE * (1 - (1 - t / 24) ** 2.1)) for t in range(24, -1, -1)]
    prof = dish + [(0.75, -0.03), (0.5, -0.1), (0.28, -0.24), (0.12, -0.44), (0.03, -0.7), (0, -1.0), (0, -2.6), (0, -4.3), (0.03, -4.42), (0.4, -4.5), (0.4, -4.75), (0.03, -4.83), (0, -4.95),
                   (0.1, -7), (0.4, -10), (0.8, -13), (1.3, -15.5)] + [(1.3 + 8.7 * (1 - math.cos(t * math.pi / 32)), -15.5 - 9.0 * math.sin(t * math.pi / 32)) for t in range(1, 17)] + [(14, -24.9)]
    body = smooth_loft("body", W - 1.2, H - 1.2, 17.5, prof, shell, bow=0.6)
    lip = [(-0.35, FACE + 0.8), (-0.35, FACE + 0.05), (-0.2, FACE - 0.03), (-0.06, FACE - 0.12), (0, FACE - 0.3)]       # rounds the edges of the holes
    tools = [slab("t", x, y, 17.8, 17.8, 4.9, lip + [(0, -8)], None, e=2.4) for y in ROWS for x in COLS] + [slab("t", 0, BAR_Y, 36.8, 8.8, 1.7, lip + [(0, -6)], None)]
    tools += [slab("t", x, BAR_Y, 10.7, 1.7, 0.84, lip + [(0, -4)], None, e=2) for x in (-30, 30)]
    cut(body, tools); parts = [body]
    m = body.modifiers.new("flat face", "WEIGHTED_NORMAL"); m.keep_sharp = True; m.weight = 100      # or the holes leave triangles in the shading
    for y in ROWS:
        for x in COLS:
            f = slab("frame", x, y, 17.79, 17.79, 4.89, [(0, FACE - 0.3), (0, -7.8)], black, e=2.4); cut(f, [slab("t", x, y, 17.6, 17.6, 4.8, [(0, FACE + 1), (0, FACE - 3)], None, e=2.4)])
            parts += [f] + key(x, y, display)
    f = slab("bar frame", 0, BAR_Y, 36.79, 8.79, 1.69, [(0, FACE - 0.3), (0, -5.8)], black)
    cut(f, [slab("t", 0, BAR_Y, 36.5, 8.5, 1.55, [(0, FACE + 1), (0, FACE - 1.3)], None)])
    g = slab("bar glass", 0, BAR_Y, 36.6, 8.6, 1.6, [(0.2, FACE - 0.22), (0.06, FACE - 0.27), (0, FACE - 0.4), (0, FACE - 1.0)], glass)
    parts += [f, g, plane("bar picture", 0, BAR_Y, FACE - 1.1, 36.8, 8.75, display, (237 - 120.8, 291 - 28.7, 237 + 120.8, 291 + 28.7))]          # the case hides more of it on the right, see Studio.barShown
    for x, col in zip((-30, 30), lights):
        parts.append(slab("touch light", x, BAR_Y, 10.5, 1.5, 0.74, [(0.35, FACE + 0.1), (0.15, FACE + 0.06), (0, FACE - 0.08), (0, -3.5)], diffuser(col) if PHOTO else glow("light", 1.0, col), e=2))
        parts.append(loft("dot", [[(x + 0.85 * math.sin(t) * math.cos(u * math.pi / 24), DOTS_Y + 0.85 * math.sin(t) * math.sin(u * math.pi / 24), FACE - 0.3 + 0.72 * math.cos(t)) for u in range(48)] for t in [0.02] + [i * math.pi / 24 for i in range(1, 13)]], shell))

    # tipped back on its stand
    M = Matrix.Rotation(TILT, 4, "X")
    for o in parts: o.matrix_world = M @ o.matrix_world
    bpy.context.view_layer.update()
    low = min((body.matrix_world @ v.co).z for v in body.data.vertices); up = Matrix.Translation((0, 0, 0.35 - low))
    for o in parts: o.matrix_world = up @ o.matrix_world
    M = up @ M; bpy.context.view_layer.update()
    fy = min(((body.matrix_world @ v.co).z, (body.matrix_world @ v.co).y) for v in body.data.vertices)[1] / S        # where it nearly touches the table
    slab("base", 0, fy + 33.5, 90, 58, 9, [(1.0, 5.6), (0.4, 5.45), (0.1, 5.1), (0, 4.7), (0, 2.1), (0.35, 1.9)], shell)
    slab("sole", 0, fy + 33.5, 89.3, 57.3, 8.7, [(0, 1.9), (0.1, 0.0)], rubber)
    slab("hinge", 0, fy + 9, 46, 12, 2, [(0.6, 12), (0, 11), (0, 5)], shell)
    st = slab("strut", 0, 0, 29, 38, 2.2, [(0.3, 1.25), (0, 0.95), (0, -0.95), (0.3, -1.25)], shell)
    cut(st, [slab("t", 0, 10, 15.6, 38, 7.2, [(0, 4), (0, -4)], None), slab("t", 1.5, -20, 7, 11, 3, [(0, 4), (0, -4)], None)] + [slab("t", x, 17, 1.9, 12, 0.9, [(0, 4), (0, -4)], None) for x in (-11, 11)])
    st.matrix_world = Matrix.Translation((0, (fy + 39) * S, 2.3)) @ Matrix.Rotation(math.radians(86), 4, "X")
    cu = bpy.data.curves.new("cable", "CURVE"); cu.dimensions = "3D"; cu.bevel_depth = 0.21; cu.bevel_resolution = 10; cu.resolution_u = 60
    sp = cu.splines.new("BEZIER"); y0 = fy * S
    pts = [M @ Vector((0, 10 * S, -20 * S)), Vector((0.9, y0 + 7.0, 3.3)), Vector((4.0, y0 + 10.2, 0.75)), Vector((9.6, y0 + 12.4, 0.21)), Vector((13.6, y0 + 18.5, 0.21)), Vector((13.4, y0 + 29, 0.21)), Vector((9.2, 43, 0.21)), Vector((8.0, 53.2, 0.21)), Vector((8.1, 55.15, -0.35)), Vector((8.2, 55.4, -4)), Vector((8.4, 55.6, -40))] if CABLE == "desk" else \
          [M @ Vector((0, 10 * S, -20 * S)), Vector((0, y0 + 6.6, 3.9)), Vector((-0.1, y0 + 7.7, 2.2)), Vector((0.1, y0 + 5.6, 0.78)), Vector((0.2, y0 + 2.8, 0.8))] if CABLE == "loop" else \
          [M @ Vector((0, 10 * S, -20 * S)), Vector((0.6, y0 + 6.8, 3.4)), Vector((2.6, y0 + 9.0, 0.9)), Vector((9, y0 + 11.5, 0.21)), Vector((22, y0 + 17, 0.21)), Vector((40, y0 + 34, 0.21))]
    sp.bezier_points.add(len(pts) - 1)
    for b, p in zip(sp.bezier_points, pts): b.co = p; b.handle_left_type = b.handle_right_type = "AUTO"
    cable = bpy.data.objects.new("cable", cu); sc.collection.objects.link(cable); cu.materials.append(braid())
    return M

def other(name, folder, screen_light):
    """any other model, from the shape the app wrote and a picture of its displays (MODEL.png, from the test command `room`). It stands with its middle at 0, 0"""
    import json
    d = json.load(open(f"{folder}/{name}.json")); display = glow("display", screen_light, image=bpy.data.images.load(f"{folder}/{name}.png")); of = (d["wide"], d["high"]); face = d["face"]
    body = loft("body", d["rings"], shell, 30); cap, hole, hr = d["cap"], d["hole"], d["holeRound"]; parts = [body]
    lip = [(-0.35, face + 0.8), (-0.35, face + 0.05), (-0.2, face - 0.03), (-0.06, face - 0.12), (0, face - 0.3)]
    tools = [slab("t", x, y, hole, hole, hr, lip + [(0, face - 5.5)], None, e=2.4, n=120) for x, y in d["keys"]]
    if d["bar"]: x, y, w, h = d["bar"]; pw, ph, pr = d["pane"]; tools.append(slab("t", x, y, pw, ph, pr, [(-0.12, face + 0.5), (-0.12, face + 0.01), (0, face - 0.1), (0, face - 1.6)], None))
    cut(body, tools)
    m = body.modifiers.new("flat face", "WEIGHTED_NORMAL"); m.keep_sharp = True; m.weight = 100
    for (x, y), q in zip(d["keys"], d["places"]):
        f = slab("frame", x, y, hole - 0.01, hole - 0.01, hr - 0.01, [(0, face - 0.3), (0, face - 5.4)], black, e=2.4, n=120); cut(f, [slab("t", x, y, hole - 0.2, hole - 0.2, hr - 0.1, [(0, face + 1), (0, face - 3)], None, e=2.4, n=120)])
        parts += [f] + key(x, y, display, cap, d["capRound"], d["top"], face, 0.3, (q[0], q[1], q[0] + 96, q[1] + 96), of, 96 / d["mm"], 1.7)
    if d["bar"]:                  # black glass, the display lies directly under it
        q = d["places"][-1]; parts.append(slab("bar frame", x0 := d["bar"][0], y0 := d["bar"][1], pw - 0.02, ph - 0.02, pr - 0.01, [(0, face - 0.9), (0, face - 1.5)], black))
        parts += [slab("bar glass", x0, y0, pw - 0.06, ph - 0.06, pr - 0.03, [(0.25, face - 0.04), (0.08, face - 0.08), (0, face - 0.2), (0, face - 0.7)], glass), plane("bar picture", x0, y0, face - 0.85, q[2] / d["mm"], q[3] / d["mm"], display, (q[0], q[1], q[0] + q[2], q[1] + q[3]), of)]
    n = 720
    for x, y in d["dials"]:       # turned metal with ribs. Built around 0, so the grooves of its top run around its middle
        def turned(i, z): return [((d["dial"] - i - k) * math.cos(t), (d["dial"] - i - k) * math.sin(t), z) for j in range(n) for t in (2 * math.pi * j / n,) for k in ((0.11 * (0.5 - 0.5 * math.cos(72 * t)) if i == 0 and z < d["knob"][0][1] - 1.2 else 0),)]
        k = loft("dial", [turned(i, z) for i, z in d["knob"]], metal(), 40); k.matrix_world = Matrix.Translation((x * S, y * S, 0)); parts.append(k)
    M = Matrix.Rotation(TILT, 4, "X"); bpy.context.view_layer.update()
    for o in parts: o.matrix_world = M @ o.matrix_world
    bpy.context.view_layer.update(); low = min((body.matrix_world @ v.co).z for v in body.data.vertices); up = Matrix.Translation((0, 0, 0.30 - low))
    for o in parts: o.matrix_world = up @ o.matrix_world
    M = up @ M; bpy.context.view_layer.update()
    # its foot: a plain wedge from the back down to the table, nobody sees much of it
    w, h = d["house"][0] * 0.72, d["house"][1]; at = lambda y: M @ Vector((0, y * S, (d["back"] + 1) * S)); a, b = at(-h * 0.46), at(h * 0.20); side_ = [(a.y, a.z), (b.y, b.z), (b.y + 0.9, b.z - 0.7), (b.y + 2.0, 0), (a.y - 0.2, 0)]
    v = [(x / S, y / S, z / S) for x in (-w / 2 * S, w / 2 * S) for y, z in side_]; c = len(side_)
    foot = mesh("base", v, [tuple(range(c)), tuple(reversed(range(c, 2 * c)))] + [(i, c + i, c + (i + 1) % c, (i + 1) % c) for i in range(c)], shell, 30); bv = foot.modifiers.new("round", "BEVEL"); bv.width = 0.12; bv.segments = 4; parts.append(foot)
    return parts

METAL = []
def metal():
    if METAL: return METAL[0]
    m = principled("dial", (0.030, 0.030, 0.033), 0.32, Metallic=0.85, Anisotropic=0.75); t, n, k = nodes(m); g = n("ShaderNodeTangent"); g.direction_type = "RADIAL"; g.axis = "Z"; k(g.outputs[0], t.nodes["Principled BSDF"].inputs["Tangent"]); METAL.append(m); return m

ONLY = os.environ.get("NEO_ONLY", "").split()          # family: only these models, to look at one
STUDIO, RATIO, HALO, VIEW = False, 9 / 16, 1.0, "Khronos PBR Neutral"          # height of the picture, how much bright things glow
CABLE, KIT, PHOTO, ISO = "away", "", False, 1.0          # ISO: how much the sensor has to amplify the light
def diffuser(col):
    """the touch lights are milky plastic with an LED behind the middle, so they catch the light of the room too"""
    m = principled("milky", (0.42, 0.42, 0.43), 0.45, Emission_Strength=0.5); t, n, k = nodes(m); g = n("ShaderNodeTexGradient"); g.gradient_type = "SPHERICAL"; mp = n("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (1.7, 1.7, 1.7); mp.inputs["Location"].default_value = (-0.5 * 1.7, -0.5 * 1.7, -0.5 * 1.7)
    k(n("ShaderNodeTexCoord").outputs["Generated"], mp.inputs[0]); k(mp.outputs[0], g.inputs[0]); x = n("ShaderNodeMix"); x.data_type = "RGBA"; x.inputs["A"].default_value = tuple(c * 0.45 for c in col) + (1,); x.inputs["B"].default_value = (*col, 1); k(g.outputs["Fac"], x.inputs["Factor"]); k(x.outputs["Result"], t.nodes["Principled BSDF"].inputs["Emission Color"]); return m
def braid():
    """threads that run around the cable in both directions"""
    m = principled("cable", (0.018, 0.018, 0.02) if BLACK else (0.66, 0.66, 0.67), 0.62); t = m.node_tree; n = t.nodes.new; k = t.links.new
    uv = n("ShaderNodeTexCoord"); sep = n("ShaderNodeSeparateXYZ"); k(uv.outputs["UV"], sep.inputs[0]); waves = []
    for sign in (1, -1):
        ma = n("ShaderNodeMath"); ma.operation = "MULTIPLY_ADD"; k(sep.outputs["X"], ma.inputs[0]); ma.inputs[1].default_value = 130 * 2 * math.pi
        mb = n("ShaderNodeMath"); mb.operation = "MULTIPLY"; k(sep.outputs["Y"], mb.inputs[0]); mb.inputs[1].default_value = sign * 6 * 2 * math.pi; k(mb.outputs[0], ma.inputs[2])
        si = n("ShaderNodeMath"); si.operation = "SINE"; k(ma.outputs[0], si.inputs[0]); waves.append(si)
    mx = n("ShaderNodeMath"); mx.operation = "MULTIPLY"; k(waves[0].outputs[0], mx.inputs[0]); k(waves[1].outputs[0], mx.inputs[1])
    bu = n("ShaderNodeBump"); bu.inputs["Strength"].default_value = 1; bu.inputs["Distance"].default_value = 0.05; k(mx.outputs[0], bu.inputs["Height"]); k(bu.outputs["Normal"], t.nodes["Principled BSDF"].inputs["Normal"])
    return m

# ---------- studio ----------
GROUPS = dict(shell=("body", "base", "strut", "hinge", "sole", "cable", "dial"), keys=("key", "shaft", "frame", "bar frame", "bar glass"))
def area(loc, size, power, color=(1, 1, 1), at=(0, 0, 3), sy=None, seen=True, on=None, skip=()):
    """on: "shell" lights only the case, "keys" only the clear keys and their holes, "neo" everything except the table"""
    l = bpy.data.lights.new("light", "AREA"); l.energy = power; l.color = color; l.size = size
    if sy: l.shape = "RECTANGLE"; l.size_y = sy
    o = bpy.data.objects.new("light", l); sc.collection.objects.link(o); o.location = loc
    o.rotation_euler = (Vector(at) - Vector(loc)).to_track_quat("-Z", "Y").to_euler(); o.visible_glossy = o.visible_transmission = seen; o.visible_camera = False
    if on:
        c = bpy.data.collections.new(on); o.light_linking.receiver_collection = c
        for x in sc.objects:
            if x.type in ("MESH", "CURVE") and (x.name.split(".")[0] in GROUPS[on] if on in GROUPS else x.name != "floor") and x.name.split(".")[0] not in skip: c.objects.link(x)
    return o

def floor(color, rough, back=45, spec=0.5):
    """table and wall in one sweep"""
    prof = [(-60, 0), (back, 0)] + [(back + 25 * math.sin(t * math.pi / 40), 25 - 25 * math.cos(t * math.pi / 40)) for t in range(1, 21)] + [(back + 25, 160)]
    v = [(x, y, z) for y, z in prof for x in (-200, 200)]; f = [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(len(prof) - 1)]
    o = mesh("floor", v, f, principled("floor", color, rough, Specular_IOR_Level=spec), 80); o.scale = (10, 10, 10); return o

def camera(loc, at, lens, fstop=None, focus=None):
    c = bpy.data.cameras.new("camera"); c.lens = lens; o = bpy.data.objects.new("camera", c); sc.collection.objects.link(o); sc.camera = o
    o.location = loc; o.rotation_euler = (Vector(at) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    if fstop: c.dof.use_dof = True; c.dof.aperture_fstop = fstop; c.dof.focus_distance = (Vector(focus or at) - Vector(loc)).length

def world(color, strength):
    w = bpy.data.worlds.new("world"); w.use_nodes = True; sc.world = w; b = w.node_tree.nodes["Background"]; b.inputs[0].default_value = (*color, 1); b.inputs[1].default_value = strength

PINK = [(0.62, 0.05, 0.62), (0.80, 0.10, 0.30)]
def bright():
    """soft light from everywhere, like a product page"""
    floor((0.74, 0.77, 0.86), 0.6); world((0.88, 0.91, 1), 0.55); area((-14, 10, 34), 26, 9000); area((26, -4, 20), 14, 1600, (0.9, 0.94, 1)); area((0, -30, 30), 24, 2600)
def check():          # the angle of two photos, to compare the proportions
    build(1.0, [(0.9, 0.9, 0.9)] * 2); bright(); camera((-14, -36, 25), (0, 0.8, 3.2), 80)
def front():          # looking straight at the face, like someone in front of the desk
    M = build(1.0, [(0.9, 0.9, 0.9)] * 2); bright(); n = Vector((0, -math.sin(TILT), math.cos(TILT))); c = M @ Vector((0, 0, 0)); camera(c + n * 33, c, 70)
def side():
    global CABLE; CABLE = "loop"; build(1.0, [(0.9, 0.9, 0.9)] * 2); bright(); camera((-46, 1.5, 4), (0, 1.5, 3.2), 95)
def back():
    global CABLE; CABLE = "loop"; build(1.0, [(0.9, 0.9, 0.9)] * 2); bright(); area((0, 30, 20), 14, 3000); camera((2, 42, 9), (0, 0, 3.2), 95)
def painted(name, w, h, f):
    """a picture from a formula: f gets x and y from -1 to 1 (y up) and gives linear red, green, blue"""
    import numpy as np
    y, x = np.mgrid[-1:1:h * 1j, -1:1:w * 1j]; q = np.ones((h, w, 4), np.float32); q[..., :3] = f(np, x, y).clip(0, None)
    i = bpy.data.images.new(name, w, h, float_buffer=True); i.colorspace_settings.name = "Non-Color"; i.pixels.foreach_set(q.ravel()); i.pack(); return i
def sky(np, x, y):
    """the light of the wallpaper Dusk: orange low in the middle, then pink, violet and night"""
    d = np.hypot(x * 1.05, (y + 0.55) * 1.0)[..., None]; stops = [0, 0.14, 0.32, 0.58, 0.95]; cols = np.array([(1.00, 0.36, 0.12), (0.80, 0.16, 0.20), (0.30, 0.05, 0.27), (0.055, 0.016, 0.115), (0.0, 0.0, 0.0)])
    return np.stack([np.interp(d[..., 0], stops, cols[:, c]) for c in range(3)], -1)
def studio(back, strength, turn=0, z=40, rough=0.30):
    """a dark, slightly shiny table in front of a dusk sky far out of focus. turn: where the camera looks, so the horizon stays level"""
    global STUDIO; STUDIO = True; R = Matrix.Rotation(math.radians(-turn), 4, "Z")
    f = principled("floor", (0.010, 0.009, 0.013), rough, Specular_IOR_Level=0.45); mesh("floor", [(-3000, -1500, 0), (3000, -1500, 0), (3000, back * 10, 0), (-3000, back * 10, 0)], [(0, 1, 2, 3)], f, 0).matrix_world = R
    w = plane("sky", 0, 0, 0, 2600, 1100, glow("sky", strength, image=painted("sky", 512, 256, sky))); w.data.uv_layers.new()
    for l, uv in zip(w.data.uv_layers.active.data, [(0, 0), (1, 0), (1, 1), (0, 1)]): l.uv = uv
    w.matrix_world = R @ Matrix.Translation((0, back, z)) @ Matrix.Rotation(math.radians(90), 4, "X"); world((0.10, 0.07, 0.20), 0.05)

def dusk(on="neo", power=1.0, far=1.0):
    """the light of the studio pictures: two soft lamps above draw the hollow of the face, the dusk behind draws the edges, the keys shine by themselves. far: for more than one Neo everything is this much larger"""
    def lamp(loc, size, p, color, sy, **k): area(tuple(c * far for c in loc), size * far, p * far * far, color, sy=sy * far, **k)
    B = shell.node_tree.nodes["Principled BSDF"].inputs; B["Base Color"].default_value = (0.012, 0.012, 0.013, 1); B["Roughness"].default_value = 0.40
    black.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.10          # the walls around the displays mirror them
    lamp((13, 5, 38), 26, 6000 * power, (1.0, 0.90, 0.92), at=(0, 0, 4), sy=11, on="shell"); lamp((-15, 1, 38), 22, 4500 * power, (0.80, 0.78, 1.0), at=(0, 0, 4), sy=11, on="shell")
    lamp((0, 30, 24), 46, 60000, (1.0, 0.72, 0.62), at=(0, 2, 7), sy=8, on="shell")          # behind: runs along the upper edge
    lamp((34, 9, 10), 5, 22000, (1.0, 0.42, 0.22), at=(3, 0, 4), sy=22, on=on, skip=("cable",)); lamp((-34, 9, 11), 5, 22000, (0.48, 0.34, 1.0), at=(-3, 0, 4), sy=22, on=on)          # dusk on the right, night on the left
    lamp((-9, 16, 26), 22, 6000, (1.0, 0.95, 0.97), at=(0, 0, 5), sy=2, on=on); lamp((2, -34, 6), 36, 6500, (0.80, 0.74, 1.0), at=(0, 0, 1), sy=3, on="shell")          # a thin line in the rims of the keys, and the front of the base
    lamp((0, 30, 24), 46, 30000, (1.0, 0.80, 0.76), at=(0, 2, 7), sy=8, on="keys"); lamp((2, -34, 6), 36, 16000, (0.88, 0.84, 1.0), at=(0, 0, 4), sy=3, on="keys")          # from behind and from the front: only the rims mirror these, never the flat tops, so the displays stay clear
def hero():
    """the main picture: the black Neo at dusk"""
    build(1.25, PINK); studio(80, 0.62, 18, 27, 0.16); dusk()
    camera((-10.8, -35.0, 9.6), (0.9, 1.0, 3.95), 60, 0.22, (-0.5, -1.2, 4.6))
def close():
    """so near that you see how thick the clear keys are, and the glass Liquid Deck draws inside them"""
    M = build(1.25, PINK); studio(80, 0.62, 18, 27, 0.16); dusk(); bpy.context.view_layer.update(); on = lambda x, y, z: M @ (Vector((x, y, z)) * S)
    camera(on(-33, -43, 62), on(1.5, 4.0, FACE), 53, 0.40, on(-4, 3, 0))

def family():
    """all six models on one table, seen from higher up, so the small ones don't hide the large ones. NEO_FAMILY: the folder with a MODEL.json and a MODEL.png for each"""
    global RATIO; RATIO = 9 / 16; folder = os.environ["NEO_FAMILY"]; bpy.context.view_layer.update()
    for name, (x, y, turn) in dict(plus=(-21.2, 11.0, 10), plusxl=(-1.4, 13.5, 0), xl=(21.2, 11.0, -10), classic=(-13.4, -15.0, 7), neo=(0.8, -16.0, 0), mini=(13.0, -15.0, -7)).items():
        if ONLY and name not in ONLY: continue
        had = set(sc.objects); other(name, folder, 1.15) if name != "neo" else build(1.15, PINK)
        if "cable" in bpy.data.objects: bpy.data.objects.remove(bpy.data.objects["cable"])
        T = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(turn), 4, "Z"); bpy.context.view_layer.update()
        for o in [o for o in sc.objects if o not in had]: o.matrix_world = T @ o.matrix_world
    studio(68, 0.70, 0, 25, 0.18); dusk("neo", 1.3, 2.4)
    area((0, -62, 92), 90, 13000, (1.0, 0.86, 0.92), at=(0, -6, 5), sy=26, on="shell")          # flat faces mirror what is above the viewer: without it the ones in front stay black
    camera((0, -122, 42), (0, 0, 7.2), 66, 2.0, (0, -4, 5))

def app(neo=True):
    """the window of the app (NEO_WALL, a picture of it with NEO_ZOOM=2) on the same table, with the Neo in front of it"""
    global RATIO, HALO, VIEW; RATIO, HALO, VIEW = 11 / 16, 0.3, "Standard"          # exactly the colors of the app
    x0 = -12.7 if neo else 0.0
    if neo:
        build(1.15, PINK); turn = Matrix.Rotation(math.radians(-20), 4, "Z"); bpy.context.view_layer.update()
        for o in list(sc.objects): o.matrix_world = turn @ o.matrix_world
        dusk("neo")
    studio(80, 0.62, 0, 34, 0.17); sky_ = bpy.data.objects["sky"]; sky_.location.x = x0; sky_.scale = (2.4, 1.7, 1)
    im = bpy.data.images.load(os.environ["NEO_WALL"]); w, h = 400, 400 * im.size[1] / im.size[0]; line = ring(w, h, 26 / 1240 * w, n=24, e=2.3); up = Matrix.Translation((x0, 12, 0.45 + h * S / 2)) @ Matrix.Rotation(math.radians(90), 4, "X")
    face = mesh("window", [(x, y, 0) for x, y in line], [tuple(range(len(line)))], glow("window", 1.0, image=im), 0); uv = face.data.uv_layers.new()
    for l in face.data.loops: v = line[l.vertex_index]; uv.data[l.index].uv = (v[0] / w + 0.5, v[1] / h + 0.5)
    rim = slab("rim", 0, 0, w + 0.7, h + 0.7, 26 / 1240 * w + 0.35, [(0, -0.05), (0, -1.5)], glow("rim", 0.30, (0.80, 0.70, 0.95)), e=2.3, n=2400)
    for o in (face, rim): o.matrix_world = up; o.visible_shadow = False
    camera((x0, -85, 11.0), (x0, 12, 11.0), 70, 0.6, (x0, 4, 11.0))

# ---------- a desk ----------
def nodes(m): t = m.node_tree; return t, t.nodes.new, t.links.new

def worn(m, scale=0.5, much=0.12, dust=0.0, grey=0.30):
    """nothing real is equally shiny everywhere: smudges in the roughness, and specks of dust"""
    t, n, k = nodes(m); b = t.nodes["Principled BSDF"]; at = n("ShaderNodeTexCoord").outputs["Object"]; ro, base = b.inputs["Roughness"], b.inputs["Base Color"]
    q = n("ShaderNodeTexNoise"); q.inputs["Scale"].default_value = scale; q.inputs["Detail"].default_value = 7; q.inputs["Roughness"].default_value = 0.62; q.inputs["Distortion"].default_value = 0.8; k(at, q.inputs["Vector"])
    a = n("ShaderNodeMath"); a.operation = "MULTIPLY_ADD"; a.use_clamp = True; k(q.outputs["Fac"], a.inputs[0]); a.inputs[1].default_value = much * 2.4; a.inputs[2].default_value = ro.default_value - much * 1.2
    if ro.is_linked: k(ro.links[0].from_socket, a.inputs[2])
    k(a.outputs[0], ro)
    if dust:
        v = n("ShaderNodeTexVoronoi"); v.inputs["Scale"].default_value = 4.5; k(at, v.inputs["Vector"]); c = n("ShaderNodeSeparateColor"); k(v.outputs["Color"], c.inputs[0])
        z = n("ShaderNodeMath"); z.operation = "MULTIPLY"; k(c.outputs[0], z.inputs[0]); z.inputs[1].default_value = 0.055 * dust            # every speck has its own size, most have none
        y = n("ShaderNodeMath"); y.operation = "SUBTRACT"; k(z.outputs[0], y.inputs[0]); y.inputs[1].default_value = 0.030 * dust
        w = n("ShaderNodeMath"); w.operation = "LESS_THAN"; k(v.outputs["Distance"], w.inputs[0]); k(y.outputs[0], w.inputs[1])
        x = n("ShaderNodeMix"); x.data_type = "RGBA"; x.inputs["B"].default_value = (grey, grey, grey * 0.95, 1); x.inputs["A"].default_value = base.default_value; k(w.outputs[0], x.inputs["Factor"])
        if base.is_linked: k(base.links[0].from_socket, x.inputs["A"])
        k(x.outputs["Result"], base)
    return m

def oak(cm=80):
    """scanned oak from the kit, grain along x, with its own fine pores on top: a scan is too coarse this close"""
    m = principled("oak", (0.5, 0.3, 0.15), 0.4); t, n, k = nodes(m); b = t.nodes["Principled BSDF"]; at = n("ShaderNodeTexCoord").outputs["Object"]
    mp = n("ShaderNodeMapping"); mp.inputs["Rotation"].default_value = (0, 0, math.radians(90)); mp.inputs["Scale"].default_value = (1 / cm,) * 3; mp.inputs["Location"].default_value = (0.37, 0.21, 0)
    sp = n("ShaderNodeSeparateXYZ"); k(at, sp.inputs[0]); st = n("ShaderNodeMath"); st.operation = "DIVIDE"; k(sp.outputs[1], st.inputs[0]); st.inputs[1].default_value = 7.3; fl = n("ShaderNodeMath"); fl.operation = "FLOOR"; k(st.outputs[0], fl.inputs[0])          # glued together from staves, each cut from another place
    wn = n("ShaderNodeTexWhiteNoise"); wn.noise_dimensions = "1D"; k(fl.outputs[0], wn.inputs["W"]); of = n("ShaderNodeVectorMath"); of.operation = "MULTIPLY_ADD"; k(wn.outputs["Color"], of.inputs[0]); of.inputs[1].default_value = (190, 160, 0); k(at, of.inputs[2]); k(of.outputs[0], mp.inputs[0])
    pp = n("ShaderNodeMath"); pp.operation = "PINGPONG"; k(st.outputs[0], pp.inputs[0]); pp.inputs[1].default_value = 0.5; gap = n("ShaderNodeMapRange"); k(pp.outputs[0], gap.inputs["Value"]); gap.inputs["From Min"].default_value = 0.0; gap.inputs["From Max"].default_value = 0.0035; gap.inputs["To Min"].default_value = 0.35; gap.inputs["To Max"].default_value = 1.0
    tone = n("ShaderNodeMapRange"); k(wn.outputs["Value"], tone.inputs["Value"]); tone.inputs["To Min"].default_value = 0.80; tone.inputs["To Max"].default_value = 1.12; shade = n("ShaderNodeMath"); shade.operation = "MULTIPLY"; k(tone.outputs[0], shade.inputs[0]); k(gap.outputs[0], shade.inputs[1])
    def scan(which, raw):
        i = n("ShaderNodeTexImage"); i.image = bpy.data.images.load(KIT + "/oak/oak_veneer_01_%s_4k.jpg" % which); i.interpolation = "Cubic"; k(mp.outputs[0], i.inputs[0])
        if raw: i.image.colorspace_settings.name = "Non-Color"
        return i.outputs["Color"]
    fine = n("ShaderNodeMapping"); fine.inputs["Scale"].default_value = (2.6, 70, 1); k(at, fine.inputs[0]); q = n("ShaderNodeTexNoise"); q.inputs["Scale"].default_value = 1; q.inputs["Detail"].default_value = 4; k(fine.outputs[0], q.inputs["Vector"])
    c = n("ShaderNodeValToRGB"); k(q.outputs["Fac"], c.inputs[0]); e = c.color_ramp.elements; e[0].position, e[0].color = 0.30, (0.50, 0.44, 0.38, 1); e[1].position, e[1].color = 0.46, (1, 1, 1, 1)
    mx = n("ShaderNodeMix"); mx.data_type = "RGBA"; mx.blend_type = "MULTIPLY"; mx.inputs["Factor"].default_value = 0.55; k(scan("diff", False), mx.inputs["A"]); k(c.outputs[0], mx.inputs["B"]); sh = n("ShaderNodeVectorMath"); sh.operation = "SCALE"; k(mx.outputs["Result"], sh.inputs[0]); k(shade.outputs[0], sh.inputs["Scale"]); k(sh.outputs[0], b.inputs["Base Color"])
    ro = n("ShaderNodeMath"); ro.operation = "MULTIPLY_ADD"; k(scan("rough", True), ro.inputs[0]); ro.inputs[1].default_value = 0.55; ro.inputs[2].default_value = 0.12; k(ro.outputs[0], b.inputs["Roughness"])
    no = n("ShaderNodeNormalMap"); no.inputs["Strength"].default_value = 0.8; k(scan("nor_gl", True), no.inputs["Color"]); bu = n("ShaderNodeBump"); bu.inputs["Strength"].default_value = 0.35; bu.inputs["Distance"].default_value = 0.012; k(c.outputs[0], bu.inputs["Height"]); k(no.outputs[0], bu.inputs["Normal"]); k(bu.outputs[0], b.inputs["Normal"]); return m

def scanned(model, names, loc, turn, size=1.0):
    """objects of a scanned model from the kit, which is in metres"""
    with bpy.data.libraries.load(KIT + "/%s/%s.blend" % (model, model)) as (f, t): t.objects = [x for x in f.objects if x in names]
    for o in t.objects: sc.collection.objects.link(o); o.matrix_world = Matrix.Identity(4)
    bpy.context.view_layer.update(); lo = [min((o.matrix_world @ v.co)[i] for o in t.objects for v in o.data.vertices) for i in range(3)]; hi = [max((o.matrix_world @ v.co)[i] for o in t.objects for v in o.data.vertices) for i in range(3)]
    place(t.objects, Matrix.Translation(loc) @ Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Scale(100 * size, 4) @ Matrix.Translation((-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2])))

def room(turn, tilt, strength):
    """a photographed room: its window is the light, its furniture the background. Mirrored, so the window is on the left"""
    w = bpy.data.worlds.new("room"); w.use_nodes = True; sc.world = w; t, n, k = w.node_tree, w.node_tree.nodes.new, w.node_tree.links.new; b = t.nodes["Background"]
    e = n("ShaderNodeTexEnvironment"); e.image = bpy.data.images.load(KIT + "/room/lythwood_room_8k.hdr"); mi = n("ShaderNodeMapping"); mi.vector_type = "TEXTURE"; mi.inputs["Scale"].default_value = (-1, 1, 1); mi.inputs["Rotation"].default_value = (math.radians(tilt), 0, 0)
    mp = n("ShaderNodeMapping"); mp.inputs["Rotation"].default_value = (0, 0, math.radians(turn)); k(n("ShaderNodeTexCoord").outputs["Generated"], mi.inputs[0]); k(mi.outputs[0], mp.inputs[0]); k(mp.outputs[0], e.inputs[0])
    c = n("ShaderNodeMix"); c.data_type = "RGBA"; c.blend_type = "MULTIPLY"; c.inputs["Factor"].default_value = 1; c.inputs["B"].default_value = (0.86, 0.97, 1.32, 1); k(e.outputs[0], c.inputs["A"]); k(c.outputs["Result"], b.inputs[0]); b.inputs[1].default_value = strength

def lathe(name, prof, mat, n=96, smooth=40):
    """prof: (radius, z) from the inside of the top over the outside to the bottom, or the other way round"""
    v = [(r * math.cos(2 * math.pi * j / n), r * math.sin(2 * math.pi * j / n), z) for r, z in prof for j in range(n)]
    return mesh(name, v, [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(len(prof) - 1) for j in range(n)], mat, smooth)

def place(objects, M):
    for o in objects: o.matrix_world = M @ o.matrix_world

def keyboard(loc, turn):
    """a flat one with white keys, of no brand"""
    alu = worn(grain(principled("aluminium", (0.42, 0.42, 0.42), 0.55, Metallic=0.35), 160, 0.16), 0.4, 0.06); cap = worn(grain(principled("keycap", (0.66, 0.655, 0.635), 0.48, Subsurface_Weight=0.08, Subsurface_Scale=0.06), 130, 0.10), 0.9, 0.10, 0.8, 0.22); ink = principled("ink", (0.03, 0.03, 0.035), 0.6)
    try: font = bpy.data.fonts.load("/System/Library/Fonts/Helvetica.ttc")
    except Exception: font = None
    import random; R = random.Random(4)
    P = 19.0; parts = [slab("keyboard", 0, 0, 15 * P + 9, 6 * P + 9, 9, [(0.9, 6.0), (0.35, 5.85), (0.08, 5.5), (0, 5.0), (0, 1.0), (0.6, 0.4)], alu)]
    rows = [[("esc", 1)] + [("F%d" % i, 1) for i in range(1, 13)] + [("", 2)], [(c, 1) for c in "`1234567890-="] + [("delete", 2)], [("tab", 1.5)] + [(c, 1) for c in "QWERTYUIOP[]"] + [("\\", 1.5)],
            [("caps", 1.75)] + [(c, 1) for c in "ASDFGHJKL;'"] + [("return", 2.25)], [("shift", 2.25)] + [(c, 1) for c in "ZXCVBNM,./"] + [("shift", 2.75)],
            [("control", 1.25), ("option", 1.25), ("command", 1.5), ("", 6), ("command", 1.5), ("option", 1.25), ("<", 1.25), (">", 1)]]
    shapes = {}
    for j, row in enumerate(rows):
        x = -7.5 * P; y = (2.5 - j) * P
        for text, w in row:
            if w not in shapes:
                k = slab("cap", 0, 0, w * P - 2.4, P - 2.4, 3.2, [(1.5, 9.25), (0.9, 9.2), (0.45, 9.0), (0.18, 8.65), (0.05, 8.1), (0, 7.4), (0, 5.4)], cap, n=88); shapes[w] = k.data; bpy.data.objects.remove(k)
            o = bpy.data.objects.new("cap", shapes[w]); sc.collection.objects.link(o); o.location = ((x + w * P / 2 + R.uniform(-0.12, 0.12)) * S, (y + R.uniform(-0.12, 0.12)) * S, R.uniform(-0.012, 0.006)); o.rotation_euler = [math.radians(R.uniform(-v, v)) for v in (0.5, 0.5, 0.4)]; parts.append(o)
            if text:
                c = bpy.data.curves.new("letter", "FONT"); c.body = text; c.size = (0.74 if len(text) == 1 else 0.40); c.align_x = "CENTER"; c.align_y = "CENTER"; c.materials.append(ink)
                if font: c.font = font
                q = bpy.data.objects.new("letter", c); sc.collection.objects.link(q); q.location = ((x + w * P / 2) * S, y * S, 0.932); parts.append(q)
            x += w * P
    bpy.context.view_layer.update(); place(parts, Matrix.Translation(loc) @ Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Rotation(math.radians(2.6), 4, "X"))

def monitor(loc, turn, picture, light):
    alu = principled("stand", (0.60, 0.60, 0.62), 0.30, Metallic=1.0); w, h = 610, 350; up = 78 + h / 2
    edge = slab("monitor", 0, 0, w, h, 9, [(0.8, 0), (0.2, -0.3), (0, -1), (0, -17), (0.6, -18)], alu); pane = slab("pane", 0, 0, w - 3, h - 3, 8, [(0.2, 0.35), (0, 0.1), (0, -1)], black)
    im = plane("screen", 0, 0, 0.5, w - 17, h - 17, glow("screen", light, image=bpy.data.images.load(picture)), (0, 0, 480, 320)); parts = [edge, pane, im]
    bpy.context.view_layer.update(); place(parts, Matrix.Translation((0, 0, up * S)) @ Matrix.Rotation(math.radians(90 - 3), 4, "X"))
    parts += [slab("foot", 0, 55, 190, 170, 8, [(0.8, 5.5), (0.2, 5.3), (0, 4.6), (0, 0.4)], alu), slab("neck", 0, 62, 76, 11, 3, [(0, 300), (0, 5)], alu)]
    bpy.context.view_layer.update(); place(parts, Matrix.Translation(loc) @ Matrix.Rotation(math.radians(turn), 4, "Z"))

def speckled(m):
    """stoneware: brown iron spots under the glaze, and a surface that was turned by hand"""
    t, n, k = nodes(m); b = t.nodes["Principled BSDF"]; at = n("ShaderNodeTexCoord").outputs["Object"]
    q = n("ShaderNodeTexNoise"); q.inputs["Scale"].default_value = 11; q.inputs["Detail"].default_value = 3; k(at, q.inputs["Vector"])
    c = n("ShaderNodeValToRGB"); k(q.outputs["Fac"], c.inputs[0]); e = c.color_ramp.elements; e[0].position, e[0].color = 0.29, (0.10, 0.055, 0.03, 1); e[1].position, e[1].color = 0.345, tuple(b.inputs["Base Color"].default_value); k(c.outputs[0], b.inputs["Base Color"])
    w = n("ShaderNodeTexNoise"); w.inputs["Scale"].default_value = 0.55; w.inputs["Detail"].default_value = 2; mp = n("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (0.5, 0.5, 2.6); k(at, mp.inputs[0]); k(mp.outputs[0], w.inputs["Vector"])
    bu = n("ShaderNodeBump"); bu.inputs["Strength"].default_value = 0.35; bu.inputs["Distance"].default_value = 0.10; k(w.outputs["Fac"], bu.inputs["Height"]); k(bu.outputs[0], b.inputs["Normal"]); return m

def mug(loc, turn):
    glaze = worn(speckled(principled("glaze", (0.58, 0.555, 0.505), 0.34, Coat_Weight=0.5, Coat_Roughness=0.12)), 0.35, 0.10); r = 41
    o = [lathe("mug", [(0.1, 7), (r - 11, 7), (r - 5, 11), (r - 3.6, 18), (r - 3.6, 86)] + [(r - 1.8 - 1.8 * math.cos(t * math.pi / 8), 86 + 1.8 * math.sin(t * math.pi / 8)) for t in range(1, 8)] + [(r, 86), (r, 14), (r - 1.5, 6), (r - 6, 1.6), (r - 9, 0), (0.1, 0.6)], glaze),
         lathe("coffee", [(0.1, 80), (r - 5, 80), (r - 3.7, 80.6)], principled("coffee", (0.020, 0.008, 0.003), 0.05))]
    c = bpy.data.curves.new("handle", "CURVE"); c.dimensions = "3D"; c.bevel_depth = 0.46; c.bevel_resolution = 8; c.resolution_u = 24; sp = c.splines.new("BEZIER"); pts = [(3.8, 0, 7.2), (6.3, 0, 7.0), (6.9, 0, 4.6), (5.6, 0, 2.6), (3.8, 0, 2.1)]; sp.bezier_points.add(4)
    for b, p in zip(sp.bezier_points, pts): b.co = p; b.handle_left_type = b.handle_right_type = "AUTO"
    h = bpy.data.objects.new("handle", c); sc.collection.objects.link(h); c.materials.append(glaze); o.append(h)
    bpy.context.view_layer.update(); place(o, Matrix.Translation(loc) @ Matrix.Rotation(math.radians(turn), 4, "Z"))

def lint(count, origin, right, up, size, down, color, seed, length=(0.02, 0.10), thick=0.0011, keep=None):
    """dust: tiny fibres and crumbs that lie where a ray from above hits something. size: width and height of the area in cm"""
    import random
    R = random.Random(seed); dg = bpy.context.evaluated_depsgraph_get(); c = bpy.data.curves.new("lint", "CURVE"); c.dimensions = "3D"; c.bevel_depth = thick; c.bevel_resolution = 1; m = principled("lint", color, 0.9, Transmission_Weight=0.0); c.materials.append(m)
    o = bpy.data.objects.new("lint", c); down = down.normalized()
    for _ in range(count):
        q = origin + right * R.uniform(-size[0] / 2, size[0] / 2) + up * R.uniform(-size[1] / 2, size[1] / 2); hit, p, no, _, ob, _ = sc.ray_cast(dg, q, down)
        if not hit or (keep and not ob.name.startswith(keep)): continue
        crumb = R.random() < 0.55; L = R.uniform(0.003, 0.010) if crumb else R.uniform(*length) * R.uniform(0.5, 1); t = R.uniform(0, 2 * math.pi); bend = R.uniform(-2.2, 2.2); n = 2 if crumb else 7; f = R.uniform(2.0, 4.5) if crumb else R.uniform(0.6, 1.3)
        e1 = no.orthogonal().normalized(); e2 = no.cross(e1); s = c.splines.new("POLY"); s.points.add(n - 1); x = p + no * thick * f * 0.8
        for i in range(n):
            s.points[i].co = (*x, 1); s.points[i].radius = f; t += bend / n; x = x + (e1 * math.cos(t) + e2 * math.sin(t)) * (L / n) + no * (0 if crumb else R.uniform(-0.0006, 0.0010))
    sc.collection.objects.link(o); return o

def ripple(m, strength=0.06, scale=9.0):
    """moulded plastic is never perfectly flat: the reflection in it swims a little"""
    t, n, k = nodes(m); q = n("ShaderNodeTexNoise"); q.inputs["Scale"].default_value = scale; q.inputs["Detail"].default_value = 5; q.inputs["Roughness"].default_value = 0.7; k(n("ShaderNodeTexCoord").outputs["Object"], q.inputs["Vector"])
    b = n("ShaderNodeBump"); b.inputs["Strength"].default_value = strength; b.inputs["Distance"].default_value = 0.01; k(q.outputs["Fac"], b.inputs["Height"]); k(b.outputs["Normal"], t.nodes["Principled BSDF"].inputs["Normal"]); return m

def window(at, look, w, h, power, color):
    """soft daylight: four panes with bars between them, so that whatever is shiny shows a window"""
    f = (Vector(look) - Vector(at)).normalized(); r_ = f.cross(Vector((0, 0, 1))).normalized(); u = r_.cross(f)
    for i in (-1, 1):
        for j in (-1, 1): area(Vector(at) + r_ * i * w * 0.26 + u * j * h * 0.26, w * 0.47, power / 4, color, at=Vector(at) + r_ * i * w * 0.26 + u * j * h * 0.26 + f, sy=h * 0.47)

def cloth(cm=0.055):
    """a desk mat: threads over and under each other, a little fuzzy"""
    m = principled("cloth", (0.020, 0.020, 0.022), 0.92, Sheen_Weight=0.35, Sheen_Roughness=0.5); t, n, k = nodes(m); b = t.nodes["Principled BSDF"]; at = n("ShaderNodeTexCoord").outputs["Object"]
    wob = n("ShaderNodeTexNoise"); wob.inputs["Scale"].default_value = 3; k(at, wob.inputs["Vector"]); mv = n("ShaderNodeMix"); mv.data_type = "RGBA"; mv.blend_type = "LINEAR_LIGHT"; mv.inputs["Factor"].default_value = 0.03; k(at, mv.inputs["A"]); k(wob.outputs["Color"], mv.inputs["B"])
    mp = n("ShaderNodeMapping"); mp.inputs["Rotation"].default_value = (0, 0, math.radians(38)); k(mv.outputs["Result"], mp.inputs[0]); waves = []
    for d, size in (("X", cm), ("Y", cm * 1.6)):
        w = n("ShaderNodeTexWave"); w.bands_direction = d; w.inputs["Scale"].default_value = 0.314 / size; w.inputs["Distortion"].default_value = 0.6; w.inputs["Detail"].default_value = 1; k(mp.outputs[0], w.inputs["Vector"]); waves.append(w.outputs["Fac"])
    mx = n("ShaderNodeMath"); mx.operation = "MULTIPLY"; k(waves[0], mx.inputs[0]); k(waves[1], mx.inputs[1]); fz = n("ShaderNodeTexNoise"); fz.inputs["Scale"].default_value = 28; fz.inputs["Detail"].default_value = 6; k(at, fz.inputs["Vector"])
    ad = n("ShaderNodeMath"); ad.operation = "MULTIPLY_ADD"; k(fz.outputs["Fac"], ad.inputs[0]); ad.inputs[1].default_value = 0.7; k(mx.outputs[0], ad.inputs[2])
    bu = n("ShaderNodeBump"); bu.inputs["Strength"].default_value = 0.9; bu.inputs["Distance"].default_value = 0.02; k(ad.outputs[0], bu.inputs["Height"]); k(bu.outputs[0], b.inputs["Normal"])
    c = n("ShaderNodeValToRGB"); k(ad.outputs[0], c.inputs[0]); e = c.color_ramp.elements; e[0].position, e[0].color = 0.25, (0.008, 0.008, 0.009, 1); e[1].position, e[1].color = 1.0, (0.045, 0.044, 0.044, 1); k(c.outputs[0], b.inputs["Base Color"]); return m

def set_up(light, lights, dust=420):
    """what all pictures on a desk have in common: the Neo as it looks in use. Gives the middle of the face and its directions"""
    global CABLE, PHOTO, KIT; CABLE, PHOTO, KIT = "desk", True, os.path.abspath(os.environ["NEO_KIT"])
    b = shell.node_tree.nodes["Principled BSDF"]; b.inputs["Roughness"].default_value = 0.44
    if BLACK: b.inputs["Base Color"].default_value = (0.0125, 0.0125, 0.013, 1)
    worn(shell, 0.45, 0.06); ripple(glass, 0.05); worn(glass, 0.9, 0.05); worn(black, 0.8, 0.08); M = build(light, lights); bpy.context.view_layer.update()
    n = Vector((0, -math.sin(TILT), math.cos(TILT))); lint(dust, M @ Vector((0, 0, 0)) + n * 8, Vector((1, 0, 0)), Vector((0, math.cos(TILT), math.sin(TILT))), (10.6, 7.7), -n, (0.75, 0.72, 0.68), 5, keep=("body", "key", "bar glass"))
def crumbs(count, keep=("floor", "mat", "binder", "cap"), color=(0.62, 0.58, 0.52)):
    bpy.context.view_layer.update(); lint(count, Vector((0, 0, 30)), Vector((1, 0, 0)), Vector((0, 1, 0)), (60, 40), Vector((0, 0, -1)), color, 8, (0.05, 0.30), 0.0016, keep)
def table(): slab("floor", 0, 150, 1700, 800, 6, [(1.6, 0), (0.4, -0.5), (0, -2), (0, -26), (1, -28)], worn(oak(), 0.12, 0.10, 0.5, 0.42))
def succulent(loc, size): scanned("potted_plant_04", ("potted_plant_04_pot", "potted_plant_04_plant", "potted_plant_04_ground", "potted_plant_04_dirt"), loc, 40, size)

def desk():
    """next to the keyboard, daylight from a window on the left, taken with a phone. The monitor shows the picture NEO_WALL"""
    set_up(1.45, PINK); table(); keyboard((-22.5, -2.5, 0), 3); monitor((-20, 25, 0), 5, os.environ["NEO_WALL"], 1.15); mug((20.5, 13.5, 0), -24)
    succulent((25, 31, 0), 0.62); scanned("binder_notebook", ("binder_notebook_closed",), (19.5, -6.5, 0), -12); crumbs(500)
    room(114, 5, 0.15); window((-112, -44, 92), (0, 4, 3), 50, 80, 175000, (0.93, 0.97, 1.0))
    camera((-7.6, -31.5, 17.0), (1.7, 2.0, 6.7), 38, 0.082, (0, -0.4, 4.2)); sc.camera.rotation_euler.rotate_axis("Z", math.radians(-1.3))

def evening():
    """a snapshot at night: one warm desk lamp, a dark mat, the monitor as second light"""
    global ISO; ISO = 3.5
    set_up(0.42, [tuple(c * 0.5 for c in x) for x in PINK], 700); table(); slab("mat", 0, 60, 900, 400, 12, [(1.2, 3.0), (0.3, 2.7), (0, 2.0), (0, 0)], cloth())
    for o in list(sc.objects):
        if o.name.split(".")[0] not in ("floor", "mat"): o.location.z += 0.3
    keyboard((-22.5, -2.5, 0.3), 5); monitor((-14, 29, 0.3), 3, os.environ["NEO_WALL"], 0.5); mug((19.0, 10.0, 0.3), -38); scanned("binder_notebook", ("binder_notebook_closed",), (20.5, -8.5, 0.3), -16)
    crumbs(1500, ("mat", "binder", "cap"), (0.55, 0.52, 0.48)); room(114, 5, 0.006)
    area((-36, 10, 42), 9, 5200, (1.0, 0.63, 0.33), at=(0, -2, 0))
    camera((-6.5, -27.5, 23.0), (1.2, 2.2, 3.8), 34, 0.075, (0, -0.4, 4.4)); sc.camera.rotation_euler.rotate_axis("Z", math.radians(3.2))

def backlit():
    """morning: the window is behind the desk, its light glides over the wood towards the camera"""
    global ISO; ISO = 1.4
    set_up(1.15, PINK, 520); table(); keyboard((-22.5, -2.5, 0), 3); mug((17.5, 14.5, 0), -30); succulent((-15, 36, 0), 0.62); scanned("binder_notebook", ("binder_notebook_closed",), (20.5, -5.5, 0), -14); crumbs(700)
    room(6, 5, 0.22); window((-62, 128, 86), (0, 0, 2), 75, 100, 300000, (0.95, 0.98, 1.0)); area((60, -90, 90), 90, 26000, (1, 0.93, 0.85), at=(0, 0, 3), seen=False)
    camera((-6.6, -30.5, 15.5), (0.9, 2.0, 6.5), 38, 0.080, (0, -0.4, 4.2)); sc.camera.rotation_euler.rotate_axis("Z", math.radians(0.9))
LOOKS = dict(hero=hero, close=close, family=family, app=app, window=lambda: app(False), check=check, front=front, side=side, back=back, desk=desk, evening=evening, backlit=backlit)
LOOKS[LOOK]()

# ---------- render ----------
sc.render.engine = "CYCLES"; cy = sc.cycles
p = bpy.context.preferences.addons["cycles"].preferences
try: p.compute_device_type = "METAL"; p.get_devices(); [setattr(d, "use", d.type == "METAL") for d in p.devices]; cy.device = "GPU"
except Exception as e: print("no GPU:", e)
cy.samples = SAMPLES; cy.use_adaptive_sampling = True; cy.adaptive_threshold = 0.01; cy.use_denoising = True
cy.max_bounces = 16; cy.transmission_bounces = 12; cy.glossy_bounces = 8; cy.caustics_refractive = False; cy.caustics_reflective = False; cy.sample_clamp_indirect = 6
r = sc.render; r.resolution_x = WIDTH; r.resolution_y = round(WIDTH * RATIO / 2) * 2; r.filepath = OUT; r.image_settings.file_format = "PNG"
sc.view_settings.view_transform = VIEW       # keeps the colors of the display as they are
if PHOTO:                     # raw light for develop(), more samples and less smoothing: a denoiser wipes away what makes a surface real
    sc.camera.data.dof.aperture_blades = 0; cy.caustics_refractive = True; cy.sample_clamp_indirect = 6; cy.adaptive_threshold = 0.004; cy.denoising_prefilter = "ACCURATE"
    sc.view_settings.view_transform = "Raw"; r.image_settings.file_format = "OPEN_EXR"; r.image_settings.color_depth = "16"; r.filepath = OUT + ".exr"
if len(a) > 6: bpy.ops.wm.save_as_mainfile(filepath=a[6])
DEVELOP = os.environ.get("NEO_DEVELOP")          # only develop the last raw picture again
if os.environ.get("NEO_BUILD"): sys.exit()          # only the Blender file
if not DEVELOP: bpy.ops.render.render(write_still=True)

def develop(raw, out, ev=0.0):
    """what a phone does with the light: lens, sensor, brightened shadows, tone curve, sharpening"""
    import numpy as np
    im = bpy.data.images.load(raw); im.colorspace_settings.name = "Non-Color"; w, h = im.size; q = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(q); I = np.clip(q.reshape(h, w, 4)[..., :3].astype(np.float64), 0, 60); R = np.random.default_rng(3); k = w / 2400
    fy, fx = np.fft.fftfreq(2 * h)[:, None], np.fft.rfftfreq(2 * w)[None]
    def blur(a, s):
        p = np.pad(a, ((h // 2, h - h // 2), (w // 2, w - w // 2)), mode="symmetric"); return np.fft.irfft2(np.fft.rfft2(p) * np.exp(-2 * (math.pi * s) ** 2 * (fx ** 2 + fy ** 2)), s=p.shape)[h // 2: h // 2 + h, w // 2: w // 2 + w]
    def each(f, a): return np.stack([f(a[..., c]) for c in range(3)], -1)
    luma = lambda a: a @ np.array([0.2126, 0.7152, 0.0722])
    m = I.reshape(-1, 3).mean(0); I *= (m[1] / m) ** 0.45          # white balance: phones take out about half of a tint
    I *= 2 ** ev * 0.142 / np.exp(np.log(luma(I) + 0.004).mean())
    I = 0.972 * each(lambda c: blur(c, 0.62 * k), I) + 0.018 * each(lambda c: blur(c, 9 * k), I) + 0.007 * each(lambda c: blur(c, 60 * k), I) + 0.003 * each(lambda c: blur(c, 320 * k), I)          # the lens: sharp, but every light spreads a little
    y, x = np.mgrid[0:h, 0:w]; dx, dy = x - w / 2, y - h / 2; far = (dx ** 2 + dy ** 2) / (w * w / 4 + h * h / 4)
    def zoom(c, z):
        u, v = np.clip(dx * z + w / 2, 0, w - 1.001), np.clip(dy * z + h / 2, 0, h - 1.001); a, b = u.astype(int), v.astype(int); u, v = u - a, v - b
        return (c[b, a] * (1 - u) + c[b, a + 1] * u) * (1 - v) + (c[b + 1, a] * (1 - u) + c[b + 1, a + 1] * u) * v
    I[..., 0] = zoom(I[..., 0], 0.99965); I[..., 2] = zoom(I[..., 2], 1.00035); I *= (1 - 0.30 * far)[..., None]
    n = R.normal(0, 1, (h, w, 4)); grey = blur(n[..., 3], 0.55) * 2.0; color = each(lambda c: blur(c, 2.2) * 7.5, n[..., :3]); I += np.sqrt((0.00007 * np.clip(I, 0, 0.5) + 0.0000008) * ISO) * (0.85 * grey[..., None] + 0.40 * color)          # few photons, uneven dark parts
    I = np.clip(I, 1e-5, None); L = np.log2(luma(I) + 1e-4)          # brighten shadows and save lights area by area, without halos at the edges
    s = 60 * k; mean = blur(L, s); var = blur(L * L, s) - mean ** 2; A = var / (var + 0.9); base = blur(A, s) * L + blur(mean * (1 - A), s); mid = math.log2(0.15); new = mid + (base - mid) * 0.88 + (L - base) * 1.10; I *= 2 ** (new - L)[..., None]
    g = luma(I)[..., None]; I = g + (I - g) * 1.10; white = 3.2; I = np.clip(I, 0, None); f = lambda v: v * (1 + v / white ** 2) / (1 + v); T = 0.55 * f(I * 1.75) + 0.45 * I * (f(g * 1.75) / g); T = np.clip(T * 1.06, 0, 1)
    T = np.where(T <= 0.0031308, T * 12.92, 1.055 * np.clip(T, 1e-9, None) ** (1 / 2.4) - 0.055); T = T + (T * T * (3 - 2 * T) - T) * 0.60
    g = luma(T); T += np.clip(0.50 * (g - blur(g, 1.3 * k)) + 0.18 * (g - blur(g, 5 * k)), -0.09, 0.09)[..., None]          # sharpening
    q[:] = 1; q.reshape(h, w, 4)[..., :3] = np.clip(T, 0, 1); o = bpy.data.images.new("photo", w, h); o.pixels.foreach_set(q); o.filepath_raw = out; o.file_format = "PNG"; o.save()
if PHOTO: develop(OUT + ".exr", OUT, float(os.environ.get("NEO_EV", 0)))

def finish(out):
    """for the pictures in the studio: what is bright glows a little, and fine grain keeps the dark sky free of steps"""
    import numpy as np
    im = bpy.data.images.load(out); w, h = im.size; q = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(q); I = q.reshape(h, w, 4)[..., :3].astype(np.float64); k = w / 2400
    fy, fx = np.fft.fftfreq(2 * h)[:, None], np.fft.rfftfreq(2 * w)[None]
    def blur(a, s): p = np.pad(a, ((h // 2, h - h // 2), (w // 2, w - w // 2)), mode="symmetric"); return np.fft.irfft2(np.fft.rfft2(p) * np.exp(-2 * (math.pi * s) ** 2 * (fx ** 2 + fy ** 2)), s=p.shape)[h // 2: h // 2 + h, w // 2: w // 2 + w]
    hot = I * np.clip((I.max(-1, keepdims=True) - 0.35) / 0.65, 0, 1)
    halo = sum(a * np.stack([blur(hot[..., c], r * k) for c in range(3)], -1) for a, r in ((0.16, 7), (0.14, 28), (0.12, 110))).clip(0, 1) * HALO; I = 1 - (1 - I) * (1 - halo)
    y, x = np.mgrid[-1:1:h * 1j, -1:1:w * 1j]; I *= (1 - 0.16 * (x * x + y * y) ** 1.2 / 2.3)[..., None]
    n = np.random.default_rng(5).normal(0, 1, (h, w)); I += (blur(n, 0.5) * (0.0055 if HALO == 1 else 0.0025))[..., None]
    q.reshape(h, w, 4)[..., :3] = np.clip(I, 0, 1); o = bpy.data.images.new("done", w, h); o.pixels.foreach_set(q); o.filepath_raw = out; o.file_format = "PNG"; o.save()
if STUDIO: finish(OUT)
