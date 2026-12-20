# Builds a Stream Deck Neo in Blender and renders it with a real picture of Liquid Deck's glass on its display.
#   blender -b -P docs/render/neo.py -- SCREEN.png OUT.png [look] [width] [samples] [white|black] [save.blend]
# SCREEN.png is what the test command `room` writes (NEO_UNIT=4), 480 x 320 key units. Looks: see LOOKS at the end.
# Body: x right, y up, z out of the face, in millimetres, 0,0 = middle of the face. 107 x 78 x 26 mm is Elgato's number,
# everything else was measured on product photos and is therefore estimated.
import bpy, sys, math
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
SCREEN, OUT = a[0], a[1]
LOOK = a[2] if len(a) > 2 else "studio"
WIDTH = int(a[3]) if len(a) > 3 else 960
SAMPLES = int(a[4]) if len(a) > 4 else 64
BLACK = len(a) > 5 and a[5] == "black"
S = 0.1                       # 1 Blender unit = 1 cm
U = 20 / 126                  # mm per key unit: keys are 20 mm apart
W, H = 107, 78
FACE = -2.2                   # the faceplate lies this much below the rim
COLS, ROWS, TOP = [-30, -10, 10, 30], [18.2, -1.8], 18.2
BAR_Y = TOP - 37.1
TILT = math.radians(50)
DOWN = 1.1 if LOOK.startswith("down") else 0     # all keys pressed, mm
# how the app holds the Neo in Try: tipped back, turned, rolled (degrees); camera distance and width of the picture in mm. The same numbers are in app/Tilt.swift
POSE, FAR, WIDE = (24, 15, -11), 420, 120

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

def plane(name, x, y, z, w, h, mat, uv=None):
    o = mesh(name, [(x - w / 2, y - h / 2, z), (x + w / 2, y - h / 2, z), (x + w / 2, y + h / 2, z), (x - w / 2, y + h / 2, z)], [(0, 1, 2, 3)], mat, 0)
    if uv:
        l = o.data.uv_layers.new(); x0, y0, x1, y1 = uv
        for i, c in enumerate([(x0, y1), (x1, y1), (x1, y0), (x0, y0)]): l.data[i].uv = (c[0] / 480, 1 - c[1] / 320)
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

shell = grain(principled("black shell", (0.040, 0.040, 0.042), 0.40) if BLACK else principled("white shell", (0.86, 0.86, 0.862), 0.36, Subsurface_Weight=0.06, Subsurface_Scale=0.05), 260, 0.06)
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

