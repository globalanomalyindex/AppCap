# PROTOTYPE: the browser extension and its connection to AppCap

Throwaway code. It answers one question: how does AppCap's optional browser extension hand over a web app's data when a capture is taken? The answer and its limits are in [`docs/research/browser-extension.md`](https://github.com/globalanomalyindex/AppCap/blob/research/browser-extension/docs/research/browser-extension.md). Nothing here is meant to become AppCap's code, which will be Rust.

## Run it

macOS, with Node 22 or later, Xcode's command line tools and Google Chrome.

```sh
./run.sh             # every check that needs no website and opens no window
./run.sh visible     # real windows on your screen for half a minute
./run.sh passwords   # tries to get a typed password into the data
./run.sh apps        # four public web apps
./run.sh idle        # leaves the connection alone for six minutes
```

Every browser starts with its own empty profile, which is deleted afterwards. Your own browser is never touched. The built program and extension go to the system's temporary folder.

## What is here

| File | What it does |
| --- | --- |
| `extension/worker.js` | The extension: waits for AppCap, picks the page in front, reads it, answers, lets go |
| `extension/steps.js` | Builds the outline in short steps, so that the page never stands still for long. Leaves out what is in the page's password fields |
| `appcap.swift` | Stands in for AppCap. One program with two jobs: the relay that the browser starts, and AppCap taking a capture |
| `build.mjs` | Puts both together. The page reader comes unchanged from `../universal-reader/web` |
| `browser.mjs` | Starts test browsers and serves made-up documents |
| `test.mjs`, `same.mjs`, `passwords.mjs` | The checks |
