"""Downloads the ECB's pictures of the coins into assets/coins, cut to a circle and with one finish. Needs Pillow and numpy.

The pictures are not kept in Git: the national sides belong to each issuing country (see README).
Usage: python tools/fetch_pictures.py <folder for the originals>
"""
import io, json, os, re, sys, time, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor
import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, "..", "assets", "coins"); RAW = sys.argv[1]
COMM, REG, SIDE = "https://www.ecb.europa.eu/euro/coins/comm/html/", "https://www.ecb.europa.eu/euro/coins/common/shared/img/", 440
ORDINARY = {
    "AD-2014": "ad/ad_2euro", "AT-2002": "at/Austria_2Euro", "BE-1999": "be/Belgium_2euroAl", "BE-2008": "be/Belgium_2euro_2008", "BE-2014": "be/Belgium_2euro_2014ph",
    "BG-2026": "bg/Bulgaria_2euro", "CY-2008": "cy/Cyprus_2Euro", "DE-2002": "de/Germany_2euro", "ES-1999": "es/Spain_2Euro_2003", "ES-2010": "es/Spain_2euro_2014",
    "ES-2015": "es/Spain_2euro_2015", "EE-2011": "et/Estonia_2Euro", "FI-1999": "fi/Finland_2euro", "FR-1999": "fr/France_2euro", "FR-2022": "fr/France_2euro_2022",
    "GR-2002": "gr/Greece_2euro", "HR-2023": "hr/Croatia_2euro", "IE-2002": "ie/Ireland_2euro", "IT-2002": "it/Italy_2euro", "LT-2015": "lt/Lithuania_2euro_2015",
    "LU-2002": "lu/Luxembourg_2euro", "LV-2014": "lv/Latvia_2euro", "MC-2001": "mo/Monaco_2euro_2001", "MC-2006": "mo/Monaco_2euro_2006", "MC-2025": "mo/Monaco_2euro_2025",
    "MT-2008": "mt/Malta_2euro", "NL-2014": "nl/Netherlands_2Euro", "NL-1999": "nl/Netherlands_2euro_2001", "PT-2002": "pt/Portugal_2euro", "SK-2009": "sk/Slovakia_2Euro",
    "SI-2007": "sl/Slovenia_2Euro", "SM-2002": "sm/SanMarino_2euro_2010", "SM-2017": "sm/SanMarino_2euro_2017", "VA-2002": "va/Vaticano_2euro_2002",
    "VA-2005": "va/Vaticano_2euro_SedeVacante", "VA-2006": "va/Vaticano_2euro_2013", "VA-2014": "va/Vaticano_2euro_2016", "VA-2017": "va/Vatican_2euro_2017"}
# The ECB has a "new image coming soon" sign here. Try them again when the catalogue is updated.
PENDING = ["c-2024-va-the-150th-anniversary-of-the-birth-of-guglielmo", "c-2025-va-jubilee-2025"]
jobs = {k: COMM + v for k, v in json.load(open(os.path.join(HERE, "pictures.json"))).items() if k not in PENDING}
jobs |= {f"r-{k.lower()}": f"{REG}{v}.jpg" for k, v in ORDINARY.items()}
# From 1 cent to 1 euro, as listed on the page of each country.
jobs |= {f"r-{k}": REG + (v if v.endswith(".gif") else v + ".jpg") for k, v in json.load(open(os.path.join(HERE, "ordinary.json"))).items()}
# What the ECB does not have. From 2007 the Finnish coins carry "FI"; the ECB still shows the first ones.
# The lion is the same on six coins and the king of the Belgians on all eight, so one picture does for several, in the tone of each metal, as the Bundesbank does.
EC, WIKI = "https://economy-finance.ec.europa.eu/sites/default/files/", "https://upload.wikimedia.org/wikipedia/de/"
LION, KING_2008, KING_2009 = WIKI + "9/95/50_Cent_Finnland_2011.jpg", REG + "be/Belgium_50cent_2008.jpg", REG + "be/Belgium_5cent_2011.jpg"
jobs |= {"c-2024-va-the-150th-anniversary-of-the-birth-of-guglielmo": EC + "2024-07/The-150Th-anniversary-of-the-birth-of-Guglielmo-Marconi.jpg", "c-2025-va-jubilee-2025": EC + "2026-06/VA_2025_Jubilee.jpg",
         "r-fi-2007": WIKI + "1/16/2_Euro_Finnland_2007.jpg", "r-fi-2007-100c": WIKI + "0/0b/1_Euro_Finnland_2008.jpg", **{f"r-fi-2007-{f}c": LION for f in (50, 20, 10, 5, 2, 1)},
         "r-be-2008-100c": REG + "be/Belgium_2euro_2008.jpg", **{f"r-be-2008-{f}c": KING_2008 for f in (20, 5, 2, 1)}, "r-be-2009": WIKI + "f/f9/1_Euro_Belgien_2009.jpg", **{f"r-be-2009-{f}c": KING_2009 for f in (50, 10)}}