def build(screen_light, lights):
    img = bpy.data.images.load(SCREEN); display = glow("display", screen_light, image=img)
    # shell: (distance from the outline, z). Dish, rim, side, seam, back
    dish = [(11 - 8.4 * i / 14, FACE * (1 - (lambda t: t * t * (3 - 2 * t))(i / 14))) for i in range(15)]
    prof = dish + [(2.0, -0.01), (1.5, -0.06), (1.0, -0.2), (0.6, -0.45), (0.3, -0.85), (0.1, -1.5), (0, -4), (0, -6.2), (0.05, -6.8), (0.16, -6.95), (0.55, -7.0), (0.55, -7.3), (0.16, -7.35), (0.05, -7.5),
                   (0.1, -9), (0.5, -11.5), (1.4, -14.5), (3, -17.5), (5.5, -20), (9, -21.8), (14, -22.4)]
    body = loft("body", [[(x, y, z) for x, y in ring(W - 1.2 - 2 * i, H - 1.2 - 2 * i, max(3, 17.5 - i * 0.8), n=20, e=2.3, bow=0.6 * max(0, 1 - i / 18))] for i, z in prof], shell, 30)
    lip = [(-0.7, FACE + 0.6), (-0.45, FACE + 0.02), (-0.2, FACE - 0.06), (-0.06, FACE - 0.2), (0, FACE - 0.45)]       # rounds the edges of the holes
    tools = [slab("t", x, y, 17.7, 17.7, 4.3, lip + [(0, -8)], None) for y in ROWS for x in COLS]
    tools.append(slab("t", 0, BAR_Y, 38, 9.3, 2.3, lip + [(0, -6)], None))
    for x in (-30, 30):
        tools.append(slab("t", x, BAR_Y, 10.7, 1.6, 0.78, lip + [(0, -4)], None, e=2))
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.9 * S, location=(x * S, (BAR_Y - 5.6) * S, (FACE + 0.45) * S), segments=48, ring_count=24); tools.append(bpy.context.object)
    cut(body, tools); parts = [body]
    m = body.modifiers.new("flat face", "WEIGHTED_NORMAL"); m.keep_sharp = True; m.weight = 100      # or the holes leave triangles in the shading

    for r, y in enumerate(ROWS):
        for c, x in enumerate(COLS):
            # black frame, then the clear cap with its hollow top, the display underneath
            f = slab("frame", x, y, 17.5, 17.5, 4.2, [(0.25, FACE + 0.55), (0.1, FACE + 0.48), (0, FACE + 0.3), (0, -7.8)], black)
            cut(f, [slab("t", x, y, 16.6, 16.6, 3.8, [(-0.12, FACE + 1), (-0.12, FACE + 0.5), (0, FACE + 0.35), (0, FACE - 2.45 - DOWN)], None)])
            o = even(ring(16.4, 16.4, 3.7, n=120), 320); hollow = lambda px, py: FACE + 0.8 + 0.5 * (abs(px / 8.2) ** 4.5 + abs(py / 8.2) ** 4.5)       # no folds, or reflections break into shards
            side = [(t * 0.955, None) for t in [0.02] + [i / 24 for i in range(1, 25)]] + [(0.968, FACE + 1.335), (0.98, FACE + 1.32), (0.99, FACE + 1.25), (0.997, FACE + 1.13), (1, FACE + 0.98), (1, FACE + 0.9), (1, FACE - 1.7), (1, FACE - 1.75), (0.99, FACE - 1.85)]
            k = loft("key", [[(x + t * px, y + t * py, (z or hollow(t * px, t * py)) - DOWN) for px, py in o] for t, z in side], glass, 50)
            q = (3 + 126 * c, 9 + 126 * r)
            d = plane("picture", x, y, FACE - 2.0 - DOWN, 96 * U, 96 * U, display, (q[0], q[1], q[0] + 96, q[1] + 96))
            parts += [f, k, d, plane("edge", x, y, FACE - 2.05 - DOWN, 16.6, 16.6, matte)]
    f = slab("bar frame", 0, BAR_Y, 37.9, 9.2, 2.25, [(0.1, FACE - 0.2), (0, FACE - 0.3), (0, -5.8)], black)
    cut(f, [slab("t", 0, BAR_Y, 37.5, 8.8, 2.05, [(0, FACE + 1), (0, FACE - 1.6)], None)])
    g = slab("bar glass", 0, BAR_Y, 37.4, 8.7, 2.0, [(0.22, FACE - 0.12), (0.08, FACE - 0.17), (0, FACE - 0.3), (0, FACE - 1.2)], glass)
    parts += [f, g, plane("bar picture", 0, BAR_Y, FACE - 1.35, 232 * U, 50 * U, display, (124, 266, 356, 316)), plane("edge", 0, BAR_Y, FACE - 1.4, 37.5, 8.8, matte)]
    for x, col in zip((-30, 30), lights):
        parts.append(slab("touch light", x, BAR_Y, 10.5, 1.4, 0.69, [(0.3, FACE - 0.22), (0.1, FACE - 0.27), (0, FACE - 0.4), (0, -3.5)], glow("light", 1.15, col), e=2))

    # upright on its stand
    M = Matrix.Rotation(TILT, 4, "X")
    for o in parts: o.matrix_world = M @ o.matrix_world
    bpy.context.view_layer.update()
    low = min((body.matrix_world @ v.co).z for v in body.data.vertices); up = Matrix.Translation((0, 0, 0.22 - low))
    for o in parts: o.matrix_world = up @ o.matrix_world
    M = up @ M; bpy.context.view_layer.update()
    foot = M @ Vector((0, -30 * S, -21 * S)); fy = foot.y / S
    slab("base", 0, fy + 27, 88, 58, 13, [(0.9, 4.4), (0.35, 4.2), (0, 3.7), (0, 1.1), (0.2, 0.8)], shell)
    slab("sole", 0, fy + 27, 87, 57, 12.6, [(0, 0.8), (0, 0.0)], rubber)
    p0, p1 = Vector((0, (fy + 46) * S, 0.4)), M @ Vector((0, 8 * S, -21.5 * S)); d = p1 - p0
    st = slab("strut", 0, 0, 34, d.length / S, 4, [(0.4, 1.6), (0, 1.2), (0, -1.2), (0.4, -1.6)], shell)
    st.matrix_world = Matrix.Translation((p0 + p1) / 2) @ Matrix(((1, 0, 0), (0, d.normalized().y, -d.normalized().z), (0, d.normalized().z, d.normalized().y))).to_4x4()
    cu = bpy.data.curves.new("cable", "CURVE"); cu.dimensions = "3D"; cu.bevel_depth = 0.21; cu.bevel_resolution = 8; cu.resolution_u = 40
    sp = cu.splines.new("BEZIER"); start = M @ Vector((0, 2 * S, -21 * S))
    pts = [start, Vector((1.2, start.y + 4.5, 1.6)), Vector((7, start.y + 9, 0.21)), Vector((19, start.y + 15, 0.21)), Vector((45, start.y + 17, 0.21))]
    sp.bezier_points.add(len(pts) - 1)
    for b, p in zip(sp.bezier_points, pts): b.co = p; b.handle_left_type = b.handle_right_type = "AUTO"
    cable = bpy.data.objects.new("cable", cu); sc.collection.objects.link(cable); cu.materials.append(grain(principled("cable", (0.05, 0.05, 0.054) if BLACK else (0.74, 0.74, 0.75), 0.75), 40, 0.5, 0.02))
    return M

