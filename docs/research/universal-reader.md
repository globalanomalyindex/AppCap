# Can one small local program read any app's data without code for each app?

Researched and tested on 2026-12-22 for [Can one small local program read any app's data without code for each app?](https://github.com/globalanomalyindex/AppCap/issues/40). It builds on [How AppCap can get an app's own data](https://github.com/globalanomalyindex/AppCap/blob/research/source-data/docs/research/source-data.md) and uses the same working name, **source data**. Other words are used as `GLOSSARY.md` defines them.

## The question

The earlier research ended with "app by app": each app has to be asked in a way it supports. The maintainer then asked for something closer to a lightweight, local, universal MCP server. Can one reader cover many apps, including ones it has never seen?

## Short answer

- **Yes, for apps that describe their own data in a form a program can read.** Many do. The reader is then written once per *kind of description*, not once per app.
- **It worked on web apps it had never seen.** In a single scored run on eight of them it found the right records in seven, and complete in six.
- **A coding agent could use the result.** Claude Code, given only this data and no picture, answered 13 of 13 questions correctly. For two of them the right answer was that the data did not say.
- **Reading ran none of the page's own code** on a test page that counts every side effect. Corrected later: through an extension, Chrome's warning bar makes the page shorter, and the page does notice that ([test](https://github.com/globalanomalyindex/AppCap/blob/research/browser-extension/docs/research/browser-extension.md#what-the-user-sees)).
- **It does not reach every app.** Apps compiled to WebAssembly and apps with no description at all stay out of reach. On the Mac used for testing, 10 of the 22 apps its owner had installed had no description in their app bundle.
- **Figma still needs one of the ways in already known.** Reading its page memory is not expected to work.
- **The hard part is getting into a normal browser.** That takes a browser extension, and Chrome shows a warning bar while it reads.

## The method

Every reader turns one kind of description into the same tree of records. AppCap would try the kinds that apply to the target window and keep what comes back.

| Kind of description | Which apps | How it is read | What keeps it read-only | Tested on |
| --- | --- | --- | --- | --- |
| Live objects in a page's memory | Web apps in Chromium browsers | The browser lists the page's objects, and a search picks out the open document | The browser stops any read that would have a side effect | 18 public web apps |
| Scripting dictionary | Scriptable Mac apps | The dictionary names each kind of thing and its fields. The reader asks for them | "Get" is the only request the reader can send | A made-up app |
| The app's own MCP server | Apps that run one on the same machine | The reader looks at the ports opened by the window's own processes | Only tools that are marked read-only, start with a reading word such as `get`, and need no input | A stand-in server |
| A file that carries its own layout | Blender, SQLite, ZIP files of JSON or XML, XML, property lists | The layout inside the file says how to read it | The file is opened for reading only | Made-up files |
| Copied data that carries its own schema | Figma | The schema comes with the copy | It only reads a copy the user has made | Public samples, in the earlier research |
| COM type information, D-Bus introspection | Windows and Linux apps that offer them | Read the properties, call nothing else | The reader would have no other request | Not tested |

An agent gets three tools over that tree: `outline` shows it as indented lines, `get` returns every field of one record, and `find` searches it. They answer from the saved capture, never from the live app. The same tree can be written to files, so this does not need a second delivery method.

### How the page reader finds the document

A page holds between 7,000 and 190,000 objects, and nothing says which of them are the user's drawing or plan. The reader does not know the app, so it uses two clues:

1. **The shape of the records.** A document is usually a list of similar records with varying values: positions and sizes, a type, an id, colours, a parent.
2. **The text on screen.** Accessibility says what the window shows. A list whose records hold those same words is probably what the window is drawing.

It scores every list on both, groups lists that belong together, and returns the five best, most likely first.

## Results on web apps

The finder was built on two web apps and corrected on eight more. It was then frozen and run **once** on eight apps it had never seen. The rule was set beforehand: the records have to appear among the five results, with their values.

| Web app | What was in it | Found | Place | Time to find |
| --- | --- | --- | --- | --- |
| Desmos, graphs | Two formulas | Complete, with colours | 1st | 0.4 s |
| Online Gantt, planner | Three tasks and a milestone | Complete. The dates were only in the 3rd result | 1st and 3rd | 0.5 s |
| Piskel, pixel art | Two layers | Complete, with the 32 by 32 size | 1st | 0.2 s |
| Blockly, block editor | A loop that prints a text | Complete. The block types were only in the 2nd result | 1st and 2nd | 0.1 s |
| Scratch, block programming | One sprite with two costumes | Complete | 3rd | 1.2 s |
| Falstad, circuits | A resistor, a source, two wires | Complete | 5th | 0.1 s |
| geojson.io, maps | A named point and a named area | Positions and shapes, **without the names** | 3rd | 1.3 s |
| BeepBox, music | Three notes | **Missed.** It returned the instrument lists | – | 0.1 s |

- **An earlier frozen version did much worse.** Run once on eight other apps, it got one right. Three made it crash, and one could not be judged because its set-up failed. Those eight then became the apps it was corrected on. With the final version, eight of the ten apps used for building and correcting give the right records.
- **Building the full tree can be slow.** It took under 0.5 s for six of the eight apps, 6 s for geojson.io and 21 s for Scratch. A real version needs a time limit. A later version works in short steps ([test](https://github.com/globalanomalyindex/AppCap/blob/research/browser-extension/docs/research/browser-extension.md#speed)).
- **geojson.io is less certain than the table says.** A later test missed its shapes when the tab had loaded in the background ([test](https://github.com/globalanomalyindex/AppCap/blob/research/browser-extension/docs/research/browser-extension.md#speed)).
- The apps were picked by hand to differ from each other, and each held a very small document. Four browsers ran at once.

**Known gaps in the finder:**

- When a page keeps two copies of its data, it can pick the poorer one. That is how the map lost its names.
- It leaves out dates that the page stores as date objects.
- One record's surroundings can be repeated on every line, which makes some outlines long.
- A cut-off for "nothing convincing found" is not solved. Dropping results that score under 7 would hide a page's advertising data, but also the circuit, which scored 6.35.

## What an agent made of it

Claude Code with Sonnet 5.6 was given one capture at a time through the three tools, with no picture and no other tools. It was told only what kind of app it was, such as "a circuit simulator web page". The expected answers were written down first.

- **All 13 answers were right.** Examples: which task follows Task 2 and when it ends, the resistance in a circuit, how wide a bevel is in a Blender file, and which hidden object a drawing contains.
- **Both questions without an answer in the data were answered that way:** the name of the point on the map, and the notes in the song.
- Each took between 2 and 10 seconds.

This is a small test with one model and small documents.

## Does reading change the app?

A test page counted every time its own code ran because something was read.

| | Page code run by the reader | Changes to the page | Requests sent |
| --- | --- | --- | --- |
| With the browser's guard | 0 | 0 | 0 |
| Without it | 93 | 0 | 0 |

- The guard is `throwOnSideEffect` in the [DevTools protocol](https://chromedevtools.github.io/devtools-protocol/tot/Runtime/). It is marked experimental, and it also refuses some harmless reads, so the reader skips what is refused.
- The page should not be able to run its own code during a read. Finding the document took 41 to 62 short reads, up to 1.3 s in all. Building a large tree takes longer. How this feels to a user was not tested.
- The made-up scriptable app has a command that deletes everything, and the stand-in server a tool that does. Neither was ever called. One tool on the server claimed to be read-only but was not. It was skipped only because its name did not start with a reading word.

## Getting into a normal browser

| Way in | What it takes | State |
| --- | --- | --- |
| Debugging port | Chrome [ignores it for the normal profile](https://developer.chrome.com/blog/remote-debugging-port) since version 136 | Only for test browsers |
| Browser extension | The user installs it. While it reads, Chrome shows [a warning bar in every window of that profile](https://developer.chrome.com/docs/extensions/reference/api/debugger) | **Works.** In Chrome 159 it gave the same first result and score as the port, in 0.6 s |
| Chrome's own remote debugging | Switched on once, then [allowed by the user for each session](https://developer.chrome.com/docs/devtools/agents/use-cases/auto-connect) | Not tested |

- The extension was tested in an empty profile. Handing its data to AppCap was not built.
- Desktop apps built on Electron would have to be started with a debugging port. Any program on the machine could then control the app, so this is not recommended.
- Safari and Firefox were not looked at.

## Figma

The reader adds no new way into Figma. It covers two of the known ones: a frame the user has copied, and Figma's own local server where the user's seat allows it.

Reading Figma's page memory is unlikely to work. [Figma has said](https://www.figma.com/blog/webassembly-cut-figmas-load-time-by-3x/) that its editor is written in C++ and compiled to WebAssembly, whose memory holds no objects a browser can list. Graphite, a drawing app built with WebAssembly, was not found, as expected. This was not tried on Figma itself.

## Risks

1. **This data holds things the window never shows.** One page's memory contained advertising identifiers. Others can hold sign-in tokens or other documents. What AppCap holds back has to cover source data too.
2. **Old versions sit in memory next to the current one.** The finder prefers the copy that matches the screen, but it can be wrong.
3. **A read-only mark is only a claim.** The [MCP specification](https://modelcontextprotocol.io/specification/2026-07-28/server/tools) says to treat such marks as untrusted. A server that lies in both its mark and its name would be called.
4. **Another program could pose as an app's server.** Looking only at ports the window's own processes opened makes that harder.
5. **Everything read is someone else's text.** An agent must treat it as data, not as instructions.
6. **Scripting asks for permission** once per Mac app.
7. **A COM property can run the app's own code** when it is read, and a D-Bus call [can start a service](https://dbus.freedesktop.org/doc/dbus-specification.html). Both need care on Windows and Linux.

## Who has tried this before

No project was found that does the whole thing. The closest:

| Project | What it does | What is missing |
| --- | --- | --- |
| [AnySnap](https://github.com/qzuser123-eng/AnySnap) | Appshots-style captures with extra context from some apps | A hand-written script for each app |
| [osa-mcp](https://github.com/MayCXC/osa-mcp), [ascriptmcp](https://github.com/tmc/axmcp/tree/HEAD/cmd/ascriptmcp) | Turn Mac scripting dictionaries into tools for agents | They run any script, so they are not read-only. macOS only |
| [puppeteer-heap-snapshot](https://github.com/adriancooney/puppeteer-heap-snapshot) | Finds objects in any page's memory | The caller has to know the field names |
| [Snoop](https://github.com/snoopwpf/snoopwpf), [GammaRay](https://github.com/KDAB/GammaRay) | Show the live objects of any WPF or Qt app | Made for developers. They load code into the app |
| [Apple's App Intents](https://developer.apple.com/videos/play/wwdc2026/343/) | Let apps describe what is on screen to Siri | Only where the app's developer adds it, and no way in for other programs was found |

Two parts had no precedent in this search: using the text on screen to find an unknown document in a page's memory, and choosing the reader by kind of description across systems with one tree as the result. The search was in English, covered web pages and GitHub, and did not include patents. It is not proof that nobody has done it.

## What this means for AppCap's decisions

For [What data from the app itself does a capture carry, and for which apps in v1?](https://github.com/globalanomalyindex/AppCap/issues/39):

1. **"Which apps" can become "which kinds of description".** A capture then names the kind it used, or says that the app offers none.
2. **A sensible first set** is the app's own server, files and, on macOS, scripting. They need no add-on.
3. **Web apps need a decision about a browser extension.** It gives the widest reach of all, and it is one more thing to install, with a warning bar on every read.
4. **It fits in files:** a short outline and the full data. In these tests an outline was 400 to 10,500 characters. The full data was up to 4.3 million.
5. **Offering the three tools over MCP is optional.** They answer from the capture, so nothing new has to be sent anywhere.

## Not verified

- Any real scriptable Mac app. The dictionaries of 22 installed apps could be read, but nothing was sent to those apps, because macOS would have asked for permission.
- Any real app's own MCP server.
- A real Figma design, which is still [its own ticket](https://github.com/globalanomalyindex/AppCap/issues/38).
- Windows and Linux, Safari and Firefox, and Electron apps.
- Large documents, and browsers with many tabs.
- What is selected and which tool is in use in a web app. The finder looks for lists of records, not for the app's state.

The prototype is on [a throwaway branch](https://github.com/globalanomalyindex/AppCap/tree/prototype/universal-reader/prototypes/universal-reader).
