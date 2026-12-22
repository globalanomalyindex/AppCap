"""PROTOTYPE, throwaway. Turns what the readers wrote into out/ into one capture file per app, the form uni.mjs serves."""
import json, subprocess, sys
from pathlib import Path
here = Path(__file__).resolve().parent; out = here / "out"; caps = out / "caps"; caps.mkdir(parents=True, exist_ok=True); made = []
def put(name, app, sources): (caps / f"{name}.json").write_text(json.dumps({"app": app, "sources": sources})); made.append(name)
WEB = {"desmos": "a graphing calculator web page", "geojson": "a map editor web page", "falstad": "a circuit simulator web page", "gantt": "a project planner web page", "scratch": "a block programming web page", "beepbox": "a music editor web page", "piskel": "a pixel drawing web page", "blockly": "a block programming demo web page"}
for name, app in WEB.items():
    f = out / f"{name}.json"
    if f.exists(): put(name, app, [{"how": "the page's live memory", "sure": f"score {x.get('score', '?')}", "nodes": x["nodes"]} for x in json.loads(f.read_text())])
for name, file, app, texts in (("notes", "notes.db", "a notes app's database", ["Harbour trip", "Work"]), ("poster", "poster.sketchlike", "a design file", []), ("budget", "budget.xlsx", "a spreadsheet file", []), ("logo", "logo.svg", "a vector drawing", []), ("window", "window.plist", "a window state file", []), ("blender", "harbour.blend", "a Blender scene file", [])):
    f = out / "samples" / file
    if not f.exists(): continue
    d = json.loads(subprocess.run([sys.executable, "-I", here / "files" / "files.py", f, *texts], capture_output=True, text=True, check=True).stdout); nodes = d["nodes"]
    if name == "blender": nodes = [n for n in nodes if n["cls"] in {"Scene", "Object", "Material", "Lamp", "Camera", "Mesh"}]
    put(name, app, [{"how": d["kind"], "nodes": nodes}])
f = out / "scripted.json"
if f.exists(): d = json.loads(f.read_text()); put("scripted", "a scriptable drawing app", [{"how": d["kind"], "nodes": d["nodes"]}])
print("captures:", ", ".join(made))