# ---------- studio ----------
def area(loc, size, power, color=(1, 1, 1), at=(0, 0, 3), sy=None, seen=True, on=None):
    """on: "shell" lights only the case, "neo" everything except the table"""
    l = bpy.data.lights.new("light", "AREA"); l.energy = power; l.color = color; l.size = size
    if sy: l.shape = "RECTANGLE"; l.size_y = sy
    o = bpy.data.objects.new("light", l); sc.collection.objects.link(o); o.location = loc
    o.rotation_euler = (Vector(at) - Vector(loc)).to_track_quat("-Z", "Y").to_euler(); o.visible_glossy = o.visible_transmission = seen; o.visible_camera = False
    if on:
        c = bpy.data.collections.new(on); o.light_linking.receiver_collection = c
        for x in sc.objects:
            if x.type in ("MESH", "CURVE") and (x.name.split(".")[0] in ("body", "base", "strut", "cable") if on == "shell" else x.name != "floor"): c.objects.link(x)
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

PINK = [(0.72, 0.03, 0.80), (0.80, 0.04, 0.42)]
def studio():         # light, like a product page
    build(1.0, PINK); floor((0.78, 0.80, 0.84), 0.5); world((0.9, 0.93, 1), 0.3)
    area((-22, -6, 26), 12, 8600, (1, 0.98, 0.95)); area((26, 6, 18), 12, 1000, (0.88, 0.93, 1)); area((0, 30, 34), 26, 3600)
    camera((-13.5, -37, 19.5), (0.5, 0.9, 3.1), 78, 5.6, (0, -1, 3.4))
def night():          # dark, the display gives the mood
    build(1.15, PINK); floor((0.022, 0.019, 0.032), 0.3); world((0.25, 0.2, 0.4), 0.15)
    if BLACK:         # light along the edges and a glow behind it, or it disappears in the dark
        area((-20, 16, 17), 14, 3800, (1, 0.94, 0.92), on="neo"); area((24, 12, 12), 12, 3800, (0.62, 0.35, 1), on="neo")
        area((-12, -22, 26), 12, 9000, (0.95, 0.95, 1), seen=False); area((-9, 2, 34), 12, 2600, (0.95, 0.95, 1), on="shell"); area((-16, -30, 20), 12, 1500, (0.95, 0.95, 1), on="shell")
        area((0, 38, 30), 30, 5000, (0.45, 0.28, 1), at=(0, 62, 18), seen=False)
    else:
        area((-24, 10, 20), 14, 1500, (1, 0.93, 0.9), on="neo"); area((24, 14, 13), 12, 1500, (0.62, 0.35, 1)); area((-12, -22, 26), 12, 8500, (1, 0.97, 0.96), seen=False); area((-26, -4, 6), 8, 200, (1, 0.45, 0.35))
    camera((13, -37, 19), (-0.5, 0.9, 3.0), 78, 5.6, (0, -1, 3.4))
def close():          # near the glass
    build(1.1, PINK); floor((0.02, 0.018, 0.026), 0.35); world((0.4, 0.35, 0.6), 0.06)
    k = 2.2 if BLACK else 1
    area((-20, 8, 22), 12, 1500 * k, (1, 0.95, 0.92)); area((22, 10, 14), 12, 900 * k, (0.7, 0.5, 1)); area((-10, -22, 26), 12, 8500, (1, 0.97, 0.96), seen=False)
    if BLACK: area((4, 4, 30), 12, 5000, (0.95, 0.95, 1), on="shell"); area((-16, -30, 20), 12, 4000, (0.95, 0.95, 1), on="shell")
    camera((-7.5, -13.5, 13.2), (0.55, -0.2, 3.75), 70, 4.0, (-0.4, -0.9, 3.9))
