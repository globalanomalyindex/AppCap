"""PROTOTYPE, throwaway. Reads files that carry their own description, without knowing the app that wrote them.
Every reader returns the same tree as the web reader: {cls, via, f: {field: value}, ch: [...]}. Files are opened read-only.
Usage: python3 -I files.py FILE [on-screen text ...]   prints JSON"""
import json, plistlib, re, sqlite3, struct, sys, zipfile, zlib
import xml.etree.ElementTree as ET
MAX = 1500
def node(cls="", via="", f=None, ch=None): return {"cls": cls, "via": via, "f": f or {}, "ch": ch or []}

def plain(v, cls="", via="", left=None):
    """JSON, plist and similar: dictionaries become records, lists of dictionaries become children."""
    left = left or [MAX]; n = node(cls, via)
    def flat(d, pre, depth):
        for k, x in d.items():
            key = pre + str(k)
            if isinstance(x, bool) or isinstance(x, (int, float)) or x is None: n["f"][key] = x
            elif isinstance(x, str): n["f"][key] = x[:400]
            elif isinstance(x, bytes): n["f"][key] = f"[{len(x)} bytes]"
            elif isinstance(x, dict):
                if depth < 2 and not all(isinstance(y, dict) for y in x.values()): flat(x, key + ".", depth + 1)
                else:
                    for q, y in x.items():
                        if isinstance(y, dict) and left[0] > 0: left[0] -= 1; n["ch"].append(plain(y, "", f"{key}[{q}]", left))
            elif isinstance(x, (list, tuple)):
                if x and all(isinstance(y, dict) for y in x):
                    for y in x:
                        if left[0] > 0: left[0] -= 1; n["ch"].append(plain(y, "", key, left))
                elif len(x) <= 16: n["f"][key] = [y if isinstance(y, (int, float, str)) else str(type(y).__name__) for y in x]
                else: n["f"][key] = f"[{len(x)}]"
            else: n["f"][key] = str(x)
    flat(v if isinstance(v, dict) else {"items": v}, "", 0); return n

def xml(data):
    def go(e, left=[MAX]):
        left[0] -= 1; n = node(e.tag.split("}")[-1], "", {k.split("}")[-1]: v for k, v in e.attrib.items()}); t = (e.text or "").strip()
        if t: n["f"]["text"] = t[:400]
        for c in e:
            if left[0] > 0 and isinstance(c.tag, str): n["ch"].append(go(c))
        return n
    return [go(ET.fromstring(data))]

def sqlite(path, texts):
    """The schema is in the file. Rows whose values are on the screen come first; the rest are counted."""
    db = sqlite3.connect(f"file:{path}?mode=ro", uri=True); db.text_factory = lambda b: b.decode("utf-8", "replace"); out = []
    for (name,) in db.execute("select name from sqlite_master where type='table' and name not like 'sqlite_%'").fetchall():
        q = '"' + name.replace('"', '""') + '"'; cols = [c[1] for c in db.execute(f"pragma table_info({q})")]; n = db.execute(f"select count(*) from {q}").fetchone()[0]; t = node("table", "", {"name": name, "columns": cols[:16], "rows": n}); seen = []
        for text in texts:
            w = " or ".join('"' + c.replace('"', '""') + '" = ?' for c in cols)
            for r in db.execute(f"select * from {q} where {w} limit 20", [text] * len(cols)): 
                if r not in seen: seen.append(r)
        for r in seen or db.execute(f"select * from {q} limit 3").fetchall():
            t["ch"].append(node("", "row on screen" if seen else "row", {c: (v[:400] if isinstance(v, str) else f"[{len(v)} bytes]" if isinstance(v, bytes) else v) for c, v in zip(cols, r)}))
        out.append(t)
    return out

