#!/bin/sh
# PROTOTYPE, throwaway. macOS, with Node 22 or later, Python 3, Xcode's command line tools and Google Chrome.
#   ./run.sh              everything that needs no website: files, scripting, an app's own MCP server, and the safety check
#   ./run.sh web NAME     sets up one public web app in an empty Chrome profile and reads it: desmos geojson falstad gantt scratch beepbox piskel blockly
#   ./run.sh extension    reads the planner web app from a browser extension instead of a debugging port
#   ./run.sh show NAME    prints a saved capture the way an agent sees it
#   ./run.sh agent NAME   asks Claude Code a question it can only answer from that capture (uses your Claude account)
set -e
cd "$(dirname "$0")"; mkdir -p out/samples
case "${1:-all}" in
  all)
    python3 files/make_samples.py out/samples
    B=/Applications/Blender.app/Contents/MacOS/Blender; if [ -x "$B" ]; then "$B" -b --factory-startup --python files/make_scene.py -- "$PWD/out/samples/harbour.blend" >/dev/null 2>&1; else echo "Blender is not installed, so its file is skipped."; fi
    A=out/Harbour.app/Contents; mkdir -p $A/MacOS $A/Resources; cp script/Info.plist $A/; cp script/Harbour.sdef $A/Resources/; swiftc -suppress-warnings -O script/main.swift -o $A/MacOS/Harbour; $A/MacOS/Harbour > out/scripted.json
    python3 make_caps.py; for c in scripted poster notes; do echo; node uni.mjs outline out/caps/$c.json; done
    echo; (cd mcp && node test.mjs); echo; echo "== does reading a page change it?"; (cd web && node trap.mjs) ;;
  web) (cd web && node fresh.mjs "$2" run 12); python3 make_caps.py ;;
  extension) (cd web && node ext.mjs "https://www.onlinegantt.com/#/gantt" onlinegantt) ;;
  show) node uni.mjs outline "out/caps/$2.json" ;;
  agent) node agent.mjs "$2" ;;
  *) sed -n '2,8p' "$0" ;;
esac