def check():          # the angle of one of Elgato's photos, to compare the proportions
    build(1.0, [(0.9, 0.9, 0.9)] * 2); floor((0.78, 0.8, 0.9), 0.5); world((0.9, 0.93, 1), 0.8); area((0, 10, 36), 16, 4000)
    camera((0, -44, 17), (0, 0.5, 3.1), 85)
# For the app's window: app/neo.heic is made from two pictures, both straight from above without perspective.
# "case" has a dark display: the case and what the clear keys reflect. "through" has a white display and no light:
# how much of the display gets through at every point. docs/render/case.py puts them together
def above():
    sc.render.film_transparent = True
    for o in sc.objects:
        if o.name.split(".")[0] in ("cable", "base", "sole", "strut"): o.hide_render = True
    if "-" in LOOK:           # tilted, for Try
        a, b, c = map(math.radians, POSE); R = Matrix.Rotation(c, 4, "Z") @ Matrix.Rotation(-a, 4, "X") @ Matrix.Rotation(-b, 4, "Y")
        cam = bpy.data.cameras.new("camera"); cam.sensor_fit = "HORIZONTAL"; cam.sensor_width = 36; cam.lens = 36 * FAR / WIDE; cam.clip_end = 1000
        o = bpy.data.objects.new("camera", cam); sc.collection.objects.link(o); sc.camera = o; o.matrix_world = M0 @ R.inverted() @ Matrix.Translation((0, 0, FAR * S)); return
    n = Vector((0, -math.sin(TILT), math.cos(TILT))); c = M0 @ Vector((0, 0, 0)); camera(c + n * 70, c, 50)
    sc.camera.data.type = "ORTHO"; sc.camera.data.ortho_scale = W * S
def case():
    global M0; M0 = build(0.0, [(0.03, 0.03, 0.03)] * 2); above(); world((0.5, 0.5, 0.54), 0.2)
    area((-20, 12, 24), 14, 3000, (1, 1, 1), on="neo"); area((24, 12, 14), 12, 3000, (0.85, 0.85, 1), on="neo")
    area((-12, -22, 26), 14, 9000, (0.93, 0.95, 1), seen=False); area((-6, 4, 36), 14, 4500, (0.93, 0.95, 1), on="shell"); area((-18, -34, 16), 12, 2500, (0.93, 0.95, 1), on="shell")
def through():
    global M0; M0 = build(1.0, [(0, 0, 0)] * 2); above(); world((0, 0, 0), 0)
    e = bpy.data.materials["display"].node_tree; n = next(x for x in e.nodes if x.type == "EMISSION"); e.links.remove(n.inputs["Color"].links[0]); n.inputs["Color"].default_value = (1, 1, 1, 1)
def real():           # with the picture on the display, to compare the app with
    global M0; M0 = build(1.0, PINK); above(); world((0.5, 0.5, 0.54), 0.2); area((-12, -22, 26), 14, 9000, (0.93, 0.95, 1), seen=False)
LOOKS = {"up-case": case, "up-through": through, "down-case": case, "down-through": through, "up-real": real}
LOOKS |= dict(case=case, through=through, check=check, studio=studio, night=night, close=close)
LOOKS[LOOK]()

# ---------- render ----------
sc.render.engine = "CYCLES"; cy = sc.cycles
p = bpy.context.preferences.addons["cycles"].preferences
try: p.compute_device_type = "METAL"; p.get_devices(); [setattr(d, "use", d.type == "METAL") for d in p.devices]; cy.device = "GPU"
except Exception as e: print("no GPU:", e)
cy.samples = SAMPLES; cy.use_adaptive_sampling = True; cy.adaptive_threshold = 0.01; cy.use_denoising = True
cy.max_bounces = 16; cy.transmission_bounces = 12; cy.glossy_bounces = 8; cy.caustics_refractive = False; cy.caustics_reflective = False; cy.sample_clamp_indirect = 6
r = sc.render; r.resolution_x = WIDTH; r.resolution_y = round(WIDTH * 0.8) if "-" in LOOK else round(WIDTH * H / W) if LOOK in ("case", "through") else WIDTH * 9 // 16; r.filepath = OUT; r.image_settings.file_format = "PNG"
sc.view_settings.view_transform = "Standard" if LOOK.endswith("through") else "Khronos PBR Neutral"       # keeps the colors of the display as they are
if len(a) > 6: bpy.ops.wm.save_as_mainfile(filepath=a[6])
bpy.ops.render.render(write_still=True)
