"""Builds assets/catalogue.json from saved source pages.

Usage: python tools/build_catalogue.py <folder>
The folder holds ecb_<year>_<en|es>.html (European Central Bank, one page per year)
nat_<Name>.json (Wikipedia API, wikitext of "<Name> euro coins") and it_<CC>.json (the same of the
Italian "Monete euro ..."), used for the years the first lacks.
Only facts and the ECB's texts are taken. No coin image is.
"""
import collections, html, json, os, re, sys, unicodedata
import italian_tables

SRC, OUT = sys.argv[1], os.path.join(os.path.dirname(__file__), "..", "assets", "catalogue.json")
CC = {"Andorra": "AD", "Austria": "AT", "Belgium": "BE", "Bulgaria": "BG", "Croatia": "HR", "Cyprus": "CY", "Estonia": "EE",
      "Finland": "FI", "France": "FR", "Germany": "DE", "Greece": "GR", "Ireland": "IE", "Italy": "IT", "Latvia": "LV",
      "Lithuania": "LT", "Luxembourg": "LU", "Malta": "MT", "Monaco": "MC", "Netherlands": "NL", "The Netherlands": "NL",
      "Nederland": "NL", "Portugal": "PT", "San Marino": "SM", "San_Marino": "SM", "Slovakia": "SK", "Slovenia": "SI",
      "Spain": "ES", "Vatican": "VA", "Vatican City": "VA"}
NAT = {"Andorran": "AD", "Austrian": "AT", "Belgian": "BE", "Bulgarian": "BG", "Croatian": "HR", "Cypriot": "CY", "Dutch": "NL",
       "Estonian": "EE", "Finnish": "FI", "French": "FR", "German": "DE", "Greek": "GR", "Irish": "IE", "Italian": "IT",
       "Latvian": "LV", "Lithuanian": "LT", "Luxembourgish": "LU", "Maltese": "MT", "Monégasque": "MC", "Portuguese": "PT",
       "Sammarinese": "SM", "Slovak": "SK", "Slovenian": "SI", "Spanish": "ES", "Vatican": "VA"}
# What a series is made of, in cents.
FACES = [200, 100, 50, 20, 10, 5, 2, 1]
# First year of every national-side design used on the ordinary coins.
SERIES = {"ES": [1999, 2010, 2015], "BE": [1999, 2008, 2009, 2014], "NL": [1999, 2014], "MC": [2001, 2006, 2025],
          "VA": [2002, 2005, 2006, 2014, 2017, 2026], "FI": [1999, 2007], "FR": [1999, 2022], "SM": [2002, 2017], "LU": [2002, 2026]}
# Where not every coin changed at once.
SERIES_OF = {("FR", 50): [1999, 2024], ("FR", 20): [1999, 2024], ("FR", 10): [1999, 2024], ("FR", 5): [1999], ("FR", 2): [1999], ("FR", 1): [1999]}
SERIES_OF |= {("ES", f): [1999, 2010] for f in (50, 20, 10, 5, 2, 1)}
MINTS = {"DE": ["A", "D", "F", "G", "J"]}
JOINT = {2007, 2009, 2012, 2015, 2022}
# The ECB's Spanish page lacks these; translated here.
ES_EXTRA = {"Sustainable development": "Desarrollo sostenible", "35 years of German unity": "35 años de la unidad alemana", "Sēlija": "Sēlija"}
# The ECB page leaves this one without a title; the wording is from the coin's subject.
NO_TITLE = {(2023, "Luxembourg"): ("25th anniversary of the admission of Grand Duke Henri as a member of the International Olympic Committee",
                                   "25º aniversario del ingreso del Gran Duque Enrique en el Comité Olímpico Internacional")}
# Joint issues whose picture is not named after its country on the ECB page.
JOINT_EXTRA = {2022: {"DE": "comm_2022/2022_comm_EU1-erasmus 540x540.jpg"}}
# The joint issues went out named after the coin before them on the page. Phones, backups, shared collections and pictures
# know them by those ids, so they keep them; the coin that the name belongs to gets "-2".
JOINT_ID = {2007: "portuguese-presidency-of-the-european-union", 2009: "federal-state-of-saarland", 2012: "burgos-cathedral-unesco-world-heritage-series",
            2015: "200th-anniversary-of-the-birth-of-ludovit-stur", 2022: "200-years-from-the-first-greek-constitution"}
