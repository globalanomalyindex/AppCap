"""PROTOTYPE, throwaway. Writes five small made-up files, one per kind of description.  python3 make_samples.py FOLDER"""
import json, plistlib, sqlite3, sys, zipfile
from pathlib import Path
out = Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
(out / "notes.db").unlink(missing_ok=True); db = sqlite3.connect(out / "notes.db")
db.executescript("create table folders(id integer primary key, name text); create table notes(id integer primary key, folder_id integer references folders(id), title text, body text, pinned integer, edited text); insert into folders values(1,'Work'),(2,'Boat');")
db.executemany("insert into notes values(?,?,?,?,?,?)", [(i, 1 + i % 2, f"Note {i}", f"Body of note {i}", 0, "2026-12-01") for i in range(1, 400)] + [(400, 2, "Harbour trip", "Bring rope, paint and the spare anchor", 1, "2026-12-20")]); db.commit(); db.close()
layer = lambda c, n, x, y, w, h, **k: {"_class": c, "name": n, "frame": {"_class": "rect", "x": x, "y": y, "width": w, "height": h}, **k}
page = layer("page", "Page 1", 0, 0, 0, 0, layers=[layer("artboard", "Login", 0, 0, 390, 844, layers=[layer("rectangle", "Card", 24, 200, 342, 220, style={"fills": [{"_class": "fill", "color": {"red": .2, "green": .4, "blue": 1, "alpha": 1}}]}, fixedRadius=16), layer("text", "Heading", 48, 224, 200, 32, attributedString={"string": "Welcome back"})])])
with zipfile.ZipFile(out / "poster.sketchlike", "w") as z: z.writestr("document.json", json.dumps({"_class": "document", "currentPageIndex": 0})); z.writestr("pages/1.json", json.dumps(page))
ns = 'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"'
with zipfile.ZipFile(out / "budget.xlsx", "w") as z:
    z.writestr("xl/workbook.xml", f'<workbook {ns}><sheets><sheet name="Budget" sheetId="1"/></sheets></workbook>')
    z.writestr("xl/worksheets/sheet1.xml", f'<worksheet {ns}><sheetData><row r="1"><c r="A1" t="inlineStr"><is><t>Rent</t></is></c><c r="B1"><v>1200</v></c></row><row r="2"><c r="A2" t="inlineStr"><is><t>Total</t></is></c><c r="B2"><f>SUM(B1:B1)</f><v>1200</v></c></row></sheetData></worksheet>')
(out / "logo.svg").write_text('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><g id="mark"><circle id="sun" cx="50" cy="40" r="18" fill="#fa0"/><path id="sea" d="M0 70 Q50 60 100 70 V100 H0Z" fill="#06c"/></g></svg>')
with open(out / "window.plist", "wb") as f: plistlib.dump({"windows": [{"title": "Harbour", "frame": [0, 0, 800, 600], "tabs": [{"name": "One", "active": True}, {"name": "Two", "active": False}]}]}, f, fmt=plistlib.FMT_BINARY)
