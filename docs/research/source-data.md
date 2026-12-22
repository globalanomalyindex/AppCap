# How AppCap can get an app's own data, not just its picture and text

Researched on 2026-12-22 for [How can AppCap get an app's own data, not just its picture and text?](https://github.com/globalanomalyindex/AppCap/issues/37). Words such as capture, target window, window text and app context are used as `GLOSSARY.md` defines them.

## The question

A capture holds a screenshot, the window text and the app context. The maintainer also wants the data the app is drawing from. The example is Figma: with a design open, the layers on the canvas with their sizes, colours, fonts and styles, and what the design uses.

This document calls that **source data**. It is a working name, not yet a glossary term.

## Short answer

- **It can be done, app by app.** No general system interface was found that hands one program another program's internal data. Each app has to be asked in a way it supports.
- **There are four ways in:** an interface the app offers to other programs, an add-on that runs inside the app, the open document's file, and what the app puts on the clipboard when the user copies.
- **Figma has three of the four.** Copying a frame puts its real layer data on the clipboard, which was confirmed on public samples. Figma's plugin interface exports the full data officially. Figma's own local server returns an outline, variables and generated code, and needs a Dev or Full seat.
- **Appshots does not document anything like this.** Its page says that for apps such as Google Docs the agent may get only the screenshot, and that ChatGPT and Codex can use a matching installed plugin to reach the content ([Appshots](https://learn.chatgpt.com/codex/appshots)).
- **Every app can give a little more than it does today,** with no work per app: the developer's own names for elements, and the project folder behind a page served from the same machine.

## The four ways in

| Way in | What it gives | What it needs | Main risk |
| --- | --- | --- | --- |
| The app's own interface (a local server for agents, or scripting) | Live data, often including the selection | Usually switched on once; on macOS, scripting needs the Automation permission per app | The app decides what it returns; some limit it by plan |
| An add-on inside the app | Everything the app's add-on interface exposes | AppCap has to write, publish and update one per app, and the user has to install it | Most work |
| The open document's file | The whole saved document | A path, and a format that can be read | Unsaved changes are missing; many web-based apps have no file |
| Copying | The selected part, in the app's own format where it uses one | A selection, and someone pressing Copy | Formats can be undocumented; the clipboard is replaced |

## Figma

| Way in | What it returns | What the user has to do | Checked |
| --- | --- | --- | --- |
| Copying a frame | The layer tree with each layer's own properties | Select a frame. AppCap or the user presses Copy | Read from public samples. Not yet from a live copy |
| Figma's local server, `http://127.0.0.1:3845/mcp` | `get_metadata`: an outline with ids, names, types, positions and sizes. `get_variable_defs`: variables and styles used. `get_design_context`: code, React and Tailwind by default | Have a Dev or Full seat (Professional, Education, Organization, Government or Enterprise plan), use the desktop app, and switch the server on in Dev Mode | Documentation only |
| A plugin written for AppCap | The same JSON as Figma's REST API, through `exportAsync` with `JSON_REST_V1` | Start the plugin in each file. Only one plugin can run at a time | Documentation only |
| Accessibility | A hidden copy of the canvas made for screen readers: each object's type, name and state | Not known: whether it is there for a program that is not a screen reader | Figma's articles only |

Sources: [local server](https://developers.figma.com/docs/figma-mcp-server/local-server-installation/), [its tools](https://developers.figma.com/docs/figma-mcp-server/tools-and-prompts/), [its limits](https://developers.figma.com/docs/figma-mcp-server/rate-limits-access/), [plugin export](https://developers.figma.com/docs/plugins/api/ExportSettings/), [running plugins](https://help.figma.com/hc/en-us/articles/360042532714-Use-plugins-in-files), [canvas accessibility](https://www.figma.com/blog/building-accessibility-into-a-canvas-based-product/), [later improvements](https://www.figma.com/blog/introducing-screenreader-and-accessibility-features/).

- Only the desktop server can use the current selection. Figma's remote server needs a link to a frame or layer.
- Figma limits how often its server can be called: 200 times a day for a Dev seat on the Professional plan, 5,000 for a Full seat.

### What a copied frame holds

Figma puts HTML on the clipboard with its own binary data inside. That data carries a description of its own fields, so a reader does not need to know them in advance. A throwaway reader of about 100 lines, written for this test and not committed, read copies that three open-source projects keep for their own tests.

| Sample | Layers | Fields Figma describes per layer | Outline | Everything, as JSON |
| --- | --- | --- | --- | --- |
| [A component, from Grida](https://github.com/gridaco/grida/tree/d8dd491248/fixtures/test-fig/clipboard) | 5 | 532 | – | – |
| [Nested components, from OpenPencil](https://github.com/open-pencil/open-pencil/tree/6e424d7ebf/tests/fixtures/clipboard) | 9 | 622 | 419 characters | 12,490 characters |
| [A dashboard, from Feega](https://github.com/andreabuttarelli/feega/tree/bb1e8cac9e/inspect/src/host/figma-paste) | 875 | 635 | 57,176 characters | 1,261,549 characters |

- **Seen in these samples:** the layer tree with names and types, sizes, positions, fill and stroke colours, corner radius, shadows, font family, weight and size, text, line height, letter spacing, layout constraints, components with their instances, and styles by name (the dashboard holds a fill, an effect and a grid style, and four layers that use one).
- **Described by the format but not seen with a value:** auto layout, variables, images used as fills, prototype interactions, export settings and plugin data. None of the samples used the first three; the others were not looked for.
- **Not there:** the tool in use in the editor. Nothing in the samples records it.
- **Hidden layers are included.** The 875-layer sample held 4.
- **One reader handled all of them** although the number of fields differed, which suggests the format survives Figma's updates.
- Reading the 875-layer sample took 43 ms in Python.
- Grida documents its samples as captured from Figma. The other two projects do not say how theirs were made. A fourth sample was left out because its project says it was built by hand.
- For Rust there is a [`kiwi-schema`](https://github.com/evanw/kiwi) crate by the author of the underlying format, last released in 2023. It was not tried.

### Figma's terms

Both the [terms of service](https://www.figma.com/legal/tos/) and the [developer terms](https://www.figma.com/legal/developer-terms/) say that a customer will not reverse engineer the services or try to discover their underlying structure, except where the law does not allow that restriction. The clipboard format is not documented by Figma. Whether reading a user's own copied layers falls under this is a legal question this research cannot settle. The local server and the plugin interface are both documented for other programs to use.

## Other apps

None of these were run, apart from Blender.

| App | Way in | What it gives | Source |
| --- | --- | --- | --- |
| Sketch | Built-in local server, `http://localhost:31126/mcp`, from version 2025.2.4. Not in the Mac App Store version | Read and change document data | [Sketch](https://www.sketch.com/docs/mcp-server/) |
| Penpot | Its own MCP server | Not looked at in detail | [Penpot](https://help.penpot.app/mcp/) |
| Blender 5.1.1 | Its own command line, on the saved file | Objects, positions, modifiers with their settings, materials, lights, mesh sizes | Tested, below |
| Roblox Studio | Built-in MCP server, run as a local process | `search_game_tree`, `inspect_instance` with all readable properties, `script_read` | [Roblox](https://create.roblox.com/docs/studio/mcp) |
| Numbers 13.2, Keynote, Pages | macOS scripting | In Numbers, each cell's value, shown value and formula, and the selected range | The app's scripting dictionary |
| Excel | Its object model, from another program | The formula behind each cell | [Microsoft](https://learn.microsoft.com/en-us/office/vba/api/excel.range.formula) |
| Xcode | Its own MCP server. The user allows agents in settings, and Xcode alerts when one connects | The project and Xcode's own actions | [Apple](https://developer.apple.com/documentation/xcode/giving-external-agents-access-to-xcode) |
| JetBrains IDEs | Built-in MCP server, from version 2025.2 | The tools the IDE chooses to offer | [JetBrains](https://www.jetbrains.com/help/idea/mcp-server.html) |
| Chrome | Attaching to the running browser, which asks the user to allow the session | Everything in the profile: open tabs, cookies and stored data, far more than one page | [Chrome](https://developer.chrome.com/docs/devtools/agents/use-cases/auto-connect) |

Several of these servers can also change the document. AppCap would have to call only the reading tools, by name.

**Blender test.** Blender was started with no window and factory settings. It built a made-up scene, saved it, reopened it and listed its data: a crate at 1, 0, 0.5 with a bevel of width 0.08 and 3 segments and a material called "Painted wood", and an area light. The whole run took 1.6 seconds, including starting Blender. The tool in use was not available this way. Neither are unsaved changes, which would need an add-on in the running Blender.

## What every app can give

These need no work per app. They help an agent find the code behind a window, which is a different thing from source data.

**The developer's own names for elements.** Accessibility carries them next to the text:

| Where | macOS | Windows | Linux |
| --- | --- | --- | --- |
| Web pages in Chromium browsers and Electron apps | `AXDOMIdentifier`, `AXDOMClassList` ([source](https://github.com/chromium/chromium/blob/5c36b773a5763420f25ae04bf3e8c851a2b3b9fa/ui/accessibility/platform/ax_platform_node_cocoa.mm)) | `AutomationId`, `ClassName` ([source](https://github.com/chromium/chromium/blob/5c36b773a5763420f25ae04bf3e8c851a2b3b9fa/ui/accessibility/platform/ax_platform_node_win.cc)) | `id`, `class`, `tag` ([source](https://github.com/chromium/chromium/blob/5c36b773a5763420f25ae04bf3e8c851a2b3b9fa/ui/accessibility/platform/ax_platform_node_base.cc)) |
| Firefox | `AXDOMIdentifier`; no class list was found ([source](https://github.com/mozilla-firefox/firefox/blob/a7e2219c438f305ad65f3a031d2b8b63f5e55a9c/accessible/mac/mozAccessible.mm)) | `AutomationId`, `ClassName` ([source](https://github.com/mozilla-firefox/firefox/blob/a7e2219c438f305ad65f3a031d2b8b63f5e55a9c/accessible/windows/uia/uiaRawElmProvider.cpp)) | `id`, `class`, `tag` ([source](https://github.com/mozilla-firefox/firefox/blob/a7e2219c438f305ad65f3a031d2b8b63f5e55a9c/accessible/generic/LocalAccessible.cpp)) |
| Safari and WebKit views | `AXDOMIdentifier`, `AXDOMClassList` ([source](https://github.com/WebKit/WebKit/blob/8258d2310e5c081df30b8c4ba4c8456c5dfbf05c/Source/WebCore/accessibility/mac/WebAccessibilityObjectWrapperMac.mm)) | – | Not checked |
| Native toolkits | `AXIdentifier`: SwiftUI (tested), [Qt](https://github.com/qt/qtbase/blob/415ddba138/src/plugins/platforms/cocoa/qcocoaaccessibilityelement.mm) | `AutomationId`: [WPF](https://github.com/dotnet/wpf/blob/6bdc37ecaa/src/Microsoft.DotNet.Wpf/src/PresentationFramework/System/Windows/Automation/Peers/FrameworkElementAutomationPeer.cs), [Qt](https://github.com/qt/qtbase/blob/415ddba138/src/plugins/platforms/windows/uiautomation/qwindowsuiamainprovider.cpp) | `AccessibleId`: [GTK 4](https://github.com/GNOME/gtk/blob/9fae511e77/gtk/a11y/gtkatspicontext.c) |

A test app on macOS 26.4 confirmed this for SwiftUI and for a WebKit page: a button came back with its id `save-btn` and its classes `btn btn-primary`, and the window with the path of its document. The app read its own window, because the test had no accessibility permission for others.

**The project behind a local page.** For a page at `http://127.0.0.1:48731`, a small program found the server listening on that port, its working directory and the repository around it. It took 2 to 5 ms and needed no permission. It can only see programs run by the same user, and a server inside a container would probably not lead to the project. Not tested on Windows or Linux.

**The app's recent log lines, on macOS.** `log show` returned the test app's own error line in 0.7 to 1.4 seconds, on an administrator account without `sudo`. The system had already replaced a value not marked public with `<private>`. Two limits: a test app that did almost nothing produced 334 lines in a minute, nearly all from system libraries, and anything an app only prints is not there.

## What this means for AppCap's decisions

1. **The map ruled out "content plugins for apps such as Google Docs".** The maintainer has now asked for this kind of data, so that line no longer holds.
2. **"AppCap never clicks, types or scrolls in the captured app."** Pressing Copy for the user would break this rule. Reading a copy the user has made would not.
3. **[ADR 0001](https://github.com/globalanomalyindex/AppCap/blob/main/docs/adr/0001-no-network-connections.md) allows talking to other programs on the same machine,** so an app's local server is within the rule.
4. **Source data can hold things the user cannot see,** such as hidden layers. [ADR 0002](https://github.com/globalanomalyindex/AppCap/blob/main/docs/adr/0002-hold-back-only-what-is-declared.md) lets everything in a deliberately taken capture through whole, and it was decided for a window the user is looking at.
5. **It needs files of its own.** The outline of one 875-layer frame would take more than half of the 100,000 characters allowed for window text, and the full data is more than twelve times that limit. [Agents read large files only in part](https://github.com/globalanomalyindex/AppCap/issues/35), so a short outline and a separate full file would suit them.
6. **[What shape does window text take?](https://github.com/globalanomalyindex/AppCap/issues/12) left element ids out** because they "only matter for operating an app". They also let an agent find the code behind an element.
7. **A copy also reaches clipboard managers,** which AppCap cannot prevent for data another app writes.

## Not verified

- Anything in a live Figma window: a fresh copy, the local server, a plugin, and what accessibility gives.
- Auto layout, variables and image fills in copied data.
- Whether copying works in a file the user can only view.
- Whether any way in reveals the tool in use in Figma. Its toolbar may show it through accessibility.
- Whether macOS shows an alert when AppCap reads the clipboard. Apple has announced one ([macOS research](https://github.com/globalanomalyindex/AppCap/blob/research/macos-capabilities/docs/research/macos-capabilities.md)).
- Every app in the table except Blender.
- Figma on Linux. The local server needs Figma's desktop app, and whether there is one for Linux was not checked.
- Windows and Linux in general. Everything run here was run on macOS.

## Questions this raises

- Which way into Figma gives an agent the most useful data for the least setup?
- Which apps get this in v1, and what does a capture say for the rest?
- May AppCap press Copy in the captured app?
- Does AppCap ship add-ons for other apps?
