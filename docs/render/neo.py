# Builds a Stream Deck Neo in Blender and renders it with a real picture of Liquid Deck's glass on its display.
#   NEO_WALL=WALLPAPER.png blender -b -P docs/render/neo.py -- SCREEN.png OUT.png [look] [width] [samples] [black|white] [save.blend]
# SCREEN.png is what the test command `room` writes (NEO_UNIT=4), 480 x 320 key units. Looks: see LOOKS at the end. NEO_WALL is only for the desk.
# Body: x right, y up, z out of the face, in millimetres, 0,0 = middle of the face. 107 x 78 x 26 mm is Elgato's number,
# the rest was measured on photos of a real one. The app builds the same shape in app/Solid.swift: change both together.
import bpy, sys, math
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

def smooth_loft(name, w, h, r, prof, mat, n=360, bow=0.0, e=2.3, angle=30):
    """prof: (inset, z). The rings keep their points above each other, so light runs over them without waves"""
    return loft(name, [[(x, y, z) for x, y in even(ring(w - 2 * i, h - 2 * i, max(2, r - i * 0.8), n=60, e=e, bow=bow * max(0, 1 - i / 18)), n)] for i, z in prof], mat, angle)

def key(x, y, img, lift=0.0):
    """a clear block with a rounded, slightly raised rim. It sits on a glossy black shaft with the display at its end"""
    w, r = 17.2, 4.6
    def at(i): return even(ring(w - 2 * i, w - 2 * i, max(0.6, r - i), n=90, e=2.4), 288)
    rim = [(0.95 * (1 - math.sin(t * math.pi / 2 / 12)), TOP - 0.95 * (1 - math.cos(t * math.pi / 2 / 12))) for t in range(13)]      # a quarter of an ellipse
    inner = at(0.95); sink = lambda t: TOP - 0.22 * (1 - t ** 4)
    rings = [[(x + px * t, y + py * t, sink(t)) for px, py in inner] for t in [0.02] + [i / 26 for i in range(1, 26)]] + [[(x + px, y + py, z) for px, py in at(i)] for i, z in rim]
    rings += [[(x + px, y + py, z) for px, py in at(i)] for i, z in [(0, FACE - 0.2), (0, FACE - 0.7), (0.12, FACE - 0.82)]]
    cap = loft("key", rings, glass, 40)
    q = (3 + 126 * COLS.index(x), 9 + 126 * ROWS.index(y))
    d = plane("picture", x, y, FACE - 2.6, 96 * U, 96 * U, img, (q[0], q[1], q[0] + 96, q[1] + 96))
    m = slab("shaft", x, y, 17.6, 17.6, 4.8, [(0, FACE - 0.9), (0, FACE - 2.7)], black)
    cut(m, [slab("t", x, y, 14.0, 14.0, 1.9, [(-0.15, FACE), (-0.15, FACE - 0.95), (0, FACE - 1.2), (0, FACE - 4)], None)])
    return [cap, d, m]

def build(screen_light, lights):
    img = bpy.data.images.load(SCREEN); display = glow("display", screen_light, image=img)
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
    parts += [f, g, plane("bar picture", 0, BAR_Y, FACE - 1.1, 232 * U, 54.6 * U, display, (124, 263.7, 356, 318.3))]
    for x, col in zip((-30, 30), lights):
        parts.append(slab("touch light", x, BAR_Y, 10.5, 1.5, 0.74, [(0.35, FACE + 0.1), (0.15, FACE + 0.06), (0, FACE - 0.08), (0, -3.5)], glow("light", 1.0, col), e=2))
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

CABLE = "away"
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

