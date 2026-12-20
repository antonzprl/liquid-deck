# Puts the two pictures of neo.py together: the case for the app's window, lying on top of the live glass.
#   blender -b -P docs/render/case.py -- CASE.png THROUGH.png neo.png
# The tilted ones for Try (up-case with up-through, down-case with down-through) go the same way, with the word tilt at the end:
#   app/neo-up.heic and app/neo-down.heic
#   sips -s format heic -s formatOptions 85 neo.png --out app/neo.heic
import bpy, numpy as np, os, sys
a = sys.argv[sys.argv.index("--") + 1:]
def load(p):
    i = bpy.data.images.load(os.path.abspath(p)); i.colorspace_settings.name = "Non-Color"; i.alpha_mode = "CHANNEL_PACKED"
    v = np.empty(len(i.pixels), np.float32); i.pixels.foreach_get(v); return v.reshape(i.size[1], i.size[0], 4)[::-1].copy()
c, t = load(a[0]), load(a[1]); h, w = c.shape[:2]; tilt = len(a) > 3; mm = (120 if tilt else 107) / w
Y, X = np.mgrid[0:h, 0:w]; X = (X + .5) * mm - w * mm / 2; Y = h * mm / 2 - (Y + .5) * mm
def on(z):
    """where every point of the picture lies on the plane at this height, in mm"""
    if not tilt: return X, Y
    p, q, r = np.radians((24, 15, -11)); C, S = np.cos, np.sin              # POSE and FAR of neo.py
    R = np.array([[C(r), -S(r), 0], [S(r), C(r), 0], [0, 0, 1]]) @ np.array([[1, 0, 0], [0, C(p), S(p)], [0, -S(p), C(p)]]) @ np.array([[C(q), 0, -S(q)], [0, 1, 0], [S(q), 0, C(q)]])
    I = np.linalg.inv(np.array([[R[0, 0], R[0, 1], R[0, 2] * z], [R[1, 0], R[1, 1], R[1, 2] * z], [-R[2, 0] / 420, -R[2, 1] / 420, 1 - R[2, 2] * z / 420]]))
    u, v, n = (I[i, 0] * X + I[i, 1] * Y + I[i, 2] for i in range(3)); return u / n, v / n
open_ = np.zeros((h, w), bool)                                    # only the displays let anything through
for z in (-0.9, -2.2):
    x, y = on(z)
    for cx in (-30, -10, 10, 30):
        for cy in (18.2, -1.8): open_ |= (abs(x - cx) < 8.5) & (abs(y - cy) < 8.5)
x, y = on(-2.4); open_ |= (abs(x) < 18.9) & (abs(y + 18.9) < 4.6)
T = np.clip(t[..., :3].mean(2), 0, 1) * open_
light = c[..., :3] * c[..., 3:4]                                  # premultiplied
haze = np.median(light[T > 0.9], axis=0); T = np.clip(T / np.median(T[T > 0.9]), 0, 1)
light = np.clip(light - haze * T[..., None], 0, 1)                # an even haze would only change the colors of the glass
alpha = np.maximum(c[..., 3] * (1 - T), light.max(2))             # reflections have to stay visible over clear parts
out = np.dstack([light / np.maximum(alpha, 1e-4)[..., None], alpha]); out = np.clip(out, 0, 1)
i = bpy.data.images.new("o", w, h, alpha=True); i.colorspace_settings.name = "Non-Color"; i.alpha_mode = "CHANNEL_PACKED"
i.pixels.foreach_set(out[::-1].astype(np.float32).ravel()); i.filepath_raw = os.path.abspath(a[2]); i.file_format = "PNG"; i.save()
print("CASE", w, h, "haze", haze)
