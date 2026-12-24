# Draws the outline of the logo: three keys have melted into an L, the fourth is a loose drop.
# python3 shape.py OUT.icon    writes the layers and icon.json of an Icon Composer file, and mark.svg beside it, the logo in one color
import json, os, sys
SIDE, ARM, GAP, ROUND = 576, 244, 40, 79         # on a canvas of 1024: the whole, how thick the L is, room around the drop, corners
A = (1024 - SIDE) / 2; B = A + SIDE              # left and top, right and bottom
R = (SIDE - ARM - GAP) / 2                       # the drop
C = (B - R, A + R)
# Apple's continuous corner, for a radius of 1: from the end of one edge to the start of the next
CORNER = [(1.52866, 0), (1.08849, 0), (.86841, 0), (.66993, .0655), (.63149, .07491), (.63149, .07491), (.63149, .07491), (.37282, .16906), (.16906, .37282), (.07491, .63149), (0, .86841), (0, 1.08849), (0, 1.52866)]
def corner(x, y, back, on):                      # back and on: the directions towards where we come from and where we go
    p = [(x + ROUND * (u * back[0] + v * on[0]), y + ROUND * (u * back[1] + v * on[1])) for u, v in CORNER]
    return "L%.2f %.2f" % p[0] + "".join("C%.2f %.2f %.2f %.2f %.2f %.2f" % (*p[i], *p[i + 1], *p[i + 2]) for i in range(1, 13, 3))
def shapes():
    l, r, u, d = (-1, 0), (1, 0), (0, -1), (0, 1); X, Y, F = A + ARM, B - ARM, R + GAP
    L = "M%.2f %.2f" % (A + ARM / 2, A) + corner(X, A, l, d) + "L%.2f %.2fA%.2f %.2f 0 0 0 %.2f %.2f" % (X, Y - F, F, F, X + F, Y) + corner(B, Y, l, d) + corner(B, B, u, l) + corner(A, B, r, u) + corner(A, A, d, r) + "Z"
    return L, "M%.2f %.2fA%.2f %.2f 0 1 1 %.2f %.2fA%.2f %.2f 0 1 1 %.2f %.2fZ" % (C[0] - R, C[1], R, R, C[0] + R, C[1], R, R, C[0] - R, C[1])
def svg(d): return '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024"><path d="%s" fill="#fff"/></svg>\n' % d
def rgb(h, a=1): return "srgb:" + ",".join("%.5f" % (int(h[i:i + 2], 16) / 255) for i in (0, 2, 4)) + ",%.5f" % a
def icon():
    grad = lambda a, b, y0=0, y1=1: {"linear-gradient": [rgb(a), rgb(b)], "orientation": {"start": {"x": .5, "y": y0}, "stop": {"x": .5, "y": y1}}}
    group = lambda name, file, clear, night: {"name": name, "layers": [{"image-name": file, "name": name, "fill-specializations": [{"value": {"solid": rgb("ffffff")}}, {"appearance": "dark", "value": night}]}],
        "shadow": {"kind": "layer-color", "opacity": .5}, "translucency": {"enabled": True, "value": clear}, "specular": True, "blur-material": .3}
    return {"fill-specializations": [{"value": grad("4b1a94", "ff7058")}, {"appearance": "dark", "value": grad("2a1245", "120818")}],
        "groups": [group("Drop", "drop.svg", .55, grad("ffd8ac", "ff9a6a")), group("Keys", "keys.svg", .45, grad("9a5cff", "ff6a5c"))], "supported-platforms": {"squares": "shared"}}
if __name__ == "__main__":
    out = sys.argv[1]; os.makedirs(out + "/Assets", exist_ok=True); L, D = shapes()
    open(out + "/Assets/keys.svg", "w").write(svg(L)); open(out + "/Assets/drop.svg", "w").write(svg(D))
    json.dump(icon(), open(out + "/icon.json", "w"), indent=2)
    open(os.path.join(os.path.dirname(os.path.abspath(out)), "mark.svg"), "w").write('<svg xmlns="http://www.w3.org/2000/svg" viewBox="%g %g %g %g"><path d="%s"/><path d="%s" opacity=".6"/></svg>\n' % (A, A, SIDE, SIDE, L, D))