def wood():
    """oak boards along x: every board has its own piece of grain and its own tone"""
    m = principled("oak", (0.5, 0.3, 0.15), 0.42); t, n, k = nodes(m); b = t.nodes["Principled BSDF"]
    def math_(op, x, y=None, z=None):
        q = n("ShaderNodeMath"); q.operation = op
        for i, v in enumerate((x, y, z)):
            if v is None: continue
            if isinstance(v, (int, float)): q.inputs[i].default_value = v
            else: k(v, q.inputs[i])
        return q.outputs[0]
    sep = n("ShaderNodeSeparateXYZ"); k(n("ShaderNodeTexCoord").outputs["Object"], sep.inputs[0]); x, y = sep.outputs["X"], sep.outputs["Y"]
    board = math_("FLOOR", math_("DIVIDE", math_("ADD", y, 5.2), 13)); wn = n("ShaderNodeTexWhiteNoise"); wn.noise_dimensions = "1D"; k(board, wn.inputs["W"]); own = wn.outputs["Value"]
    def noise(sx, sy, detail, twist):
        c = n("ShaderNodeCombineXYZ"); k(math_("MULTIPLY_ADD", x, sx, math_("MULTIPLY", own, 90)), c.inputs[0]); k(math_("MULTIPLY", y, sy), c.inputs[1]); k(math_("MULTIPLY", own, 31), c.inputs[2])
        q = n("ShaderNodeTexNoise"); q.inputs["Scale"].default_value = 1; q.inputs["Detail"].default_value = detail; q.inputs["Distortion"].default_value = twist; k(c.outputs[0], q.inputs["Vector"]); return q.outputs["Fac"]
    rings = noise(0.028, 0.42, 3, 0.5); stripes = math_("PINGPONG", math_("MULTIPLY", rings, 13), 0.5); fibre = noise(0.35, 16, 4, 0); pores = noise(0.9, 30, 2, 0)
    tone = math_("ADD", math_("MULTIPLY", stripes, 0.75), math_("MULTIPLY_ADD", fibre, 0.55, math_("MULTIPLY", own, 0.22)))
    r = n("ShaderNodeValToRGB"); k(tone, r.inputs[0]); e = r.color_ramp.elements
    e[0].position, e[0].color = 0.25, (0.235, 0.115, 0.047, 1); e[1].position, e[1].color = 0.95, (0.50, 0.305, 0.155, 1)
    pore = math_("SMOOTH_MIN", math_("MULTIPLY", math_("SUBTRACT", pores, 0.335), 11), 1, 0.2)
    mx = n("ShaderNodeMix"); mx.data_type = "RGBA"; k(math_("MAXIMUM", pore, 0), mx.inputs["Factor"]); mx.inputs["A"].default_value = (0.085, 0.038, 0.016, 1); k(r.outputs[0], mx.inputs["B"]); k(mx.outputs["Result"], b.inputs["Base Color"])
    k(math_("MULTIPLY_ADD", fibre, 0.22, 0.30), b.inputs["Roughness"])
    bu = n("ShaderNodeBump"); bu.inputs["Strength"].default_value = 0.5; bu.inputs["Distance"].default_value = 0.016; k(math_("ADD", fibre, pore), bu.inputs["Height"]); k(bu.outputs[0], b.inputs["Normal"])
    return m

def lathe(name, prof, mat, n=96, smooth=40):
    """prof: (radius, z) from the inside of the top over the outside to the bottom, or the other way round"""
    v = [(r * math.cos(2 * math.pi * j / n), r * math.sin(2 * math.pi * j / n), z) for r, z in prof for j in range(n)]
    return mesh(name, v, [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(len(prof) - 1) for j in range(n)], mat, smooth)

def place(objects, M):
    for o in objects: o.matrix_world = M @ o.matrix_world

def keyboard(loc, turn):
    """a flat one with white keys, of no brand"""
    alu = worn(grain(principled("aluminium", (0.40, 0.40, 0.41), 0.50, Metallic=1.0), 160, 0.16), 0.4, 0.06); cap = worn(grain(principled("keycap", (0.66, 0.655, 0.635), 0.48, Subsurface_Weight=0.08, Subsurface_Scale=0.06), 130, 0.10), 0.9, 0.10, 0.8, 0.22); ink = principled("ink", (0.03, 0.03, 0.035), 0.6)
    try: font = bpy.data.fonts.load("/System/Library/Fonts/Helvetica.ttc")
    except Exception: font = None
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
            o = bpy.data.objects.new("cap", shapes[w]); sc.collection.objects.link(o); o.location = ((x + w * P / 2) * S, y * S, 0); parts.append(o)
            if text:
                c = bpy.data.curves.new("letter", "FONT"); c.body = text; c.size = (0.74 if len(text) == 1 else 0.40); c.align_x = "CENTER"; c.align_y = "CENTER"; c.materials.append(ink)
                if font: c.font = font
                q = bpy.data.objects.new("letter", c); sc.collection.objects.link(q); q.location = ((x + w * P / 2) * S, y * S, 0.932); parts.append(q)
            x += w * P
    bpy.context.view_layer.update(); place(parts, Matrix.Translation(loc) @ Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Rotation(math.radians(2.6), 4, "X"))