MOTIFS = [
    ("sport", r"olymp|football|sport|champion|athlet|cycling|tour de france|paralymp|games|ski"),
    ("music", r"music|compos|opera|song|singer|violin|verdi|puccini|sibelius|mozart|orchestra|choir"),
    ("book", r"writer|poet|literat|book|novel|language|author|dante|shakespeare|library|press|pinocchio|philosoph|constitution|treaty|declaration|parliament|law\b|charter"),
    ("science", r"scien|physic|chemi|astronom|galile|copernic|medic|doctor|vaccin|research|curie|space|hospital|health|covid|blood"),
    ("art", r"paint|artist|sculpt|leonardo|michelangelo|raphael|caravaggio|bernini|architect|museum|art\b|culture|giotto|donatello|perugino|canova"),
    ("nature", r"tree|forest|nature|flower|environment|climate|biodivers|park|landscape|garden|agricultur|cereal|milk|wine|honey"),
    ("animal", r"bird|stork|swan|bear|wolf|lynx|dolphin|horse|cow|bee\b|seal|animal|swallow|marten|hedgehog|elk"),
    ("ship", r"ship|sail|navy|navigat|sea\b|maritime|voyage|port\b|ocean|lighthouse|circumnavig"),
    ("church", r"church|cathedral|pope|saint|\bst\.?\b|abbey|monast|basilica|papal|christ|holy|jubilee|families|pontific|temple|sede"),
    ("castle", r"castle|fortress|palace|tower|bridge|gate|wall|city|town|village|aqueduct|alhambra|old |mosque|unesco|heritage|capital|bundesl|federal state"),
    ("people", r"women|woman|child|youth|people|famil|volunt|rights|erasmus|student|school|universit|educat|police|army|carabin|soldier|war\b|peace|resist"),
    ("crown", r"king|queen|duke|duchess|prince|royal|wedding|throne|monarch|reign|birthday|dynast|grand duchy"),
    ("flag", r"flag|independ|republic|union\b|unification|unity|accession|presidency|council|euro\b|state"),
]
warn = []
clean = lambda s: re.sub(r"\s+", " ", html.unescape(re.sub("<[^>]+>", " ", s))).strip()
def slug(s):
    s = unicodedata.normalize("NFKD", s).encode("ascii", "ignore").decode().lower()
    return re.sub(r"[^a-z0-9]+", "-", s).strip("-")[:48].strip("-")
def motif(title, desc):
    # Boilerplate about the ring, the engraver and the mint says nothing about the subject.
    desc = " ".join(x for x in re.split(r"(?<=[.;])\s", desc) if not re.search(r"ring|initial|mint|engrav|inscri|outer|designer|artist", x, re.I))
    for text in (title, desc):
        for name, rx in MOTIFS:
            if re.search(r"\b(?:%s)" % rx, text, re.I): return name
    return "star"
def volume(s):
    m = re.search(r"([\d][\d\s,.]*)\s*(million)?", s)
    if not m: return None
    n = m[1].strip()
    if m[2]: return round(float(n.replace(",", ".")) * 1e6)
    return int(re.sub(r"\D", "", n))
def fields(ps):
    r = {}
    for p in ps:
        k, _, v = p.partition(":")
        k = k.strip().lower()
        for key, rx in (("title", r"feature|motivo|tema"), ("desc", "descri"), ("vol", r"issuing volume|volumen"), ("date", r"issuing date|fecha")):
            if re.match(rx, k) and v.strip(): r[key] = v.strip()
    return r