SILVER, GOLD, NORDIC, COPPER = (176, 178, 180), (203, 186, 132), (206, 184, 120), (186, 124, 92)

def finish(img, face=200):
    """Finds the coin on its plain background, crops it, and brings its metals to one tone each."""
    img = img.convert("RGBA"); base = Image.new("RGBA", img.size, "white"); base.alpha_composite(img); a = np.asarray(base.convert("RGB")).astype(float)
    h, w = a.shape[:2]; edge = np.concatenate([a[0, :6], a[0, -6:], a[-1, :6], a[-1, -6:]]); mask = np.abs(a - np.median(edge, 0)).max(2) > 26
    cols, rows = np.where(mask.mean(0) > .02)[0], np.where(mask.mean(1) > .02)[0]
    x0, x1, y0, y1 = cols[0], cols[-1] + 1, rows[0], rows[-1] + 1; ratio = (x1 - x0) / (y1 - y0)
    if not .93 < ratio < 1.07: raise ValueError(f"not round: {ratio:.2f} {w}x{h}")
    im = Image.fromarray(a.astype("uint8")).crop((x0, y0, x1, y1)).resize((SIDE, SIDE), Image.LANCZOS)
    p = np.asarray(im).astype(float); yy, xx = np.mgrid[:SIDE, :SIDE]; r = np.hypot(xx - SIDE / 2 + .5, yy - SIDE / 2 + .5) / (SIDE / 2)
    k = np.clip((r - .69) / .05, 0, 1)[..., None]; gain = []
    core, ring = {200: (GOLD, SILVER), 100: (SILVER, GOLD)}.get(face) or [NORDIC if face >= 10 else COPPER] * 2
    for zone, target in ((r < .64, core), ((r > .77) & (r < .95), ring)) if face >= 100 else ((r < .9, core), (r < .9, ring)):
        gain.append(np.clip(np.array(target) / np.median(p[zone], 0), .6, 1.6))
    p = np.clip(p * (gain[0] * (1 - k) + gain[1] * k), 0, 255).astype("uint8")
    m = Image.new("L", (SIDE * 4,) * 2); ImageDraw.Draw(m).ellipse((6, 6, SIDE * 4 - 7, SIDE * 4 - 7), fill=255)
    out = Image.fromarray(p).convert("RGBA"); out.putalpha(m.resize((SIDE, SIDE), Image.LANCZOS)); return out

def one(job):
    key, url = job; raw = os.path.join(RAW, key + ".img")
    try:
        if not os.path.exists(raw):
            with urllib.request.urlopen(urllib.request.Request(urllib.parse.quote(url, safe=":/%"), headers={"User-Agent": "coin-catalogue-builder/0.1"}), timeout=30) as f: data = f.read()
            Image.open(io.BytesIO(data)).verify(); open(raw, "wb").write(data); time.sleep(.15)
        finish(Image.open(raw), int(m[1]) if (m := re.search(r"-(\d+)c$", key)) else 200).save(os.path.join(OUT, key + ".webp"), quality=82, method=4)
    except Exception as e: return f"{key}: {e} {url}"

os.makedirs(OUT, exist_ok=True); os.makedirs(RAW, exist_ok=True)
with ThreadPoolExecutor(4) as pool: bad = [x for x in pool.map(one, jobs.items()) if x]
files = [f for f in os.listdir(OUT) if f.endswith(".webp")]
print(len(jobs), "wanted", len(files), "ready", sum(os.path.getsize(os.path.join(OUT, f)) for f in files) // 1024, "KB"); print(*bad, sep="\n")