def blend(data):
    """A .blend file holds the layout of every structure that Blender version uses, so one reader fits all versions."""
    large = data[7:9].isdigit()
    if large: size, p64, end = int(data[7:9]), data[9:10] == b"-", "<" if data[12:13] == b"v" else ">"
    else: size, p64, end = 12, data[7:8] == b"-", "<" if data[8:9] == b"v" else ">"
    psz, blocks, at = 8 if p64 else 4, [], size
    while at < len(data):
        if large: code, sdna, old, ln, nr = struct.unpack_from(end + "4siQqq", data, at); at += 32
        else: code, ln, old, sdna, nr = struct.unpack_from(end + ("4siQii" if p64 else "4siIii"), data, at); at += 16 + psz
        if code == b"ENDB": break
        blocks.append((code.rstrip(b"\0").decode(), sdna, old, at, ln, nr)); at += ln
    d = next(b for b in blocks if b[0] == "DNA1"); p = d[3] + 8; n, = struct.unpack_from(end + "i", data, p); p += 4; names = []
    def strings(p, n):
        r = []
        for _ in range(n): q = data.index(b"\0", p); r.append(data[p:q].decode()); p = q + 1
        return r, (p + 3) // 4 * 4 if (d[3] % 4 == 0) else d[3] + (p - d[3] + 3) // 4 * 4
    names, p = strings(p, n); n, = struct.unpack_from(end + "i", data, p + 4); types, p = strings(p + 8, n); lens = struct.unpack_from(end + f"{n}H", data, p + 4); p = d[3] + (p + 4 + 2 * n - d[3] + 3) // 4 * 4
    n, = struct.unpack_from(end + "i", data, p + 4); p += 8; structs = []
    for _ in range(n):
        t, c = struct.unpack_from(end + "2H", data, p); structs.append((t, [struct.unpack_from(end + "2H", data, p + 4 + 4 * i) for i in range(c)])); p += 4 + 4 * c
    by = {t: i for i, (t, _) in enumerate(structs)}; where = {b[2]: b for b in blocks}; fmt = {"float": "f", "double": "d", "int": "i", "short": "h", "ushort": "H", "int64_t": "q", "uint64_t": "Q", "int8_t": "b", "uchar": "B", "uint32_t": "I", "int32_t": "i"}
    def read(si, at, pre, f, links, depth=0):
        for ft, fn in structs[si][1]:
            nm = names[fn]; dims = [int(x) for x in re.findall(r"\[(\d+)\]", nm)]; cnt = 1
            for x in dims: cnt *= x
            base = re.sub(r"\[.*", "", nm).lstrip("*"); t = types[ft]
            if nm.startswith("*") or nm.startswith("(*"):
                if cnt == 1: 
                    v, = struct.unpack_from(end + ("Q" if p64 else "I"), data, at)
                    if v and v in where: links[pre + base] = v
                at += psz * cnt; continue
            sz = lens[ft] * cnt
            if base.startswith("_pad"): pass
            elif t == "char" and dims:
                s = data[at:at + sz].split(b"\0")[0].decode("utf-8", "replace"); 
                if s: f[pre + base] = s
            elif t == "ListBase" or t.startswith("ListBase"):
                v, = struct.unpack_from(end + ("Q" if p64 else "I"), data, at)
                if v and v in where: links[pre + base + "[]"] = v
            elif t in fmt:
                v = list(struct.unpack_from(end + f"{cnt}{fmt[t]}", data, at)); v = [round(x, 4) if isinstance(x, float) else x for x in v]
                if any(v): f[pre + base] = v[0] if cnt == 1 else v if cnt <= 16 else f"[{cnt}]"
            elif ft in by and depth < 2 and cnt == 1: read(by[ft], at, pre + base + ".", f, links, depth + 1)
            at += sz
    label = {}
    for b in blocks:
        first = structs[b[1]][1][0] if b[1] < len(structs) and structs[b[1]][1] else None
        if len(b[0]) == 2 and first and types[first[0]] == "ID": f = {}; read(b[1], b[3], "", f, {}); label[b[2]] = (types[structs[b[1]][0]], f.get("id.name", "")[2:])
    def make(b, via=""):
        f, links, n = {}, {}, node(types[structs[b[1]][0]], via); read(b[1], b[3], "", f, links); 
        if b[2] in label: f = {"name": label[b[2]][1], **{k: v for k, v in f.items() if not k.startswith("id.")}}
        for k, v in links.items():
            if v in label: f[k.replace("[]", "")] = f"-> {label[v][0]} {label[v][1]}"
            elif k.endswith("[]") and len(n["ch"]) < 60:      # follow the linked list
                hop = 0
                while v in where and hop < 40:
                    c = make(where[v], k[:-2]) if v not in label else None
                    if not c: break
                    n["ch"].append(c); hop += 1; g, l = {}, {}; read(where[v][1], where[v][3], "", g, l); v = next((x for q, x in l.items() if q.split(".")[-1] == "next"), 0)
        n["f"] = f; return n
    return [make(b) for b in blocks if b[2] in label][:MAX]

def read(path, texts):
    data = open(path, "rb").read()
    if data[:7] == b"BLENDER": return "Blender file, layout stored inside", blend(data)
    if data[:15] == b"SQLite format 3": return "SQLite database", sqlite(path, texts)
    if data[:6] == b"bplist" or b"<plist" in data[:300]: return "property list", [plain(plistlib.loads(data))]
    if data[:2] == b"PK":
        z = zipfile.ZipFile(path); out = []
        for i in z.infolist():
            if i.file_size > 20_000_000: continue
            try:
                if i.filename.endswith(".json"): t = plain(json.loads(z.read(i))); t["f"] = {"part": i.filename, **t["f"]}; out.append(t)
                elif i.filename.endswith(".xml"): t = xml(z.read(i))[0]; t["f"] = {"part": i.filename, **t["f"]}; out.append(t)
            except Exception as e: out.append(node("unreadable", "", {"part": i.filename, "why": type(e).__name__}))
        return "ZIP of JSON or XML parts", out
    s = data.lstrip()
    if s[:1] in b"{[": return "JSON", [plain(json.loads(data))]
    if s[:1] == b"<": return "XML", xml(data)
    return "no description found in this file", []
if __name__ == "__main__":
    kind, nodes = read(sys.argv[1], sys.argv[2:]); print(json.dumps({"kind": kind, "nodes": nodes}, default=str))