def monitor(loc, turn, picture, light):
    alu = principled("stand", (0.60, 0.60, 0.62), 0.30, Metallic=1.0); w, h = 610, 350; up = 78 + h / 2
    edge = slab("monitor", 0, 0, w, h, 9, [(0.8, 0), (0.2, -0.3), (0, -1), (0, -17), (0.6, -18)], alu); pane = slab("pane", 0, 0, w - 3, h - 3, 8, [(0.2, 0.35), (0, 0.1), (0, -1)], black)
    im = plane("screen", 0, 0, 0.5, w - 17, h - 17, glow("screen", light, image=bpy.data.images.load(picture)), (105, 40, 405, 240)); parts = [edge, pane, im]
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
         lathe("coffee", [(0.1, 74), (r - 5, 74), (r - 3.7, 74.7)], principled("coffee", (0.020, 0.008, 0.003), 0.05))]
    c = bpy.data.curves.new("handle", "CURVE"); c.dimensions = "3D"; c.bevel_depth = 0.46; c.bevel_resolution = 8; c.resolution_u = 24; sp = c.splines.new("BEZIER"); pts = [(3.8, 0, 7.2), (6.3, 0, 7.0), (6.9, 0, 4.6), (5.6, 0, 2.6), (3.8, 0, 2.1)]; sp.bezier_points.add(4)
    for b, p in zip(sp.bezier_points, pts): b.co = p; b.handle_left_type = b.handle_right_type = "AUTO"
    h = bpy.data.objects.new("handle", c); sc.collection.objects.link(h); c.materials.append(glaze); o.append(h)
    bpy.context.view_layer.update(); place(o, Matrix.Translation(loc) @ Matrix.Rotation(math.radians(turn), 4, "Z"))

def plant(loc):
    """a pilea: round leaves on thin stems that hang over the pot"""
    import random; R = random.Random(11); leaf = worn(principled("leaf", (0.045, 0.125, 0.030), 0.36, Subsurface_Weight=0.15, Subsurface_Scale=0.1, Transmission_Weight=0.0), 0.8, 0.10); t, n, k = nodes(leaf)
    c = n("ShaderNodeValToRGB"); e = c.color_ramp.elements; e[0].color = (0.026, 0.085, 0.022, 1); e[1].color = (0.115, 0.235, 0.050, 1); k(n("ShaderNodeObjectInfo").outputs["Random"], c.inputs[0]); k(c.outputs[0], t.nodes["Principled BSDF"].inputs["Base Color"])
    stem = principled("stem", (0.12, 0.13, 0.05), 0.5); o = [lathe("pot", [(0.1, 58), (40, 58), (42, 69), (45, 69.5), (46, 68), (45, 40), (39, 5), (37, 1), (34, 0), (0.1, 0)], worn(grain(principled("clay", (0.46, 0.235, 0.145), 0.82), 45, 0.35, 0.02), 0.3, 0.10)), lathe("soil", [(0.1, 63), (43, 61)], grain(principled("soil", (0.022, 0.014, 0.009), 0.95), 12, 1, 0.3))]
    for i in range(44):
        a = i * 2.39996 + R.uniform(-0.2, 0.2); u = (i + 0.5) / 44; far = 14 + 88 * math.sqrt(u) * R.uniform(0.85, 1.1); high = 62 + 118 * (1 - u) ** 0.8 + R.uniform(-8, 22); r = R.uniform(17, 29); d = Vector((math.cos(a), math.sin(a), 0))
        tip = Vector((d.x * far, d.y * far, high)); up = (Vector((0, 0, 1)) + d * R.uniform(0.35, 1.15) + Vector((R.uniform(-0.3, 0.3), R.uniform(-0.3, 0.3), 0))).normalized(); x = up.cross(Vector((d.y, -d.x, 0.01))).normalized(); y = up.cross(x); v = [tip]; bend = R.uniform(0.04, 0.16)
        for g in range(1, 7):
            for j in range(40):
                w = 2 * math.pi * j / 40; q = g / 6 * r * (1 + 0.035 * math.sin(3 * w + i) + 0.02 * math.sin(7 * w)); v.append(tip + x * (q * math.cos(w)) + y * (q * math.sin(w)) - up * (bend * q * q / r + 0.8 * math.sin(4 * w + i) * (g / 6) ** 3))
        f = [(0, 1 + j, 1 + (j + 1) % 40) for j in range(40)] + [(1 + 40 * g + j, 41 + 40 * g + j, 41 + 40 * g + (j + 1) % 40, 1 + 40 * g + (j + 1) % 40) for g in range(5) for j in range(40)]
        l = mesh("leaf", v, f, leaf, 70); m = l.modifiers.new("thick", "SOLIDIFY"); m.thickness = 0.07; o.append(l)
        cu = bpy.data.curves.new("stem", "CURVE"); cu.dimensions = "3D"; cu.bevel_depth = 0.09; cu.resolution_u = 12; sp = cu.splines.new("BEZIER"); sp.bezier_points.add(2); cu.materials.append(stem)
        for b, q in zip(sp.bezier_points, (Vector((d.x * 6, d.y * 6, 60)), Vector((d.x * far * 0.55, d.y * far * 0.55, 60 + (high - 60) * 0.8)), tip)): b.co = q * S; b.handle_left_type = b.handle_right_type = "AUTO"
        so = bpy.data.objects.new("stem", cu); sc.collection.objects.link(so); o.append(so)
    bpy.context.view_layer.update(); place(o, Matrix.Translation(loc))

