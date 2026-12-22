# How existing tools turn a window's accessibility tree into text for a model

Research for [issue #7](https://github.com/globalanomalyindex/AppCap/issues/7). Written 2026-12-21. Every repository cited below was read on that date at the commit named in its link, so the links keep pointing at the code that was actually read.

## The question

AppCap will read the target window's accessibility tree and has to turn it into window text that a language model reads well. This document surveys how other tools do that, so that the shape of AppCap's window text can be chosen with the precedents in view. For each tool it records five things: the format of the text, what is kept from the tree, how off-screen or virtualised material is handled, how the size is bounded and what is dropped first, and how password and other secure fields are treated.

## Short answer

Nine of the eleven tools surveyed give the model an **outline or list with one element per line**, in which each line carries the element's role, its label and, where there is one, its value and state. Hierarchy is shown by indentation in seven of them and discarded in the rest. Nobody gives a model raw JSON or raw XML as the primary text; those formats appear only as files kept beside the text for programs to read.

The tools disagree on three things that AppCap has to decide:

1. **Whether hierarchy is kept.** The prior-art macOS library, Playwright, Chrome DevTools MCP, Cua and Terminator keep it. browser-use 1.0, the OSWorld baseline and the Windows prior art's summary flatten it.
2. **What happens to long text.** The two prior-art projects are at opposite ends. The macOS one cuts every value to about 500 characters, so a document open in an editor is mostly lost. The Windows one collects document text separately and keeps up to 200,000 characters of it.
3. **Whether secure fields are suppressed by the tool or left to the app.** Four tools suppress them actively. Playwright prints password values in the clear. The macOS prior art has no secure-field handling at all.

Published evaluations do not single out one serialisation as best. They do show that the choice interacts with model strength: in a 2026 study, strong models did better with fuller, more verbose page text and weak models did worse, and switching between an XML-tagged and an indented layout did not change that direction.

Three candidate shapes are worth putting in front of the user. They are described with examples in [Candidate shapes](#candidate-shapes):

- **Shape 1, outline.** An indented outline of the pruned tree, one element per line, with long text kept whole in place.
- **Shape 2, reading-order text.** Flat text in reading order with light Markdown marks and no hierarchy.
- **Shape 3, two parts.** A short list of controls followed by the long text of the window in full.

## Terms used in this document

The AppCap words (capture, target window, screenshot, window text, off-screen text, app context, agent, delivery) are used as `GLOSSARY.md` defines them. The other terms are these.

- **Accessibility tree.** The structured description of a window that an app publishes for assistive technology such as screen readers. It is a tree of elements. Each element has a *role* (button, text field, table row), usually a *label* (the name a screen reader would speak), sometimes a *value* (the text in a field, the position of a slider) and *state* (disabled, selected, expanded, focused). macOS publishes it through the Accessibility API, whose names begin with `AX`. Windows publishes it through UI Automation, shortened to UIA. Linux publishes it through AT-SPI.
- **Serialise.** To write a tree out as text.
- **Token.** The unit in which language models count text. A token is roughly three or four characters of English.
- **Viewport.** The part of a scrollable area that is on screen.
- **Virtualised.** A list or table is virtualised when the app only creates elements for the rows that are on screen. Rows that are scrolled out of view do not exist in the tree until the user scrolls to them.
- **DOM.** The tree of elements that makes up a web page inside a browser. It is separate from, and larger than, the page's accessibility tree.
- **Ref or index.** A short identifier a tool prints beside an element so that a model can say "click element 12". AppCap does not act on the target window, so it has no use for these.
- **Snapshot.** Several tools call their output a snapshot. This document uses the word only as the proper name of those tools' features. It is never used for an AppCap capture.

## How the survey was done

Each tool was studied from its own documentation and source code, read on the web. Nothing was cloned, built or run, so every statement about behaviour is a statement about what the code says, and none was confirmed by running the tool. The examples of each format were written for this document to illustrate the grammar. They all describe the same imaginary window, an invoice open in an app called Ledger, so that the formats can be compared by eye. They are not output copied from any tool.

Numbers from research papers were extracted from the arXiv HTML versions through an automated page reader. They are given with their table or section number so they can be checked against the paper before being relied on elsewhere.

## 1. The parity target: Appshots

OpenAI's documentation says an appshot holds a screenshot of the visible window and the text available from that window, and that text outside the visible scroll area is included only where the app makes it available. It names Accessibility as the macOS permission used to read the text. It says that for some Google web apps the agent may receive only the screenshot. It does not describe the format of the text, any size limit, or any treatment of password fields ([Appshots documentation][openai-appshots]).

The open-source Codex repository contains only an organisation policy switch for the feature, `allow_appshots`. A code search of that repository on 2026-12-21 found no code that produces or formats an appshot ([config_requirements.rs][codex-config]). **The format of the parity target's text therefore cannot be verified from a primary source.**

## 2. Prior art on macOS: EYHN/appshots and KWWKComputerUseCore

EYHN/appshots is a small menu bar app. It does not produce the text itself. It calls a library by the same author, KWWKComputerUseCore, which is included as a git submodule, and saves what the library returns ([README][eyhn-readme], [.gitmodules][eyhn-gitmodules]). The library was written to let a model operate apps, and the app reuses its output for reading.

**Format.** An indented outline, one element per line, with one tab per level. The outline sits inside an XML-style `<app_state>` tag, under two header lines that give the app's bundle identifier, process number, window title and app name. After the outline come a sentence describing the focused element and, if the user has selected text, that text in a fenced block. The paths and pixel size of the screenshot follow the closing tag ([ComputerUseCore.swift, formattedState][kwwk-core-format], [StateFormatter.swift][kwwk-fmt]).

**What is kept.** Each line has the role turned into plain words (for example "text field", "standard window"), then the first non-empty one of title, description, help text, value and identifier. State follows in brackets: disabled, selected, expanded, and "settable" with the type of the value. After that come any of the other label fields that add something, the link address, the value, and the names of unusual actions ([StateFormatter.swift][kwwk-fmt]). The library can print an index before each element; EYHN/appshots turns that off, along with the list of the app's other windows ([AppshotCaptureService.swift][eyhn-capture]). Coordinates are not printed. Elements are left out when they carry nothing to show: unnamed containers, images without a label, and text that only repeats its parent's label ([StateFormatter.swift, shouldPresent][kwwk-fmt-present]).

**Off-screen and virtualised material.** The library can drop elements whose frame lies outside the visible area. EYHN/appshots switches that filter off, so elements scrolled out of view inside ordinary scroll areas and web pages are kept ([AppshotCaptureService.swift][eyhn-capture], [ComputerUseCore.swift, flattenTree][kwwk-core-flatten]). Tables, outlines and lists are the exception. For those the library walks only the rows macOS reports as visible, whatever the filter setting, and prints a summary of the form "showing 5-30 of 400 items" on the container's line ([AXHelpers.swift][kwwk-ax-walk]). **Off-screen rows of tables and lists are therefore not in the text.**

**Size.** There is no limit on the number of elements and no limit on total size. Depth is limited to 64 levels. Individual strings are limited: 240 characters for the label on a line, 500 for a value or other detail, 2,000 for the selected text. A string over its limit is cut and a note states how many characters were removed ([StateFormatter.swift, limits][kwwk-fmt-limits], [truncate][kwwk-fmt-trunc]). **The 500-character limit applies to the value of a text area, so a long document in an editor is reduced to its first few hundred characters**, even though EYHN/appshots asks for line breaks in text areas to be preserved.

**Secure fields.** No handling was found. Neither the formatter nor the tree walker mentions secure or password fields, and a code search of the library's repository for "Secure" returned nothing. The library prints whatever value macOS returns for the field.

**How the result reaches the agent.** The app writes the screenshot and the text to two files under `/tmp/appshots` and puts a one-line reference to both paths on the clipboard. The agent reads the files itself ([AppshotStore.swift][eyhn-store]).

Illustration:

```text
Computer Use state
<app_state surface="window">
App=com.example.ledger (pid 4121)
Window: "Invoice 1042", App: Ledger.
standard window Invoice 1042
	heading Invoice 1042
	text field Customer (settable, string) Value: Acme Ltd
	check box Paid (settable, int) Value: 1
	table Line items (showing 1-3 of 200 items)
		row
			text Widget
	button Save
</app_state>
Screenshot: /tmp/appshots/Ledger-1.png
```

A related detail matters for a later ticket. Apps built on Chromium, which includes Electron apps, expose little of their window through the macOS Accessibility API until an assistive tool asks. The library asks by setting an attribute named `AXManualAccessibility` or `AXEnhancedUserInterface` on the target app ([ChromiumAccessibilityActivation.swift][kwwk-chromium]). Electron documents `AXManualAccessibility` as the way for third-party assistive technology to switch accessibility on ([Electron accessibility guide][electron-a11y]).

## 3. Prior art on Windows: windows-appshots

windows-appshots is a C# helper with a small server that the agent calls over the Model Context Protocol (MCP), a local protocol through which an agent calls tools ([README][wa-readme]).

**Format.** One capture is a folder of five files: `manifest.json`, the screenshot, `accessibility-tree.json`, `accessible-text.txt` and `model-context.md` ([README][wa-readme]). Only `model-context.md` and the screenshot are given to the model directly. The server adds the paths of the other files so the agent can open them if it wants more ([server-lib.mjs][wa-server]). The Markdown file has three parts: a short header (app, window title, time, element count, whether anything was cut), a flat bullet list headed "Interactive and informative controls", and a section headed "Exposed document text" ([AppshotCapture.cs, BuildModelContext][wa-context]).

**What is kept.** The JSON file is a flat array with one object per element. Each object has an id, its parent's id, depth, control type, name, automation id, class name, framework, enabled, focused, off-screen, password, bounding box, value, text and the names of the UIA control patterns the element supports ([AppshotCapture.cs, ElementModel][wa-model]). The Markdown list is much thinner. It has one bullet for each element that has a name, a value or a pattern, giving control type, name, value, "disabled", "offscreen" and the pattern names. Hierarchy and coordinates are absent from it, and so is whether a checkbox is ticked, because toggle state is never read ([BuildModelContext][wa-context], [ReadElement][wa-read]).

**Off-screen and virtualised material.** The whole UIA subtree of the window is walked regardless of whether an element is on screen, and elements that Windows flags as off-screen are marked with the word "offscreen" ([WalkElement][wa-walk], [BuildModelContext][wa-context]). For any element that offers the UIA Text pattern, the helper asks for the text of the whole document range, which covers text scrolled out of view ([ReadElement][wa-read]). The README states that the text can include material outside the visible viewport ([README][wa-readme]). No code was found that asks a virtualised list to create its off-screen rows.

**Size.** The walk stops at 5,000 elements, 40 levels of depth, 200,000 characters of document text or 15 seconds, whichever comes first, and the manifest records that it was cut short and which limits applied ([AppshotCapture.cs, limits][wa-limits], [WalkElement][wa-walk]). The walk runs in a separate worker process that is killed two seconds after the deadline, because an unresponsive app can otherwise stall it ([README][wa-readme]). The Markdown file has tighter limits of its own: 1,000 bullets, 300 characters per name or value, and 50,000 characters of document text, each cut marked by a line saying so ([BuildModelContext][wa-context]). Because the walk is depth-first and stops at the limit, what is lost first is whatever comes last in the tree.

**Secure fields.** Elements that Windows marks as passwords keep their basic properties, but their value and text are never read, and they are left out of the Markdown list entirely ([ReadElement][wa-read], [BuildModelContext][wa-context]). On top of that, every string passes through a pattern-based redactor that replaces private keys, authorisation headers, session cookies, passwords inside connection addresses, well-known provider token formats, and the values of fields whose label looks like "password" or "API key". The manifest records how many replacements of each kind were made. If the redactor fails, nothing is published ([CredentialRedactor.cs][wa-redactor], [PRIVACY.md][wa-privacy]). The screenshot is not redacted ([README][wa-readme]). The project's documents also state that captured text is untrusted data and not instructions for the agent ([PRIVACY.md][wa-privacy]).

Illustration of `model-context.md`:

```markdown
# Windows AppShot

- Application: Ledger
- Window: Invoice 1042
- Elements: 148
- Truncated: false

## Interactive and informative controls

- Window "Invoice 1042"
- Edit "Customer", value "Acme Ltd", patterns: Value, Text
- CheckBox "Paid", patterns: Toggle
- DataItem "Line 57", offscreen, patterns: SelectionItem
- Button "Save", patterns: Invoke

## Exposed document text

[node 23 Notes]
Customer asked for a revised due date.
```

## 4. Playwright ARIA snapshots and Playwright MCP

Playwright is a browser automation library. Its ARIA snapshot is a text rendering of a web page's accessibility tree, built by Playwright's own script inside the page ([ARIA snapshots guide][pw-docs]). Playwright MCP is the server that hands these to agents ([Playwright MCP README][pwmcp-readme]).

**Format.** YAML, a plain-text data format in which nesting is shown by two-space indentation and each item starts with a dash. Each line is a role, then the label in double quotes, then attributes in square brackets ([ARIA snapshots guide][pw-docs], [renderer][pw-render]). A JSON rendering of the same tree is also available ([Locator API reference][pw-api]).

**What is kept.** Role, label, and the states checked, disabled, expanded, level, pressed, selected, invalid, required and active (meaning focused). Text appears either after a colon on the element's line or as its own `text` line. A link's address and a text box's placeholder appear as child lines that begin with a slash. The value of a text input is printed as the element's text ([renderer][pw-render], [generator][pw-gen]). A mode intended for models adds a `[ref=e12]` identifier to visible elements that can be clicked and a marker for elements that show a pointer cursor. Bounding boxes are printed only on request ([generator][pw-gen], [Playwright MCP README][pwmcp-readme]).

**Pruning.** In the mode for models a separate pass removes whatever repeats: images with no label, wrapper elements with a single child, a label that only repeats the text of the element's children, and child text that only repeats the parent's label ([distiller][pw-distill]).

**Off-screen and virtualised material.** The generator has no viewport test. An element is included if it is exposed to assistive technology or is rendered, and "rendered" means it has a non-empty box and is not styled invisible. Text further down a long page is therefore included ([generator][pw-gen], [domUtils.ts][pw-dom]). Rows that a virtualised list has not created are not in the page and cannot be included.

**Size.** There is no limit on total size. The only bound is an optional depth, below which children are not printed ([generator][pw-gen]). Playwright MCP works around large pages instead of cutting them: it can write the snapshot to a file, restrict it to one element's subtree, and search it for text and return only the matching lines ([Playwright MCP README][pwmcp-readme]).

**Secure fields.** **Password values are printed in the clear.** An `<input type="password">` is given the role of a text box, and the value of every input other than checkboxes, radio buttons and file pickers is printed ([roleUtils.ts][pw-role], [generator, line 324][pw-gen-value]). This was reported to Playwright MCP in April 2026 and closed the same day. A maintainer replied that the server's `secrets` option is the way to keep known strings out of responses ([issue 1566][pwmcp-1566]). That option replaces strings listed in advance, and the README itself describes it as a convenience and not a security feature ([Playwright MCP README][pwmcp-readme]).

Illustration, in the mode for models:

```yaml
- main [ref=e2]:
  - heading "Invoice 1042" [level=1] [ref=e3]
  - textbox "Customer" [active] [ref=e4]: Acme Ltd
  - checkbox "Paid" [checked] [ref=e5]
  - link "Help" [ref=e6] [cursor=pointer]:
    - /url: /help
  - button "Save" [ref=e7] [cursor=pointer]
```

## 5. browser-use

browser-use is an agent that operates a browser. It has had two different serialisations, and the change between them is itself a finding.

### Version 1.0 (current)

Version 1.0, released in late 2026, replaced the whole engine. Its migration guide says the agent no longer chooses actions from a dump of the DOM ([MIGRATING.md][bu-migrating]). The new page text comes from Chrome's own accessibility tree, fetched through the Chrome DevTools Protocol ([ax.py][bu-ax]).

**Format.** Flat text, one item per line in page order, between a first line that gives the page title and address and a closing marker. There is no indentation and no hierarchy ([ax.py, state][bu-ax-state]).

**What is kept.** A control is printed as an id in square brackets, its role, its label in quotes, an equals sign and its value, then states as bare words: checked or unchecked, expanded or collapsed, selected, disabled, focused. Headings are printed as Markdown `##` lines. Running text is printed as plain lines with no role, joined into one line per paragraph, list item or table row. The options of a drop-down are summarised as the first five and a count of the rest. An asterisk marks ids that are new since the last look ([ax.py, state][bu-ax-state]).

**Off-screen and virtualised material.** The whole page's tree is used, not just the viewport. A piece of text is kept only if it also appears in the text the page actually displays, which is worked out by a separate check of each element's visibility and opacity. The source explains that the accessibility tree keeps fully transparent text, such as a success message prepared in advance, and that models reported such text as if it were showing ([ax.py, visible-text check][bu-ax-visible]).

**Size.** The default budget is small: 3,000 characters. When the text is over budget, the first 80% of the budget is filled from the top, the last 20% from the bottom, and a line in the middle states how many lines were cut and how to ask for more. The source gives the reason for keeping the end: the final line of a dialog is usually its confirm button. Labels are cut at 150 characters and values at 100 ([ax.py, state][bu-ax-state]).

**Secure fields.** The serialiser has no password rule of its own and prints the value Chrome reports. Chrome replaces each character of a password field's value with a bullet in its accessibility tree, as described in [section 13](#13-what-the-platforms-do-with-secure-fields). When the agent types into a password field, the line reporting the action shows a character count in place of the text ([ax.py, type][bu-ax-secret]).

Illustration:

```text
[state] Invoice 1042 | https://ledger.example/invoices/1042
## Invoice 1042
[812] textbox "Customer" = "Acme Ltd" focused
[815] checkbox "Paid" checked
Total due 120.00 EUR
[830] button "Save"
[/state]
```

### Version 0.x (to 0.13.14)

**Format.** A tab-indented outline that imitates HTML. Only elements a user can interact with, scrollable containers and frames get a line, written as an index in square brackets followed by a pseudo-tag with a short list of attributes. Text is printed as plain lines between them ([serializer.py, serialize_tree][bu0-ser]).

**What is kept.** The tag name and a fixed list of attributes that includes title, type, name, role, value, placeholder, alt text and the ARIA label and state attributes, each cut at 100 characters, plus state taken from the accessibility tree ([views.py][bu0-views], [serializer.py][bu0-ser]).

**Off-screen material.** Elements within 1,000 pixels beyond the viewport are treated as visible and the rest are dropped ([service.py][bu0-service]). The text tells the model how much it is not seeing: a line gives the number of viewport-heights of page above and below, and markers show the start and end of the page ([prompts.py][bu0-prompts]).

**Size.** 40,000 characters by default, cut from the end, with a note that it was cut ([prompts.py][bu0-prompts]).

**Secure fields.** Explicitly suppressed. The serialiser never prints the value of a password input, whether it comes from the HTML attribute or from the accessibility tree, and a comment gives the reason: a value placed in the model's input could be extracted by instructions planted in a page ([serializer.py, password rule][bu0-ser-pw]).

Illustration:

```text
[Start of page]
Invoice 1042
[12]<input type=text name=customer value=Acme Ltd />
[13]<input type=checkbox name=paid checked=true />
Total due 120.00 EUR
*[14]<button />
	Save
[End of page]
```

## 6. Chrome DevTools MCP

This is the Chrome team's own server for agents ([snapshot tool][cdt-tool]).

**Format and what is kept.** An outline with two spaces per level. Each line has `uid=` and an identifier, the role, the label in quotes, then every other property of the element as a bare word or as `name="value"`. Plain text elements are printed without a role. Children that only repeat their parent's label are not printed. There are no coordinates ([SnapshotFormatter.ts][cdt-fmt]).

**Off-screen material.** The tree comes from the accessibility snapshot of Puppeteer, a browser automation library, for the whole page including frames. In the default mode it is limited to the elements Puppeteer considers interesting ([TextSnapshot.ts][cdt-snap]). The formatter does not test for the viewport. What Puppeteer counts as interesting was not checked.

**Size.** No limit. The tool can write the result to a file instead of returning it ([snapshot tool][cdt-tool]).

**Secure fields.** Nothing in the formatter. It prints the value Chrome reports.

Illustration:

```text
uid=1_0 RootWebArea "Invoice 1042"
  uid=1_1 heading "Invoice 1042" level="1"
  uid=1_2 textbox "Customer" focusable focused value="Acme Ltd"
  uid=1_3 checkbox "Paid" checked
  uid=1_4 button "Save"
```

## 7. OSWorld

OSWorld is a research benchmark for agents that operate a desktop, and its baseline agent is the most cited example of giving a desktop accessibility tree to a model ([OSWorld paper][osw-paper]). It is the only tool surveyed whose source reads the tree on all three platforms: through AT-SPI on Linux, through UIA on Windows and through the Accessibility API on macOS ([server main.py][osw-server-nodes]).

**Format.** The server returns raw XML with one XML element per accessibility element. The baseline agent does not give that to the model. It filters the elements and writes them as a table with tab-separated columns: tag, name, text, class, description, position and size ([agent.py, linearize][osw-linearize]). The linearising code accepts only Linux and Windows trees ([agent.py][osw-linearize]).

**What is kept.** Role (as the tag), label, text, class, description and screen coordinates. State is used to decide which rows to keep and is then discarded. Hierarchy is discarded ([agent.py, linearize][osw-linearize]).

**Off-screen material.** Dropped. A row is kept only if the element is showing and visible, is enabled or editable or expandable or checkable, has a label or text, and has a position and size on screen ([heuristic_retrieve.py][osw-filter]). In spreadsheets the server walks only the cells that are showing ([server main.py][osw-server-nodes]).

**Size.** The server limits depth to 50 and children per element to 1,024 ([server main.py, limits][osw-server-limits]). The agent then cuts the table to 10,000 tokens by default, removing the end and appending a marker ([agent.py, trim][osw-trim]). The paper reports that the raw XML can run to millions of tokens, and that about 6,000 tokens cover roughly 90% of single observations after filtering ([OSWorld paper][osw-paper], sections 4.1 and 5.2).

**Secure fields.** No handling was found in the server or the agent.

Illustration (columns are separated by tab characters in the real format):

```text
tag          name          text      class  description  position (top-left x&y)  size (w&h)
label        Invoice 1042  ""                            (412, 96)                (180, 28)
entry        Customer      Acme Ltd                      (412, 140)               (240, 30)
check-box    Paid          ""                            (412, 184)               (60, 22)
push-button  Save          ""                            (412, 228)               (72, 30)
```

## 8. Cua driver

Cua is an MIT-licensed toolkit for agents that operate a computer. Its driver is written in Rust and has separate code for macOS, Windows and Linux, which makes it the closest structural relative of AppCap in this survey.

**Format.** On macOS, an indented Markdown list with two spaces per level. An element that can be acted on is written as a dash, an index in square brackets, the platform's own role name, the title in quotes, an equals sign and the value in quotes, the description in parentheses, and a bracketed block with identifier, help text, placeholder, "enabled=false" and the list of actions. An element that cannot be acted on has no index ([tree.rs, header comment][cua-tree-format], [format_node_line][cua-tree-line]).

**What is kept.** Role, title, value, description, identifier, help, placeholder, enabled and actions. Hierarchy is kept. Coordinates are not printed. Two actions that every web element offers are left out of the text because, according to a comment in the source, listing them took about a third of a web page's text and told the reader nothing ([tree.rs][cua-tree-line]).

**Off-screen material.** No visibility test was found in the macOS tree walker.

**Size.** 2,000 elements and 25 levels of depth by default, with a time budget as well. When a limit is reached the partial tree is returned with a warning line. The source says the limits exist because Chromium-based apps can expose trees of more than ten thousand elements ([tree.rs, limits][cua-tree-limits]).

**Secure fields.** On Windows the value of an element flagged as a password is blanked, and a comment explains that apps are expected to blank it themselves but nothing in UIA enforces that ([uia/mod.rs][cua-uia]). On Linux the changelog records a fix so that a password field's mask is not read back as its value ([CHANGELOG][cua-changelog]). No secure-field rule was found in the macOS tree walker; other files in the macOS driver mention the secure text field role and were not read.

Illustration:

```text
- AXWindow "Invoice 1042"
  - AXHeading = "Invoice 1042"
  - [3] AXTextField "Customer" = "Acme Ltd" [actions=[confirm]]
  - [4] AXCheckBox "Paid" = "1" [actions=[press]]
  - [5] AXButton "Save" [actions=[press]]
```

## 9. Windows-MCP

Windows-MCP is an MIT-licensed server that lets agents operate Windows through UIA.

**Format.** A tree drawn with box-drawing characters, like the output of the `tree` command. Named containers appear as plain lines. Each interactive element appears as a label number, the coordinates of its centre, its control type, its name in quotes, a suggested action, and state flags in square brackets ([tree/views.py][wm-views]).

**What is kept.** Control type, name, centre coordinates, the suggested action, and the flags focused, password, value, range, selected text (first 100 characters), selected, toggle state, expanded state and keyboard shortcut. Containers that end up with no children are removed ([tree/views.py][wm-views]).

**Off-screen material.** Elements that Windows flags as off-screen are skipped, with exceptions for edit controls and for list items in browsers ([tree/service.py][wm-service-visible]).

**Size.** 500 elements by default. When the limit is reached the text ends with a note that says so and tells the reader how to narrow the request. The source says the limit exists because some apps expose grids with thousands of rows, and walking them can stall the target app for minutes ([tree/budget.py][wm-budget], [tree/views.py][wm-views]).

**Secure fields.** A password field is flagged with the word "password". In the code that was read, the field's value is still read from the legacy value property and printed if the app supplies one; only the word positions and the selected text are skipped for password fields ([tree/service.py][wm-service-pw]).

Illustration:

```text
desktop
└── window "Invoice 1042 - Ledger"
    ├── pane "Details"
    │   ├── [#0] (532,155) edit "Customer"  [action: fill]  [focused]  [value:"Acme Ltd"]
    │   └── [#1] (442,195) checkbox "Paid"  [action: toggle]
    └── [#2] (448,243) button "Save"  [action: click]
```

## 10. Terminator

Terminator is an MIT-licensed Rust library for operating Windows apps through UIA.

**Format and what is kept.** An outline with two spaces per level that the source calls compact YAML. Each line has `#` and an index, the role in square brackets, the name, and a parenthesised list: text, bounding box, disabled, focused, focusable, selected, toggled, value, and a count of children when the children themselves are not printed ([tree_formatter.rs][term-fmt]).

**Off-screen material, size, secure fields.** The formatter contains nothing on any of these. The code that builds the tree was not read, so whether limits are applied earlier is not established.

Illustration:

```text
#1 [Window] Invoice 1042 (bounds: [300,60,640,480])
  #2 [Edit] Customer (bounds: [412,140,240,30], focused, focusable, value: Acme Ltd)
  #3 [CheckBox] Paid (bounds: [412,184,60,22], focusable, toggled)
  #4 [Button] Save (bounds: [412,228,72,30], focusable)
```

## 11. Screenpipe

Screenpipe records what is on screen so it can be searched later. It is included because its accessibility crate is written in Rust for all three platforms and does the same job AppCap needs: reading text, not operating the app. **Its licence is a commercial one, not an open-source one** ([LICENSE.md][sp-license]). It is cited here as a description of behaviour only. No code from it can be used in AppCap.

**Format.** Two outputs side by side. The first is plain text: the text of every text-bearing element, joined with line breaks, with no roles and no hierarchy. The second is a list of elements, each with role, text, depth and bounding box and, optionally, value, help text, link address, placeholder and state flags ([tree/mod.rs, node and snapshot types][sp-types], [macos.rs, append_text][sp-append]).

**Off-screen material.** Kept and marked. Each element carries a flag saying whether its rectangle intersects the window's rectangle, so that a search can be restricted to text the user could actually see in the stored screenshot. The source documents the limit of this test: it catches text outside the window's frame but not text clipped by a scroll area inside the window ([tree/mod.rs, on_screen][sp-types]).

**Size.** 5,000 elements, 35 levels, 50,000 characters of text and 250 milliseconds per walk by default. Text over the limit is cut at the end. The reason for stopping is recorded ([tree/mod.rs, defaults][sp-defaults], [macos.rs, truncation][sp-trunc]).

**Secure fields.** The strictest in the survey. On macOS the secure text field role is skipped entirely ([macos.rs, skipped roles][sp-skip]). On Windows the value of an element flagged as a password is never extracted, and a comment notes that the value can contain the secret even when the flag is set ([windows.rs][sp-windows]). On Linux elements with the password role or the password state are skipped ([linux.rs][sp-linux]). Password manager apps are excluded by name ([macos.rs, excluded apps][sp-excluded]). A pattern-based pass then redacts recognised secrets from the text and from each element ([tree/mod.rs, redact_secrets][sp-redact]).

Illustration of the plain-text output:

```text
Invoice 1042
Customer
Acme Ltd
Paid
Save
```

## 12. Benchmark formats: WebArena and BrowserGym

WebArena is a benchmark for web agents. Its default text is the page's accessibility tree with one element per line: an identifier in square brackets, the role, and the text in quotes, followed by properties. The paper describes the tree as a more compact subset of the DOM and offers an option to limit the text to the viewport so that it fits models with short context ([WebArena paper][webarena-paper], sections 2.3 and 2.4).

BrowserGym, a later framework that runs WebArena and other benchmarks, produces the same family of format with one tab per level, and makes the main choices into switches: keep only visible elements, add coordinates, skip unnamed generic elements, and remove text that repeats its parent's label ([obs.py, flatten_axtree_to_str][bg-obs]).

Illustration:

```text
RootWebArea 'Invoice 1042', focused
	[a12] heading 'Invoice 1042'
	[a15] textbox 'Customer' value='Acme Ltd', focused
	[a18] checkbox 'Paid', checked='true'
	[a21] button 'Save'
```

## 13. What the platforms do with secure fields

A tool that prints whatever value the tree reports is relying on the platform or the app to keep secrets out. What the platforms promise is uneven.

- **Chromium (Chrome, Edge, Electron apps).** When the accessibility tree is asked for the value of a password field, Chromium returns one bullet character for each character typed. A browser setting can switch this masking off ([ax_node_object.cc][cr-mask], [ax_object.cc][cr-setting]). The content is protected. The length is not.
- **Windows.** Microsoft's specification for edit controls says a password field must set the `IsPassword` property and that asking it for its value must return an error ([Edit control type][ms-edit]). This is a requirement on the app, and two of the tools surveyed blank the value themselves because, in their authors' words in the source, apps do not always comply ([Cua, uia/mod.rs][cua-uia], [Screenpipe, windows.rs][sp-windows]).
- **Linux.** AT-SPI defines a role for password text, described as text that is not shown visibly to the user ([AT-SPI roles][atspi-role]). The role says nothing about what the text interface returns. Cua's changelog shows that at least one toolkit returns the mask characters ([Cua CHANGELOG][cua-changelog]).
- **macOS.** The Accessibility API has a secure text field role, which Screenpipe skips by name ([macos.rs][sp-skip]). What the system returns as that field's value could not be verified from Apple's documentation, which did not load for the automated reader.

## 14. Published evaluations

No published study was found that takes one accessibility tree, serialises it several ways, and measures which serialisation a model reads best for a reading task like AppCap's. The studies below are the nearest evidence. All of them measure agents that act on what they read, so they bear on AppCap only indirectly.

**Text from the tree is worth having beside a screenshot.** In OSWorld's main results, the best model given only the filtered tree solved 12.24% of tasks, while the best result with only a screenshot was 5.80%. Adding the tree to the screenshot raised GPT-4V from 5.26% to 12.17%. The authors add that the effect varies by model and that the tree's length is a cost ([OSWorld paper][osw-paper], table 5 and section 4.2). In Windows Agent Arena, adding marks derived from the UIA tree to the best configuration raised its success from 12.5% to 19.5%, though the same addition lowered another model's score slightly ([Windows Agent Arena paper][waa-paper], table 4).

**Reading the tree can be slow.** The Windows Agent Arena authors report that a UIA tree can take from a few seconds to several minutes to query ([Windows Agent Arena paper][waa-paper], section 4.2).

**Removing repetition helped an agent built on a 2024 model.** AgentOccam changed nothing about a web agent except its actions and the text it was shown. The text changes were: merging a plain-text element into the control that repeats it, rewriting tables and lists as Markdown, and dropping repeated text. On the authors' development subset the step that applied these raised success from 30.0% to 34.7% while the average text per step fell from about 3,570 to about 2,670 tokens. The full set of changes took the agent from 16.5% to 43.1% on WebArena ([AgentOccam paper][occam-paper], tables 2, 10 and 12). The authors describe the usual HTML and accessibility tree formats as long and repetitive.

**For strong models, more information beat less.** A 2026 study on the WorkArena benchmark compared the accessibility tree with the full HTML of the page, which is about eight times longer (roughly 6,700 against 56,700 tokens per step). Strong models did better with the HTML: one rose from 52.4% to 67.0% and another from 55.8% to 73.3%. Weak open models did worse with it, in one case falling from 46.4% to 27.6%. The authors conclude that the common practice of cutting the text down should be revisited for capable models ([Read More, Think More][rmtm-paper], table 1 and section 3.2). The study covers one benchmark and one website family, which its authors list as a limitation.

**Layout mattered less than what was included.** The same study rendered both the tree and the HTML in an XML-tagged layout and in an indented layout. The direction of every result stayed the same. For the accessibility tree with the strongest model, the XML-tagged layout scored 60.0% and the indented layout 55.8% ([Read More, Think More][rmtm-paper], table 2). That is one model on one benchmark and is not enough to prefer either layout.

**A pruned DOM was about as good as a screenshot.** A 2025 study found that 42% of raw page DOMs exceeded a 128,000-token context, and that a down-sampled DOM scored 73% against 67% for a marked-up screenshot, a difference that was not statistically significant ([Beyond Pixels][d2snap-paper]).

**For tables, markup beat plain separators.** A study of how models read tables found that HTML markup outperformed a plain layout with separators by 6.76 percentage points on its benchmark with GPT-3.5 ([Table Meets LLM][table-paper], section 5.2.1).

**What the makers of the two tested agents' models advise.** OpenAI's prompting guide for GPT-4.1 says that XML and a compact pipe-separated layout did well in its tests of long inputs made of many documents, that JSON did particularly poorly, and that Markdown headings are a good place to start ([GPT-4.1 prompting guide][openai-guide]). Anthropic's guide says XML tags help Claude tell the different parts of an input apart, and that long material should be placed above the request and wrapped in tags that separate each document's text from its source ([Claude prompting best practices][anthropic-guide]).

## 15. Comparison

Format and what is kept:

| Tool | Reads from | Text given to the model | Hierarchy | Roles | Value | State | Coordinates | Element ids |
|---|---|---|---|---|---|---|---|---|
| KWWKComputerUseCore, as EYHN/appshots uses it | macOS Accessibility | Tab-indented outline inside an XML-style tag | Yes | Yes, in plain words | Yes, cut at 500 characters | Disabled, selected, expanded, settable | No | No (switched off) |
| windows-appshots | Windows UIA | Markdown: flat bullet list plus document text. Full tree in a JSON file beside it | No in Markdown, yes in JSON | Yes | Yes | Disabled, off-screen | JSON only | JSON only |
| Playwright ARIA snapshot | Web page | YAML outline | Yes | Yes | Yes | Nine states | On request | In the mode for models |
| browser-use 1.0 | Chrome accessibility tree | Flat lines in page order | No | Controls only | Yes, cut at 100 characters | Five states | No | Yes |
| browser-use 0.x | Web page DOM | Tab-indented pseudo-HTML | Partial | As tag and attributes | Yes | Yes | No | Yes |
| Chrome DevTools MCP | Chrome accessibility tree | Two-space outline | Yes | Yes | Yes | All properties | No | Yes |
| OSWorld baseline | AT-SPI, UIA, macOS Accessibility | Tab-separated table | No | Yes | Yes | No (used only to filter) | Yes | No |
| Cua driver | macOS Accessibility, UIA, AT-SPI | Indented Markdown list | Yes | Yes, platform names | Yes | Enabled | No | Actionable elements only |
| Windows-MCP | Windows UIA | Box-drawing tree | Yes | Yes | Yes | Seven flags | Centre point | Yes |
| Terminator | Windows UIA | Two-space outline | Yes | Yes | Yes | Five flags | Bounding box | Yes |
| Screenpipe | macOS Accessibility, UIA, AT-SPI | Plain text lines, plus a separate element list | No in text, depth in list | List only | List only | List only | List only | No |

Off-screen material, size and secure fields:

| Tool | Off-screen material | Virtualised rows | Size limits | What is lost first | Says it was cut | Secure fields |
|---|---|---|---|---|---|---|
| KWWKComputerUseCore, as EYHN/appshots uses it | Kept, except table and list rows | Not read; a count is printed | Depth 64; 240, 500 and 2,000 characters per string; no total | The tail of each long string | Yes, per string | No handling found |
| windows-appshots | Kept and marked | Not read | 5,000 elements, depth 40, 200,000 characters, 15 seconds; summary 1,000 bullets and 50,000 characters | The end of the tree | Yes, in header and manifest | Value never read; pattern redaction as well |
| Playwright ARIA snapshot | Kept | Not in the page | Optional depth only | Deep children | No | Printed in the clear |
| browser-use 1.0 | Kept if displayed | Not addressed | 3,000 characters by default | The middle; top 80% and bottom 20% kept | Yes, with a line count | Left to Chrome's masking |
| browser-use 0.x | Dropped beyond 1,000 pixels | Not addressed | 40,000 characters | The end | Yes | Value never printed |
| Chrome DevTools MCP | Kept | Not in the page | None; can write to a file | Nothing | Not applicable | Left to Chrome's masking |
| OSWorld baseline | Dropped | Showing cells only | Depth 50, 1,024 children, 10,000 tokens | The end | Yes, a marker | No handling found |
| Cua driver | No test found (macOS) | Not addressed | 2,000 elements, depth 25, time budget | The end of the tree | Yes, a warning line | Blanked on Windows and Linux; not found in macOS walker |
| Windows-MCP | Dropped, with exceptions | Not addressed | 500 elements | The end of the tree | Yes, with advice | Flagged, value still printed if supplied |
| Terminator | Not established | Not established | Not established | Not established | Not established | Not established |
| Screenpipe | Kept and flagged per element | Not addressed | 5,000 elements, depth 35, 50,000 characters, 250 milliseconds | The end | Recorded, not in the text | Skipped on all three platforms; pattern redaction; password managers excluded |

## 16. Patterns that hold across the survey

These hold whichever shape is chosen.

1. **One element per line, role first, label in quotes.** Every outline format uses this, and it is the nearest thing to a convention. The label is quoted so that it cannot be confused with the role or the state words.
2. **Repetition is removed before anything is cut.** Unnamed containers, images without labels and text that repeats its parent's label are dropped by Playwright, Chrome DevTools MCP, BrowserGym, KWWKComputerUseCore and Windows-MCP. This is the cheapest reduction and loses nothing.
3. **Ids, coordinates and action lists exist for acting.** Every tool that prints them is a tool that clicks. Cua's authors measured action lists at about a third of a web page's text. AppCap does not act on the target window and can leave all three out.
4. **Every tool that reads native apps limits the walk by element count, depth and time**, not only by the size of the text. The limits range from 500 to 5,000 elements, from 25 to 64 levels, and from 250 milliseconds to 15 seconds. They exist because a single app can expose more than ten thousand elements and can stall while it is being read.
5. **Good tools say what they cut.** The better ones state the number of lines or characters removed, and browser-use 1.0 keeps the end as well as the beginning.
6. **Nobody reads virtualised rows.** No tool surveyed asks a list to create the rows that are scrolled out of view. The most any of them does is print how many rows exist.
7. **Secure fields need active suppression.** The tools that keep passwords out of their text do it themselves, by role or flag, on each platform. The tools that leave it to the app print passwords in at least one case.
8. **Text from the target window is untrusted.** Two projects say so in their own text or comments: it can contain instructions written by someone else, and it is going into an agent's input.

## Candidate shapes

Each example shows the same window. The first line, giving the app context, would be the same in all three and is shown once.

```text
App: Ledger | Window: Invoice 1042 | Document: /Users/sam/Invoices/1042.ledger
```

### Shape 1: outline

An indented outline of the pruned tree. One element per line: role in plain words, label in quotes, value after a colon, state in parentheses. No ids, coordinates or actions. Long values are kept whole as an indented block under the element, with their line breaks. This is the family that the macOS prior art, Playwright, Chrome DevTools MCP and Cua belong to, with the prior art's 500-character cut removed.

```text
window "Invoice 1042"
  toolbar
    button "Save"
    button "Send" (disabled)
  heading "Invoice 1042"
  text field "Customer": Acme Ltd (focused)
  checkbox "Paid" (checked)
  secure field "API token" (value not captured)
  text area "Notes":
    | Customer asked for a revised due date.
    | Agreed 14 January.
  table "Line items" (200 rows; rows 1-3 on screen)
    row: Widget | 4 | 30.00
    row: Gadget | 1 | 12.50
```

- **For.** It keeps the most. The model can tell which label belongs to which field, which rows belong to which table and which pane a control sits in. It is the layout most tools have converged on, and it matches the macOS prior art closely enough that parity is easy to argue. The 2026 study suggests that capable models, which is what the two tested agents run on, use extra structure and do not need it stripped.
- **Against.** It costs the most characters per unit of text, because every line carries a role and indentation. Windows that are mostly prose, such as an article in a browser, become a long run of lines that each begin with the word "text". Deeply nested web pages produce deep indentation unless wrapper elements are pruned well, and the pruning rules have to be written and tested per platform.
- **Open choices inside it.** The words used for roles need to be one vocabulary across three platforms, since macOS, Windows and Linux name roles differently. Whether to mark the boundary between on-screen and off-screen text also has to be decided.

### Shape 2: reading-order text

Flat text in the order a person would read the window, with light Markdown marks: headings as `#` lines, tables as Markdown tables, lists as bullets, a field as "label: value", and controls named in square brackets. No hierarchy. This is the direction browser-use 1.0 took, and it applies the changes AgentOccam tested.

```markdown
[button] Save  [button] Send (disabled)

# Invoice 1042

Customer: Acme Ltd (focused)
[x] Paid
API token: (secure field, value not captured)

Notes:
Customer asked for a revised due date.
Agreed 14 January.

Line items (200 rows; rows 1-3 on screen)

| Item | Qty | Price |
|---|---|---|
| Widget | 4 | 30.00 |
| Gadget | 1 | 12.50 |
```

- **For.** It is the shortest, and it reads like the window. It suits the commonest request to a coding agent, which is about what the window says: an error dialog, a log, a page of documentation. Tables as Markdown are compact, and a model can read them reliably.
- **Against.** It loses grouping. In a dense window such as an editor with several panes or a settings screen, the reader can no longer tell which heading a control falls under. Producing it needs judgement that the tree does not always support: deciding what counts as a heading, a list or a table differs by platform and by app, and when the guess is wrong nothing in the output shows it. It is furthest from both prior-art projects. The 2026 study is a caution against choosing the most reduced form for capable models.

### Shape 3: two parts

A short list of the window's controls, followed by the long text of the window in full under its own heading. Each block of long text is introduced by the label of the element it came from. This is the shape of the Windows prior art's Markdown file.

```markdown
## Controls

- button "Save"
- button "Send" (disabled)
- text field "Customer": Acme Ltd (focused)
- checkbox "Paid" (checked)
- secure field "API token" (value not captured)
- table "Line items" (200 rows; rows 1-3 on screen)

## Text

[Notes]
Customer asked for a revised due date.
Agreed 14 January.

[Line items]
Widget | 4 | 30.00
Gadget | 1 | 12.50
```

- **For.** Long text, which is where off-screen text mostly lives, is kept whole and easy to read, and it can be given its own size budget separate from the controls. When a window is too large, the controls can be cut hard without touching the text. It is simple to produce on all three platforms because the two parts come from different platform calls. It matches the Windows prior art.
- **Against.** The link between a piece of text and its place in the window is weakened to a label. Short text that is neither a control nor a document, such as the body of a dialog, has no obvious home and may end up in either part or both. The controls list is flat, so it has Shape 2's grouping problem without Shape 2's brevity.

### Choices that apply to every shape

- **Limits and the order of cutting.** The survey supports limiting the walk by elements, depth and time, limiting the text by characters, cutting repetition first, and stating in the text what was cut and how much. Keeping the end as well as the beginning is worth copying from browser-use 1.0.
- **Secure fields.** The survey supports naming the field and stating that its value was not captured, on every platform, without relying on the app.
- **On-screen and off-screen.** Only two tools mark which elements are on screen. A mark would let the model match the window text to the screenshot. It costs characters and needs a visibility test that the surveyed tools found hard to get right inside nested scroll areas.
- **The wrapper.** Both vendors' guides favour clearly delimited sections for long material, and Anthropic's favours XML-style tags that separate a document's text from its source. A wrapper is also the natural place to state that the window text is material from the target window and not instructions.
- **A fuller tree beside the text.** The Windows prior art writes the whole tree as a JSON file next to the text for the agent to open if it needs more. Whether AppCap does the same depends on the delivery decision, since it only works if the agent can read files.

## Questions this research surfaced

These came up during the survey and are not answered by it. Each is specific enough to be its own ticket.

1. **Virtualised lists.** For a list or table that keeps only its on-screen rows in the tree, does AppCap read the rows that are scrolled out of view? On macOS the full set of rows can be requested, and the prior art chooses not to. On Windows the rows must first be created through the UIA virtualised-item call, which Microsoft's documentation says may scroll the item into view ([Working with virtualized items][ms-virtual]). That may count as acting on the target window, which the map puts out of scope.
2. **Chromium and Electron apps.** May AppCap set the accessibility-enabling attribute on a Chromium-based target app so that it exposes its window text, given that this changes the state of the target app, and what is the equivalent step on Windows and Linux? Without it, a large class of apps, including most code editors and chat apps, may yield little or no window text on macOS.
3. **Secrets outside secure fields.** Does AppCap redact recognised secrets such as API keys and tokens from window text when they appear in ordinary fields, terminals and editors, as two of the surveyed tools do? If so, what does it say about the screenshot, which shows the same secrets and is not redacted by any tool surveyed?
4. **Windows AppCap should refuse.** Should AppCap decline or warn when the target window belongs to a password manager or is a private browsing window, as Screenpipe does?
5. **The size budget.** What is the largest window text the two tested agents accept in their input, and is the window text placed in the input directly or as a reference to a file the agent reads? Both prior-art projects use a file. The answer sets the character limit and decides whether a fuller tree can travel beside the text.
6. **The time budget on Windows.** Given the report that a UIA tree can take from seconds to minutes to read, what is the deadline for reading window text, and does the read run in a separate process that can be abandoned, as the Windows prior art does?
7. **One role vocabulary.** What single set of role words does AppCap use across macOS, Windows and Linux, and how are platform roles mapped to it?

## Tensions with the map's standing constraints

Nothing found contradicts a standing constraint outright. Four findings pull against them and should be seen before the window-text decision is made.

- **"Window text (on-screen and off-screen, where the app exposes it)".** The macOS prior art does not deliver all the off-screen text the app exposes. It leaves out off-screen rows of tables and lists, and it cuts long values to about 500 characters. Matching the prior art and meeting this constraint are therefore different targets on macOS. The Windows prior art comes much closer to the constraint.
- **"Delivery places the capture in the agent's input" as "one unit".** Every tool surveyed either limits the text hard or keeps it out of the model's input and hands over a file path. Window text that honours the off-screen constraint can run to tens of thousands of characters. This is a tension between two constraints, to be settled in the delivery ticket.
- **"Controlling or acting on the captured app" is out of scope.** Two steps that would increase how much window text is available, enabling accessibility in Chromium-based apps and creating virtualised rows, change the state of the target app. Whether they count as acting on it needs a decision.
- **"When an app exposes no window text, the capture ... says that no window text was available."** The survey shows a middle case the constraint does not name: text was available but was cut short by a limit or a deadline. The Windows prior art records this explicitly. The capture should be able to say "partial" as well as "none".

ADR 0001 (no network connections) is not affected. Nothing in any shape needs the network.

## What could not be verified

- **The text format of OpenAI's Appshots.** It is not documented and is not in the open-source Codex repository.
- **Whether KWWKComputerUseCore's output imitates the output of OpenAI's own tools.** The wording of its header suggests it, and nothing confirms it.
- **What macOS returns as the value of a secure text field.** Apple's documentation page did not load for the automated reader. This needs a test on a real machine.
- **Whether macOS, Windows and Linux expose a web page's off-screen text through their accessibility interfaces in the same way Chrome's developer protocol does.** The browser tools surveyed read the tree from inside the browser. AppCap will read it from outside.
- **Any behaviour at run time.** Nothing was run. In particular, the claim that Windows-MCP prints a password field's value rests on reading one code path.
- **Terminator's limits and secure-field handling**, because only its formatter was read, and **Cua's secure-field handling on macOS**, because only its tree walker was read.
- **What Puppeteer's "interesting only" filter keeps**, which decides what Chrome DevTools MCP shows by default.
- **Paper figures.** They were read from arXiv's HTML by an automated reader and cited with table numbers. They should be checked against the papers before being quoted elsewhere.
- **Token cost of each candidate shape.** No measurement was made. The statements about relative length are reasoning from the formats, not data. A small measurement on a few real windows would settle it, and belongs with a prototype.
- **Tools not surveyed.** Microsoft UFO, Agent S, Peekaboo and Stagehand were identified and not read.

## Sources

Prior art and reference:

- [Appshots documentation][openai-appshots] (OpenAI)
- [openai/codex, config_requirements.rs][codex-config]
- [EYHN/appshots][eyhn-readme] and [EYHN/kwwk-computer-use-core][kwwk-readme]
- [brianmulder/windows-appshots][wa-readme]

Tools:

- [Playwright ARIA snapshots guide][pw-docs], [microsoft/playwright][pw-gen], [microsoft/playwright-mcp][pwmcp-readme]
- [browser-use/browser-use][bu-ax]
- [ChromeDevTools/chrome-devtools-mcp][cdt-fmt]
- [xlang-ai/OSWorld][osw-linearize]
- [trycua/cua][cua-tree-format]
- [CursorTouch/Windows-MCP][wm-views]
- [mediar-ai/terminator][term-fmt]
- [screenpipe/screenpipe][sp-types]
- [ServiceNow/BrowserGym][bg-obs]

Platforms:

- [Chromium, ax_node_object.cc][cr-mask]
- [Microsoft Learn, Edit control type][ms-edit] and [Working with virtualized items][ms-virtual]
- [AT-SPI role list][atspi-role]
- [Electron accessibility guide][electron-a11y]

Papers and vendor guides:

- [OSWorld][osw-paper] (arXiv 2404.07972)
- [Windows Agent Arena][waa-paper] (arXiv 2409.08264)
- [WebArena][webarena-paper] (arXiv 2307.13854)
- [AgentOccam][occam-paper] (arXiv 2410.13825)
- [Read More, Think More: Revisiting Observation Reduction for Web Agents][rmtm-paper] (arXiv 2604.01535)
- [Beyond Pixels: Exploring DOM Downsampling for LLM-Based Web Agents][d2snap-paper] (arXiv 2508.04412)
- [Table Meets LLM][table-paper] (arXiv 2305.13062)
- [GPT-4.1 prompting guide][openai-guide] (OpenAI)
- [Claude prompting best practices][anthropic-guide] (Anthropic)

[openai-appshots]: https://learn.chatgpt.com/codex/appshots
[codex-config]: https://github.com/openai/codex/blob/37c4a209808a03963c1d4384cd1c64c4d2bac26f/codex-rs/config/src/config_requirements.rs#L1367

[eyhn-readme]: https://github.com/EYHN/appshots/blob/ac74a7400d2223aee0c42061f75ba995e64d8977/README.md
[eyhn-gitmodules]: https://github.com/EYHN/appshots/blob/ac74a7400d2223aee0c42061f75ba995e64d8977/.gitmodules
[eyhn-capture]: https://github.com/EYHN/appshots/blob/ac74a7400d2223aee0c42061f75ba995e64d8977/Sources/Appshots/AppshotCaptureService.swift#L10-L21
[eyhn-store]: https://github.com/EYHN/appshots/blob/ac74a7400d2223aee0c42061f75ba995e64d8977/Sources/Appshots/AppshotStore.swift#L29-L39

[kwwk-readme]: https://github.com/EYHN/kwwk-computer-use-core/blob/eddd9e5475095de58bcb81cafbad79d1f5c5495d/README.md
[kwwk-fmt]: https://github.com/EYHN/kwwk-computer-use-core/blob/eddd9e5475095de58bcb81cafbad79d1f5c5495d/Sources/KWWKComputerUseCore/StateFormatter.swift
[kwwk-fmt-limits]: https://github.com/EYHN/kwwk-computer-use-core/blob/eddd9e5475095de58bcb81cafbad79d1f5c5495d/Sources/KWWKComputerUseCore/StateFormatter.swift#L5-L7
[kwwk-fmt-present]: https://github.com/EYHN/kwwk-computer-use-core/blob/eddd9e5475095de58bcb81cafbad79d1f5c5495d/Sources/KWWKComputerUseCore/StateFormatter.swift#L106
[kwwk-fmt-trunc]: https://github.com/EYHN/kwwk-computer-use-core/blob/eddd9e5475095de58bcb81cafbad79d1f5c5495d/Sources/KWWKComputerUseCore/StateFormatter.swift#L442
[kwwk-core-format]: https://github.com/EYHN/kwwk-computer-use-core/blob/eddd9e5475095de58bcb81cafbad79d1f5c5495d/Sources/KWWKComputerUseCore/ComputerUseCore.swift#L294
[kwwk-core-flatten]: https://github.com/EYHN/kwwk-computer-use-core/blob/eddd9e5475095de58bcb81cafbad79d1f5c5495d/Sources/KWWKComputerUseCore/ComputerUseCore.swift#L971
[kwwk-ax-walk]: https://github.com/EYHN/kwwk-computer-use-core/blob/eddd9e5475095de58bcb81cafbad79d1f5c5495d/Sources/KWWKComputerUseCore/AXHelpers.swift#L130-L175
[kwwk-chromium]: https://github.com/EYHN/kwwk-computer-use-core/blob/eddd9e5475095de58bcb81cafbad79d1f5c5495d/Sources/KWWKComputerUseCore/ChromiumAccessibilityActivation.swift#L56-L59

[wa-readme]: https://github.com/brianmulder/windows-appshots/blob/273a1412487e7643aaef9d3918687556c3b4fb84/README.md
[wa-privacy]: https://github.com/brianmulder/windows-appshots/blob/273a1412487e7643aaef9d3918687556c3b4fb84/PRIVACY.md
[wa-limits]: https://github.com/brianmulder/windows-appshots/blob/273a1412487e7643aaef9d3918687556c3b4fb84/native/AppshotCapture.cs#L96-L99
[wa-model]: https://github.com/brianmulder/windows-appshots/blob/273a1412487e7643aaef9d3918687556c3b4fb84/native/AppshotCapture.cs#L133
[wa-walk]: https://github.com/brianmulder/windows-appshots/blob/273a1412487e7643aaef9d3918687556c3b4fb84/native/AppshotCapture.cs#L585-L622
[wa-read]: https://github.com/brianmulder/windows-appshots/blob/273a1412487e7643aaef9d3918687556c3b4fb84/native/AppshotCapture.cs#L624-L699
[wa-context]: https://github.com/brianmulder/windows-appshots/blob/273a1412487e7643aaef9d3918687556c3b4fb84/native/AppshotCapture.cs#L743-L799
[wa-redactor]: https://github.com/brianmulder/windows-appshots/blob/273a1412487e7643aaef9d3918687556c3b4fb84/native/CredentialRedactor.cs
[wa-server]: https://github.com/brianmulder/windows-appshots/blob/273a1412487e7643aaef9d3918687556c3b4fb84/mcp/server-lib.mjs#L173-L216

[pw-docs]: https://playwright.dev/docs/aria-snapshots
[pw-gen]: https://github.com/microsoft/playwright/blob/9620689a07e646d9f503cb6d9da0cd505fff17df/packages/injected/src/ariaSnapshot.ts
[pw-gen-value]: https://github.com/microsoft/playwright/blob/9620689a07e646d9f503cb6d9da0cd505fff17df/packages/injected/src/ariaSnapshot.ts#L324
[pw-distill]: https://github.com/microsoft/playwright/blob/9620689a07e646d9f503cb6d9da0cd505fff17df/packages/injected/src/ariaSnapshotDistiller.ts
[pw-render]: https://github.com/microsoft/playwright/blob/9620689a07e646d9f503cb6d9da0cd505fff17df/packages/isomorphic/ariaSnapshotRenderer.ts
[pw-role]: https://github.com/microsoft/playwright/blob/9620689a07e646d9f503cb6d9da0cd505fff17df/packages/injected/src/roleUtils.ts#L124-L141
[pw-dom]: https://github.com/microsoft/playwright/blob/9620689a07e646d9f503cb6d9da0cd505fff17df/packages/injected/src/domUtils.ts#L175-L195
[pw-api]: https://github.com/microsoft/playwright/blob/9620689a07e646d9f503cb6d9da0cd505fff17df/docs/src/api/class-locator.md
[pwmcp-readme]: https://github.com/microsoft/playwright-mcp/blob/8725bb0ab6791d126c60561ba9c78b2782fe7779/README.md
[pwmcp-1566]: https://github.com/microsoft/playwright-mcp/issues/1566

[bu-ax]: https://github.com/browser-use/browser-use/blob/68dd14f0b5203a086dac0f50acee6b3322e4bd7f/browser_use/ax.py
[bu-ax-state]: https://github.com/browser-use/browser-use/blob/68dd14f0b5203a086dac0f50acee6b3322e4bd7f/browser_use/ax.py#L488-L666
[bu-ax-visible]: https://github.com/browser-use/browser-use/blob/68dd14f0b5203a086dac0f50acee6b3322e4bd7f/browser_use/ax.py#L172-L195
[bu-ax-secret]: https://github.com/browser-use/browser-use/blob/68dd14f0b5203a086dac0f50acee6b3322e4bd7f/browser_use/ax.py#L852-L854
[bu-migrating]: https://github.com/browser-use/browser-use/blob/68dd14f0b5203a086dac0f50acee6b3322e4bd7f/MIGRATING.md
[bu0-ser]: https://github.com/browser-use/browser-use/blob/0.13.14/browser_use/dom/serializer/serializer.py#L989
[bu0-ser-pw]: https://github.com/browser-use/browser-use/blob/0.13.14/browser_use/dom/serializer/serializer.py#L1294-L1326
[bu0-views]: https://github.com/browser-use/browser-use/blob/0.13.14/browser_use/dom/views.py#L18
[bu0-prompts]: https://github.com/browser-use/browser-use/blob/0.13.14/browser_use/agent/prompts.py#L254-L280
[bu0-service]: https://github.com/browser-use/browser-use/blob/0.13.14/browser_use/dom/service.py#L253-L262

[cdt-fmt]: https://github.com/ChromeDevTools/chrome-devtools-mcp/blob/db3c3b2d1782632410a174621f7a3b146d3ce263/src/formatters/SnapshotFormatter.ts
[cdt-tool]: https://github.com/ChromeDevTools/chrome-devtools-mcp/blob/db3c3b2d1782632410a174621f7a3b146d3ce263/src/tools/snapshot.ts
[cdt-snap]: https://github.com/ChromeDevTools/chrome-devtools-mcp/blob/db3c3b2d1782632410a174621f7a3b146d3ce263/src/TextSnapshot.ts#L122-L124

[osw-paper]: https://arxiv.org/abs/2404.07972
[osw-linearize]: https://github.com/xlang-ai/OSWorld/blob/233f00fbb503ea1932f89f390f6b945037fac9cf/mm_agents/agent.py#L71-L117
[osw-trim]: https://github.com/xlang-ai/OSWorld/blob/233f00fbb503ea1932f89f390f6b945037fac9cf/mm_agents/agent.py#L228-L249
[osw-filter]: https://github.com/xlang-ai/OSWorld/blob/233f00fbb503ea1932f89f390f6b945037fac9cf/mm_agents/accessibility_tree_wrap/heuristic_retrieve.py#L59-L112
[osw-server-limits]: https://github.com/xlang-ai/OSWorld/blob/233f00fbb503ea1932f89f390f6b945037fac9cf/desktop_env/server/main.py#L413-L415
[osw-server-nodes]: https://github.com/xlang-ai/OSWorld/blob/233f00fbb503ea1932f89f390f6b945037fac9cf/desktop_env/server/main.py#L425-L580

[cua-tree-format]: https://github.com/trycua/cua/blob/accb8d101eca30c232014d9b3e8c5d2618ea1b85/libs/cua-driver/rust/crates/platform-macos/src/ax/tree.rs#L4-L15
[cua-tree-limits]: https://github.com/trycua/cua/blob/accb8d101eca30c232014d9b3e8c5d2618ea1b85/libs/cua-driver/rust/crates/platform-macos/src/ax/tree.rs#L27-L44
[cua-tree-line]: https://github.com/trycua/cua/blob/accb8d101eca30c232014d9b3e8c5d2618ea1b85/libs/cua-driver/rust/crates/platform-macos/src/ax/tree.rs#L1347-L1439
[cua-uia]: https://github.com/trycua/cua/blob/accb8d101eca30c232014d9b3e8c5d2618ea1b85/libs/cua-driver/rust/crates/platform-windows/src/uia/mod.rs#L955-L980
[cua-changelog]: https://github.com/trycua/cua/blob/accb8d101eca30c232014d9b3e8c5d2618ea1b85/libs/cua-driver/rust/CHANGELOG.md

[wm-views]: https://github.com/CursorTouch/Windows-MCP/blob/b4733e65edf49b401cb3dd507e6a8ef1daa4284d/src/windows_mcp/tree/views.py
[wm-budget]: https://github.com/CursorTouch/Windows-MCP/blob/b4733e65edf49b401cb3dd507e6a8ef1daa4284d/src/windows_mcp/tree/budget.py
[wm-service-pw]: https://github.com/CursorTouch/Windows-MCP/blob/b4733e65edf49b401cb3dd507e6a8ef1daa4284d/src/windows_mcp/tree/service.py#L715-L748
[wm-service-visible]: https://github.com/CursorTouch/Windows-MCP/blob/b4733e65edf49b401cb3dd507e6a8ef1daa4284d/src/windows_mcp/tree/service.py#L591-L592

[term-fmt]: https://github.com/mediar-ai/terminator/blob/73a381c0c1c33eda55f2c0ecb1d918bf5ec7561a/crates/terminator/src/tree_formatter.rs#L178-L319

[sp-license]: https://github.com/screenpipe/screenpipe/blob/a68c801a281f156a29db1c9643d5e12784d3a641/LICENSE.md
[sp-types]: https://github.com/screenpipe/screenpipe/blob/a68c801a281f156a29db1c9643d5e12784d3a641/crates/screenpipe-a11y/src/tree/mod.rs#L86-L435
[sp-defaults]: https://github.com/screenpipe/screenpipe/blob/a68c801a281f156a29db1c9643d5e12784d3a641/crates/screenpipe-a11y/src/tree/mod.rs#L752-L760
[sp-redact]: https://github.com/screenpipe/screenpipe/blob/a68c801a281f156a29db1c9643d5e12784d3a641/crates/screenpipe-a11y/src/tree/mod.rs#L560-L604
[sp-excluded]: https://github.com/screenpipe/screenpipe/blob/a68c801a281f156a29db1c9643d5e12784d3a641/crates/screenpipe-a11y/src/tree/macos.rs#L22-L30
[sp-skip]: https://github.com/screenpipe/screenpipe/blob/a68c801a281f156a29db1c9643d5e12784d3a641/crates/screenpipe-a11y/src/tree/macos.rs#L1361-L1377
[sp-append]: https://github.com/screenpipe/screenpipe/blob/a68c801a281f156a29db1c9643d5e12784d3a641/crates/screenpipe-a11y/src/tree/macos.rs#L2341-L2350
[sp-trunc]: https://github.com/screenpipe/screenpipe/blob/a68c801a281f156a29db1c9643d5e12784d3a641/crates/screenpipe-a11y/src/tree/macos.rs#L1015-L1023
[sp-windows]: https://github.com/screenpipe/screenpipe/blob/a68c801a281f156a29db1c9643d5e12784d3a641/crates/screenpipe-a11y/src/tree/windows.rs#L1076-L1094
[sp-linux]: https://github.com/screenpipe/screenpipe/blob/a68c801a281f156a29db1c9643d5e12784d3a641/crates/screenpipe-a11y/src/tree/linux.rs#L849-L866

[bg-obs]: https://github.com/ServiceNow/BrowserGym/blob/2706238abbbb9793cd55193b3417aae207979128/browsergym/core/src/browsergym/utils/obs.py#L284-L410
[webarena-paper]: https://arxiv.org/abs/2307.13854

[cr-mask]: https://github.com/chromium/chromium/blob/9788bfe2515a70a6c6c6a82d0f97f113930d3038/third_party/blink/renderer/modules/accessibility/ax_node_object.cc#L5185-L5229
[cr-setting]: https://github.com/chromium/chromium/blob/9788bfe2515a70a6c6c6a82d0f97f113930d3038/third_party/blink/renderer/modules/accessibility/ax_object.cc#L3748-L3753
[ms-edit]: https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-supporteditcontroltype
[ms-virtual]: https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-workingwithvirtualizeditems
[atspi-role]: https://docs.gtk.org/atspi2/enum.Role.html
[electron-a11y]: https://www.electronjs.org/docs/latest/tutorial/accessibility

[waa-paper]: https://arxiv.org/abs/2409.08264
[occam-paper]: https://arxiv.org/abs/2410.13825
[rmtm-paper]: https://arxiv.org/abs/2604.01535
[d2snap-paper]: https://arxiv.org/abs/2508.04412
[table-paper]: https://arxiv.org/abs/2305.13062
[openai-guide]: https://developers.openai.com/cookbook/examples/gpt4-1_prompting_guide
[anthropic-guide]: https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices
