"""Draws the launcher icons over the existing PNG files. Needs Pillow. Run from the project folder."""
import glob, math
from PIL import Image, ImageDraw

def icon(n, k=4):
    s = n * k; img = Image.new("RGB", (s, s), "#17346B"); d = ImageDraw.Draw(img); u = s / 108 * 1.35; c = s / 2; w = 4.5 * u
    for r, f in ((29, "#D5DAE1"), (20, "#E3B84F")): d.ellipse((c - r * u, c - r * u, c + r * u, c + r * u), fill=f)
    at = lambda x, y: (c + (x - 54) * u, c + (y - 54) * u)
    pts = [at(54 + 7 * math.cos(a), 49 + 7 * math.sin(a)) for a in (math.pi + j * (math.pi + .55) / 40 for j in range(41))] + [at(47, 65), at(61, 65)]
    d.line(pts, fill="#7A5410", width=int(w), joint="curve")
    for x, y in (pts[0], pts[-1], pts[-2]): d.ellipse((x - w / 2, y - w / 2, x + w / 2, y + w / 2), fill="#7A5410")
    return img.resize((n, n), Image.LANCZOS)

for f in glob.glob("ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png"): icon(Image.open(f).size[0]).save(f)