def woven(m):
    """threads across and along"""
    t, n, k = nodes(m); at = n("ShaderNodeTexCoord").outputs["Object"]; h = []
    for way in ("X", "Y"):
        w = n("ShaderNodeTexWave"); w.bands_direction = way; w.inputs["Scale"].default_value = 5.2; w.inputs["Distortion"].default_value = 0.7; w.inputs["Detail"].default_value = 2; w.inputs["Detail Scale"].default_value = 3; k(at, w.inputs["Vector"]); h.append(w.outputs["Fac"])
    x = n("ShaderNodeMath"); x.operation = "MULTIPLY"; k(h[0], x.inputs[0]); k(h[1], x.inputs[1]); bu = n("ShaderNodeBump"); bu.inputs["Strength"].default_value = 0.7; bu.inputs["Distance"].default_value = 0.022; k(x.outputs[0], bu.inputs["Height"]); k(bu.outputs[0], t.nodes["Principled BSDF"].inputs["Normal"])
    b = t.nodes["Principled BSDF"].inputs["Base Color"]; c = n("ShaderNodeMix"); c.data_type = "RGBA"; q = tuple(b.default_value); c.inputs["A"].default_value = tuple(v * 0.55 for v in q[:3]) + (1,); c.inputs["B"].default_value = tuple(v * 1.6 for v in q[:3]) + (1,); k(x.outputs[0], c.inputs["Factor"]); k(c.outputs["Result"], b); return m