def boxes(y, lang):
    r = collections.OrderedDict()
    # The box of a joint issue has an id too.
    for b in re.split(r'<div class="box"[^>]*>', open(f"{SRC}/ecb_{y}_{lang}.html", encoding="utf-8").read())[1:]:
        assert len(re.findall("<h3", b)) < 2, f"two coins in one box: {y} {lang}"
        m = re.search(r"<h3[^>]*>(.*?)</h3>(.*)", b, re.S)
        if m:
            imgs = tuple(sorted(set(re.findall(r'src="(comm_[^"]+)"', b))))
            r[imgs] = (clean(m[1]), fields([clean(p) for p in re.findall(r"<p(?:\s[^>]*)?>(.*?)</p>", m[2], re.S)]))
    return r

coins, seen, pictures = [], set(), {}
def add(c):
    base, n = c["id"], 2
    while c["id"] in seen: c["id"] = f"{base}-{n}"; n += 1
    if "pic" in c: pictures[c["id"]] = c.pop("pic")
    seen.add(c["id"]); coins.append({k: v for k, v in c.items() if v not in (None, False, "")})

for y in range(2004, 2027):
    en, es = boxes(y, "en"), boxes(y, "es")
    for imgs, (country, e) in en.items():
        s = es.get(imgs, ("", {}))[1]
        if len(imgs) > 1:
            assert y in JOINT, (y, country)
            ccs = set()
            for i in imgs:
                m = re.match(r"(?:joint_comm_\d+_)?([A-Za-z_]+?)1?\.jpg$", i.split("/")[-1])
                if m and m[1] in CC: ccs.add(CC[m[1]])
            targets = sorted(ccs | set(JOINT_EXTRA.get(y, {})))
        else: targets = [CC[country]]
        title = e.get("title")
        if not title:
            title, s["title"] = NO_TITLE[(y, country)]
        s.setdefault("title", ES_EXTRA.get(title))
        if not s["title"]: warn.append(f"no Spanish: {y} {country}: {title}")
        vol = None if len(imgs) > 1 else volume(e.get("vol", ""))
        if len(imgs) == 1 and (vol is None or not 5000 <= vol <= 60_000_000): warn.append(f"volume {vol}: {y} {country} {title} {e.get('vol')}")
        def picture(cc):
            if len(imgs) == 1: return imgs[0]
            own = [i for i in imgs if (m := re.match(r"(?:joint_comm_\d+_)?([A-Za-z_]+?)1?\.jpg$", i.split("/")[-1])) and CC.get(m[1]) == cc]
            return own[0] if own else JOINT_EXTRA.get(y, {}).get(cc)
        name = slug(title)
        if len(imgs) > 1: name = JOINT_ID[y]
        elif name == JOINT_ID.get(y): name += "-2"
        for cc in targets:
            add(dict(pic=picture(cc), id=f"c-{y}-{cc.lower()}-{name}", cc=cc, year=y, kind="joint" if len(imgs) > 1 else "comm", es=s.get("title"), en=title,
                     descEs=s.get("desc"), descEn=e.get("desc"), mintage=vol, dateEs=s.get("date"), dateEn=e.get("date"),
                     mints=MINTS.get(cc), motif="flag" if len(imgs) > 1 else motif(title, e.get("desc", ""))))
        if len(imgs) > 1: print("joint", y, len(targets), targets)

def cells(row):
    out = []
    for line in row.split("\n"):
        line = line.strip()
        if line[:1] in "!|" and line: out += re.split(r"\|\||!!", line[1:])
    return [c.strip().lstrip("|").strip() for c in out]
# The table repeats one tiny figure for all eight coins of these sets, with none for the years around: not trusted.
DOUBTFUL = {("VA", 2002), ("VA", 2008), ("VA", 2009)}
# The English tables have only the coins in sets here, or a slip of the pen; the Italian ones agree with the mints.
BETTER = {("FR", 2020), ("FR", 2021), ("FR", 2022), ("DE", 2013)}
last = {}
def regular(cc, y, face, **more):
    # The 2 euro coins came first and kept their names.
    add(dict(id=f"r-{cc.lower()}-{y}{more.pop('note', '')}" + ("" if face == 200 else f"-{face}c"), cc=cc, year=y, kind="reg", face=None if face == 200 else face, motif="crown", **more))
