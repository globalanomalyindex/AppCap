# PROTOTYPE: one small local reader for the data behind any app

Throwaway code. It answers one question: can one local program read the data behind an app's window without code written for that app? The answer and its limits are in [`docs/research/universal-reader.md`](https://github.com/globalanomalyindex/AppCap/blob/research/universal-reader/docs/research/universal-reader.md). Nothing here is meant to become AppCap's code, which will be Rust.

## Run it

macOS, with Node 22 or later, Python 3, Xcode's command line tools and Google Chrome.

```sh
./run.sh                 # everything that needs no website
./run.sh web gantt       # one public web app: desmos geojson falstad gantt scratch beepbox piskel blockly
./run.sh extension       # the planner web app, read from a browser extension
./run.sh show gantt      # what an agent sees
./run.sh agent gantt     # asks Claude Code about it (uses your Claude account)
```

Chrome always starts with its own empty profile, which is deleted afterwards. Your own browser is never touched.

## What is here

| File | What it does |
| --- | --- |
| `web/finder.js` | Runs inside a page. Finds the lists of records that look like the open document |
| `web/lib.mjs` | Drives the finder from outside the page, scores what it finds and builds the tree |
| `web/fresh.mjs` | The eight web apps the finder had never seen before it was scored |
| `web/tune.mjs`, `web/held.mjs` | The ten web apps used to build it and fix it |
| `web/trap.mjs` | A page that counts every side effect of being read |
| `web/ext.mjs` | The same finder, run from a browser extension |
| `files/files.py` | Files that carry their own layout: Blender, SQLite, ZIP of JSON or XML, XML, property lists |
| `script/main.swift` | A made-up scriptable Mac app, and a reader that knows only its scripting dictionary |
| `mcp/read-mcp.mjs` | Finds the MCP server a window's own process runs, and calls only its reading tools |
| `uni.mjs` | Serves a saved capture to a coding agent over MCP: `outline`, `get`, `find` |

`web/finder.js` and `web/lib.mjs` are exactly the version that was scored.