def sheets(m):
    """the edge of many thin pages"""
    t, n, k = nodes(m); mp = n("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (0.06, 0.06, 55); k(n("ShaderNodeTexCoord").outputs["Object"], mp.inputs[0]); q = n("ShaderNodeTexNoise"); q.inputs["Scale"].default_value = 1; q.inputs["Detail"].default_value = 3; k(mp.outputs[0], q.inputs["Vector"])
    c = n("ShaderNodeValToRGB"); k(q.outputs["Fac"], c.inputs[0]); b = t.nodes["Principled BSDF"]; p = tuple(b.inputs["Base Color"].default_value); e = c.color_ramp.elements; e[0].position, e[0].color = 0.32, tuple(v * 0.45 for v in p[:3]) + (1,); e[1].position, e[1].color = 0.58, p; k(c.outputs[0], b.inputs["Base Color"])
    bu = n("ShaderNodeBump"); bu.inputs["Strength"].default_value = 0.6; bu.inputs["Distance"].default_value = 0.01; k(q.outputs["Fac"], bu.inputs["Height"]); k(bu.outputs[0], b.inputs["Normal"]); return m

def notebook(loc, turn):
    cloth = worn(woven(principled("cloth", (0.012, 0.034, 0.036), 0.75)), 0.4, 0.08, 1.0, 0.20); paper = sheets(principled("paper", (0.70, 0.655, 0.56), 0.85)); steel = principled("steel", (0.55, 0.55, 0.56), 0.22, Metallic=1.0)
    o = [slab("cover", 0, 0, 130, 190, 6, [(0.3, 14), (0, 13.7), (0, 12.6), (0.2, 12.4)], cloth), slab("pages", -1, 0, 126, 184, 4, [(0, 12.4), (0, 1.9)], paper), slab("cover", 0, 0, 130, 190, 6, [(0.2, 1.9), (0, 1.7), (0, 0.3), (0.3, 0)], cloth), slab("band", 50, 0, 6, 190.8, 0.3, [(0, 14.5), (0, 0)], black)]
    pen = lathe("pen", [(0.1, 0), (0.5, 0.2), (1.1, 6), (3.9, 17), (4.1, 20), (4.1, 124), (3.7, 127), (3.7, 133), (0.1, 134)], steel); clip = slab("clip", 0, 4.9, 2.6, 0.9, 0.4, [(0, 128), (0, 92)], steel)
    bpy.context.view_layer.update(); place([pen, clip], Matrix.Translation((-2.4, -6.0, 1.86)) @ Matrix.Rotation(math.radians(-24), 4, "Z") @ Matrix.Rotation(math.radians(-90), 4, "X")); o += [pen, clip]
    bpy.context.view_layer.update(); place(o, Matrix.Translation(loc) @ Matrix.Rotation(math.radians(turn), 4, "Z"))

def desk():
    """where it really stands: next to the keyboard, late sun through a window on the left. The monitor shows the picture NEO_WALL"""
    import os; global CABLE, PHOTO; CABLE, PHOTO = "desk", True
    if BLACK: shell.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.0075, 0.0085, 0.0105, 1)          # the warm sun would turn it brown
    worn(shell, 0.45, 0.07, 0.7, 0.10); worn(glass, 0.9, 0.035); worn(black, 0.8, 0.08)
    build(1.35, PINK); bpy.context.view_layer.update()
    slab("floor", 0, 150, 1700, 800, 6, [(1.6, 0), (0.4, -0.5), (0, -2), (0, -26), (1, -28)], worn(wood(), 0.12, 0.10, 0.9, 0.42))
    wall = mesh("wall", [(-3000, 900, -900), (3000, 900, -900), (3000, 900, 2200), (-3000, 900, 2200)], [(0, 1, 2, 3)], grain(principled("wall", (0.56, 0.52, 0.48), 0.9), 6, 0.12, 0.05), 0)
    keyboard((-22.5, -2.5, 0), 3); monitor((-15, 25, 0), 4, os.environ["NEO_WALL"], 1.35); mug((20.5, 13.5, 0), -24); plant((25.5, 33, 0)); notebook((18.5, -4.5, 0), -9)
    # the sun comes through a window with bars, the sky fills the shadows
    sun = bpy.data.lights.new("sun", "SUN"); sun.energy = 11; sun.angle = math.radians(1.1); sun.color = (1, 0.76, 0.54); so = bpy.data.objects.new("sun", sun); sc.collection.objects.link(so); d = Vector((0.86, 0.10, -0.50)).normalized(); so.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    frame = principled("window", (0.6, 0.6, 0.6), 0.6); c = Vector((2, 1, 0)) - d * 140; u = Vector((0, 1, 0)); bars = []
    def bar(y0, y1, z0, z1): bars.append(mesh("bar", [((c.x) * 10, (c.y + y) * 10, (c.z + z) * 10) for y, z in ((y0, z0), (y1, z0), (y1, z1), (y0, z1))], [(0, 1, 2, 3)], frame, 0))
    bar(-400, -13, -90, 300); bar(34, 400, -90, 300); bar(-13, 34, -90, -9); bar(-13, 34, 22, 300); bar(8.4, 10.8, -9, 22); bar(-13, 34, 6.6, 8.4)
    for b in bars: b.visible_camera = b.visible_glossy = b.visible_diffuse = b.visible_transmission = False
    world((0.62, 0.70, 0.86), 0.20); area((-70, -6, 48), 60, 30000, (0.78, 0.87, 1), at=(0, 4, 0), sy=70); area((14, -52, 62), 44, 7000, (0.92, 0.95, 1), seen=False); area((-6, 34, 46), 40, 9000, (0.86, 0.92, 1))
    camera((-8.0, -33.5, 16.5), (1.1, 1.2, 6.0), 41, 0.034, (0, 0.2, 4.4))