for name, cc in NAT.items():
    t = json.load(open(f"{SRC}/nat_{name}.json", encoding="utf-8"))["parse"]["wikitext"]["*"]
    t = re.sub(r"<ref[^>]*/>|<ref.*?</ref>|<!--.*?-->", "", t, flags=re.S)
    tables = []
    for tab in re.findall(r"\{\|.*?\n\|\}", t, re.S):
        rows = [cells(r) for r in re.split(r"\n\|-[^\n]*", tab[tab.index("\n"):])]
        head = next((r for r in rows if any(re.search(r"€\s*2[.,]00", c) for c in r)), None)
        if head: tables.append((head, rows))
    page = f"{SRC}/it_{cc}.json"
    italian = italian_tables.read(json.load(open(page, encoding="utf-8"))["parse"]["wikitext"]["*"]) if os.path.exists(page) else {}
    odd = italian.pop("odd", [])
    if odd: warn.append(f"italian {cc}: {len(odd)} odd, {odd[:3]}")
    for face in FACES:
        got = {}; sign = r"€\s*%d[.,]%02d" % divmod(face, 100)
        for head, rows in tables:
            col = next(i for i, c in enumerate(head) if re.search(sign, c))
            for r in rows:
                m = r and re.match(r"(?:\D*\|)?\s*'*((?:19|20)\d\d)'*\s*([ADFGJ])?$", r[0])
                if not m or len(r) <= col: continue
                raw = r[col]; val = raw.replace("'", "").strip()
                if not val or re.search(r"n/a|^[—–-]$", val, re.I): continue
                sets = "'''" in raw or val.lower() == "s"
                num = re.sub(r"[^\d.]" if cc == "DE" else r"\D", "", re.sub(r"\{\{.*?\}\}|<.*?>", "", val))
                n = None if val.lower() == "s" or not num else round(float(num) * 1e6) if cc == "DE" else int(num)
                if n is None and val.lower() != "s": warn.append(f"cell {cc} {m[1]} {face}: {raw}"); continue
                if n == 0: continue
                if (cc, int(m[1])) in DOUBTFUL: n, sets = None, True
                got.setdefault(int(m[1]), {})[m[2] or ""] = (n, sets)
        first = min(got, default=None)
        for (f, y), by in italian.items():
            if f == face and (y not in got or (cc, y) in BETTER): got[y] = by
        for y, by in sorted(got.items()):
            starts = [s for s in SERIES_OF.get((cc, face), SERIES.get(cc, [first or min(got)])) if s <= y]
            if not starts: warn.append(f"series {cc} {y} {face}"); starts = [y]
            known = [n for n, _ in by.values() if n]
            regular(cc, y, face, series=max(starts), mintage=sum(known) if len(known) == len(by) else None, setsOnly=all(s for _, s in by.values()),
                    mints=[m for m in by if m] or None, byMint={m: n for m, (n, _) in by.items() if m and n} or None)
        last[cc, face] = (min(got), max(got), len(got)) if got else None
# Issued, but missing from the tables: no mintage is claimed for them.
for face in FACES:
    regular("BG", 2026, face, series=2026)
    regular("VA", 2005, face, series=2002, setsOnly=True, note="-john-paul-ii")
json.dump({k: v for k, v in pictures.items() if v}, open(os.path.join(os.path.dirname(__file__), "pictures.json"), "w", encoding="utf-8", newline="\n"), indent=0)
coins.sort(key=lambda c: (c["year"], c["cc"], c["kind"] == "reg", -c.get("face", 200), c["id"]))
json.dump(dict(version=1, updated="2026-12-29", coins=coins), open(OUT, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, separators=(",", ":"))
print(collections.Counter(c["kind"] for c in coins), len(coins), os.path.getsize(OUT)); print("ordinary years", {cc: sorted({v for (c, _), v in last.items() if c == cc}, key=str) for cc in NAT.values()})
print(collections.Counter(c["motif"] for c in coins if c["kind"] == "comm")); print(*warn, sep="\n")
