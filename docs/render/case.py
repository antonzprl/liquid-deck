# Puts the two pictures of neo.py together: the case for the app's window, lying on top of the live glass.
#   blender -b -P docs/render/case.py -- CASE.png THROUGH.png neo.png
#   sips -s format heic -s formatOptions 85 neo.png --out app/neo.heic
import bpy, numpy as np, os, sys
a = sys.argv[sys.argv.index("--") + 1:]
def load(p):
    i = bpy.data.images.load(os.path.abspath(p)); i.colorspace_settings.name = "Non-Color"; i.alpha_mode = "CHANNEL_PACKED"
    v = np.empty(len(i.pixels), np.float32); i.pixels.foreach_get(v); return v.reshape(i.size[1], i.size[0], 4)[::-1].copy()
c, t = load(a[0]), load(a[1]); h, w = c.shape[:2]; mm = 107 / w
y, x = np.mgrid[0:h, 0:w]; x = (x + .5) * mm - 53.5; y = h * mm / 2 - (y + .5) * mm
open_ = np.zeros((h, w), bool)                                    # only the displays let anything through
for cx in (-30, -10, 10, 30):
    for cy in (18.2, -1.8): open_ |= (abs(x - cx) < 8.5) & (abs(y - cy) < 8.5)
open_ |= (abs(x) < 18.9) & (abs(y + 18.9) < 4.6)
T = np.clip(t[..., :3].mean(2), 0, 1) * open_
light = c[..., :3] * c[..., 3:4]                                  # premultiplied
haze = np.median(light[T > 0.9], axis=0); T = np.clip(T / np.median(T[T > 0.9]), 0, 1)
light = np.clip(light - haze * T[..., None], 0, 1)                # an even haze would only change the colors of the glass
alpha = np.maximum(c[..., 3] * (1 - T), light.max(2))             # reflections have to stay visible over clear parts
out = np.dstack([light / np.maximum(alpha, 1e-4)[..., None], alpha]); out = np.clip(out, 0, 1)
i = bpy.data.images.new("o", w, h, alpha=True); i.colorspace_settings.name = "Non-Color"; i.alpha_mode = "CHANNEL_PACKED"
i.pixels.foreach_set(out[::-1].astype(np.float32).ravel()); i.filepath_raw = os.path.abspath(a[2]); i.file_format = "PNG"; i.save()
print("CASE", w, h, "haze", haze)