PHOTO = False
LOOKS = dict(check=check, front=front, side=side, back=back, desk=desk)
LOOKS[LOOK]()

# ---------- render ----------
sc.render.engine = "CYCLES"; cy = sc.cycles
p = bpy.context.preferences.addons["cycles"].preferences
try: p.compute_device_type = "METAL"; p.get_devices(); [setattr(d, "use", d.type == "METAL") for d in p.devices]; cy.device = "GPU"
except Exception as e: print("no GPU:", e)
cy.samples = SAMPLES; cy.use_adaptive_sampling = True; cy.adaptive_threshold = 0.01; cy.use_denoising = True
cy.max_bounces = 16; cy.transmission_bounces = 12; cy.glossy_bounces = 8; cy.caustics_refractive = False; cy.caustics_reflective = False; cy.sample_clamp_indirect = 6
r = sc.render; r.resolution_x = WIDTH; r.resolution_y = WIDTH * 9 // 16; r.filepath = OUT; r.image_settings.file_format = "PNG"
sc.view_settings.view_transform = "Khronos PBR Neutral"       # keeps the colors of the display as they are
if PHOTO:                     # a camera instead of a drawing: film that saves the highlights, a glow around bright things, darker corners, grain
    sc.view_settings.view_transform = "AgX"; sc.view_settings.look = "AgX - Punchy"; sc.view_settings.exposure = 0.8
    sc.camera.data.dof.aperture_blades = 9; sc.camera.data.dof.aperture_rotation = 0.3; cy.caustics_refractive = True; cy.sample_clamp_indirect = 4; cy.adaptive_threshold = 0.006
    g = bpy.data.node_groups.new("film", "CompositorNodeTree"); sc.compositing_node_group = g; g.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    rl, gl, le, out = (g.nodes.new(x) for x in ("CompositorNodeRLayers", "CompositorNodeGlare", "CompositorNodeLensdist", "NodeGroupOutput"))
    gl.inputs["Type"].default_value = "Bloom"; gl.inputs["Threshold"].default_value = 0.9; gl.inputs["Strength"].default_value = 0.16; gl.inputs["Size"].default_value = 0.45
    le.inputs["Dispersion"].default_value = 0.0025
    g.links.new(rl.outputs["Image"], gl.inputs["Image"]); g.links.new(gl.outputs["Image"], le.inputs["Image"]); g.links.new(le.outputs["Image"], out.inputs[0])
if len(a) > 6: bpy.ops.wm.save_as_mainfile(filepath=a[6])
bpy.ops.render.render(write_still=True)
if PHOTO:                     # grain and corners, on the finished picture
    import numpy as np
    im = bpy.data.images.load(OUT); w, h = im.size; q = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(q); q = q.reshape(h, w, 4)
    y, x = np.mgrid[0:h, 0:w]; far = ((x / w - 0.5) ** 2 + ((y / h - 0.5) * h / w) ** 2) / 0.33; R = np.random.default_rng(3); n = R.normal(0, 1, (h, w)); n = (n + np.roll(n, 1, 0) + np.roll(n, 1, 1) + np.roll(n, (1, 1), (0, 1))) / 2
    light = q[..., :3].mean(-1); q[..., :3] = np.clip(q[..., :3] * (1 - 0.24 * far)[..., None] + (n * 0.0045 * (0.35 + 1.3 * np.sqrt(np.clip(light * (1 - light), 0, 1))))[..., None], 0, 1)
    im.pixels.foreach_set(q.ravel()); im.filepath_raw = OUT; im.file_format = "PNG"; im.save()
