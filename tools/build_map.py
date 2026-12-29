"""Builds assets/europe.json from Natural Earth's countries (public domain, https://www.naturalearthdata.com).

Usage: python tools/build_map.py <ne_50m_admin_0_countries.geojson>
Projection: Lambert azimuthal equal-area centred on 52 N 10 E, so that no country looks bigger than it is.
"""
import json, math, os, sys
from collections import defaultdict

EURO = "AD AT BE BG CY DE EE ES FI FR GR HR IE IT LT LU LV MC MT NL PT SI SK SM VA".split()
# Too small to see or to touch: drawn as a dot as well.
SMALL = ["AD", "LU", "MC", "MT", "SM", "VA", "CY"]
WIDTH, BOX = 1000, (-11.5, 34.0, 35.5, 70.5)
P0, L0 = math.radians(52), math.radians(10)
def project(lon, lat):
    p, l = math.radians(lat), math.radians(lon) - L0
    k = math.sqrt(2 / (1 + math.sin(P0) * math.sin(p) + math.cos(P0) * math.cos(p) * math.cos(l)))
    return k * math.cos(p) * math.sin(l), -k * (math.cos(P0) * math.sin(p) - math.sin(P0) * math.cos(p) * math.cos(l))
x0, x1 = project(-10.2, 36.5)[0], project(34.8, 35)[0]; y0, y1 = project(20, 70.4)[1], project(10, 34.2)[1]
S = WIDTH / (x1 - x0); HEIGHT = round((y1 - y0) * S)
def place(c): x, y = project(*c[:2]); return (x - x0) * S, (y - y0) * S
def simplify(pts, tol):
    if len(pts) < 3: return pts
    a, b = pts[0], pts[-1]; dx, dy = b[0] - a[0], b[1] - a[1]; n = math.hypot(dx, dy)
    d = [abs(dy * (p[0] - a[0]) - dx * (p[1] - a[1])) / n if n else math.hypot(p[0] - a[0], p[1] - a[1]) for p in pts[1:-1]]
    i = max(range(len(d)), key=d.__getitem__)
    return [a, b] if d[i] <= tol else simplify(pts[: i + 2], tol)[:-1] + simplify(pts[i + 1:], tol)
def area(p): return abs(sum(p[i][0] * p[i - 1][1] - p[i - 1][0] * p[i][1] for i in range(len(p)))) / 2
def clip(p):
    """Cuts to a frame a little larger than the picture: Russia and Africa run far beyond it."""
    for axis, limit, keep in ((0, -20, 1), (0, WIDTH + 20, -1), (1, -20, 1), (1, HEIGHT + 20, -1)):
        out = []
        for i, b in enumerate(p):
            a = p[i - 1]; ia, ib = (a[axis] - limit) * keep >= 0, (b[axis] - limit) * keep >= 0
            if ia != ib: t = (limit - a[axis]) / (b[axis] - a[axis]); out.append((a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])))
            if ib: out.append(b)
        p = out
        if not p: return p
    return p
shapes, dots = defaultdict(list), {}
for f in json.load(open(sys.argv[1], encoding="utf-8"))["features"]:
    q, g = f["properties"], f["geometry"]; cc = q["ISO_A2_EH"] if q["ISO_A2_EH"] != "-99" else q["ISO_A2"]
    parts = [g["coordinates"]] if g["type"] == "Polygon" else g["coordinates"]; best = 0
    for poly in parts:
        # Russia goes round the world: what lies far to the east only confuses the projection.
        ring = [c for c in poly[0] if -60 < c[0] < 75]
        if len(ring) < 3 or not any(15 < c[1] < 84 for c in ring): continue
        p = clip([place(c) for c in ring])
        if len(p) < 3: continue
        a = area(p)
        if cc in SMALL and a > best: best = a; dots[cc] = [round(sum(v[0] for v in p) / len(p), 1), round(sum(v[1] for v in p) / len(p), 1)]
        if a < 6 and cc not in SMALL: continue
        # Closed rings are cut in two, or the first and last point would be the same.
        h = len(p) // 2; s = simplify(p[: h + 1], .7)[:-1] + simplify(p[h:] + p[:1], .7)[:-1]
        if len(s) >= 3: shapes[cc if cc in EURO else ""].append([round(v, 1) for c in s for v in c])
missing = [c for c in EURO if c not in shapes and c not in dots]; assert not missing, missing
for c in SMALL: assert c in dots, c
out = os.path.join(os.path.dirname(__file__), "..", "assets", "europe.json")
json.dump({"width": WIDTH, "height": HEIGHT, "shapes": shapes, "dots": dots}, open(out, "w", encoding="utf-8", newline="\n"), separators=(",", ":"))
print(WIDTH, HEIGHT, os.path.getsize(out), {k: len(v) for k, v in shapes.items()}, dots)
