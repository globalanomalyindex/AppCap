# How coding agents accept an image and text from outside

Research for [issue #2](https://github.com/globalanomalyindex/AppCap/issues/2).
Researched on 2026-12-21, and the claims that delivery depends on most were
checked against their sources again on 2026-12-22. The sources are each agent's
own documentation, source code and changelog. Every factual statement links to
the source it came from. Links into source code are pinned to the commit that
was read, so they keep pointing at the same lines.

## The question

By what means can a separate local program put an image and accompanying text
into a coding agent's input, unsent, so that the user can add a request?

AppCap needs the answer to decide how delivery works. Delivery, in this
project's vocabulary, is placing a capture into the agent's input without
sending it. A capture has three parts that travel together: the screenshot of
the target window, the window text, and the app context. The screenshot is an
image and the other two parts are text, which is why the question asks about an
image and text together.

## The answer in brief

1. **No agent documents one entry point that does the whole job.** No flag,
   link, socket or interface was found through which another program can place
   an image and text into the input of a session that is already open and leave
   both unsent.
2. **Ordinary text pasted from the clipboard into the focused input is the only
   path that reaches every agent.** It carries text only. For the ChatGPT
   desktop app the evidence is indirect (a release note about long pastes that
   does not name the desktop app).
3. **An image on the clipboard, followed by the agent's own paste key, is the
   way to show an image in the input, but it is not universal.** It is
   established for eight agents, only partly established for three (Devin
   Desktop, the Claude desktop app and the ChatGPT desktop app) and aider has
   no paste key. The key is not the same everywhere. Terminal agents read the
   clipboard themselves when they see `Ctrl+V` (or `Alt+V`), even on macOS.
   Desktop agents use the paste shortcut.
4. **One paste cannot be relied on to carry both the image and the text.**
   Codex CLI, opencode, aider and Cline take the image and ignore the text
   (Cline does the reverse when the text is a single URL). Gemini CLI's paste
   key takes both. For the others it is not documented.
5. **Four of the five terminal agents act on a pasted image file path**: Claude
   Code, Codex CLI and opencode attach the file, and Gemini CLI turns it into
   an `@` mention. For Codex CLI, opencode and Gemini CLI the source shows that
   the path has to be the whole paste. No desktop agent documents this.
6. **Links that pre-fill a prompt without sending it exist for six of the
   products**, but every one of them carries text only. Only the Claude Code
   VS Code link is documented to reach an earlier session. The others open a
   new one, except that Cursor's documentation does not say which.
7. **aider is the outlier.** It accepts an image only through a command that
   has to be typed and entered.

The rest of this document gives the evidence, agent by agent.

## Terms used in this document

- **Agent**: the coding tool that receives the capture.
- **Terminal agent**: an agent that runs inside a terminal emulator and draws
  its own text interface there. Claude Code, Codex CLI, Gemini CLI, opencode
  and aider are terminal agents.
- **Desktop agent**: an agent with its own graphical window, or one that lives
  inside a code editor's window.
- **Input**: the box where the user types a message to the agent before
  sending it. Agents call it the prompt box, the composer, the chat input or
  the message editor. This document always says "input".
- **Unsent**: present in the input, visible and editable, with nothing yet
  submitted to the model.
- **Paste**: the operating system's clipboard operation, and nothing more. In
  this document "paste" names one possible mechanism for delivery. It is never
  used as another word for delivery.
- **Image**: a picture in a general sense, such as a PNG file or picture data
  on the clipboard. "Screenshot" is reserved for the part of a capture.
- **Paste key**: the key combination that makes an agent read an image from
  the clipboard.
- **Bracketed paste**: a terminal feature. When a program in the terminal has
  switched it on, the terminal wraps pasted text in two marker sequences, so
  the program can tell pasted text from typed text and can insert line breaks
  instead of treating each one as the Enter key. A terminal can only paste
  text this way. It cannot transmit picture data.
- **Mention**: a short reference typed in the input, usually starting with `@`
  or `#`, that tells the agent to include a file.
- **Deep link**: a link with a custom scheme, such as `zed://`, that the
  operating system hands to an installed program.
- **MCP**: the Model Context Protocol, a standard through which an agent calls
  tools offered by other programs. A tool's result can contain an image.

## Product names on the research date

Several products named in the ticket have been renamed or moved. The names in
the ticket are kept in this document, with the current name beside them where
it differs.

- **Codex desktop app** is now documented as the **ChatGPT desktop app**. The
  old documentation addresses redirect to `learn.chatgpt.com`. The app keeps
  the `codex://` link scheme for compatibility ([ChatGPT desktop app
  commands][oai-commands]).
- **Cursor**'s documentation now calls the product **Grok Build**, and
  `cursor.com/docs` redirects to `docs.grok.com/build`. The `cursor://` link
  scheme is unchanged ([deeplinks][cursor-deeplinks]).
- **Windsurf** became **Devin Desktop** on 2 June 2026. It is the same editor
  under a new name, and its original agent, Cascade, is now labelled legacy
  ([Devin Desktop FAQ][devin-faq], [Cascade (Legacy)][devin-cascade]).
- **opencode** now lives at `anomalyco/opencode` and calls its current version
  OpenCode 2. A rewrite of its terminal interface in Rust exists in the
  repository but had not shipped, so the findings below describe the shipped
  TypeScript interface ([repository][opencode-repo]).
- **Cline**'s documentation announces that Cline is joining Replit and that
  the extension stays open source ([notice][cline-replit]).

## Table 1: what each agent's input accepts

"Not documented" means the agent's own documentation and, where it is open,
its source code were searched and neither states the behaviour. It does not
mean the behaviour is absent. Sources for every cell are in the section
[Findings for each agent](#findings-for-each-agent).

| Agent | Image from the clipboard, and the key | Pasted text, and whether one paste can carry both | Image or text file given as a path or mention |
| --- | --- | --- | --- |
| **Claude Code** (terminal) | Yes. `Ctrl+V`. `Cmd+V` in iTerm2. `Alt+V` on Windows and WSL. | Yes, through the terminal's own paste. `Ctrl+V` pastes text when the clipboard holds text and no image. One paste for both: not documented. | A pasted or dragged image path becomes an attachment. `@path` includes a file's content. |
| **Codex CLI** | Yes. `Ctrl+V`, `Alt+V` or `Ctrl+Alt+V`. Also `Shift+Insert` on Windows. A terminal paste that arrives empty also triggers it. | Yes, through the terminal's own paste. One paste for both: no. | A paste that is nothing but one image file path becomes an attachment. `@` inserts a path. `/mention` attaches a file. |
| **Gemini CLI** | Yes. `Ctrl+V`, `Cmd+V` or `Win+V`, or `Alt+V`. The image is saved to a temporary file and inserted as an `@path` mention. | Yes. One paste for both: yes with the paste key, which reads the image and the text from the clipboard in turn. | A paste that is nothing but existing file paths becomes `@path` mentions. `@path` includes a file's content. |
| **opencode** | Yes. `Ctrl+V`. | Yes. One paste for both: no, the image is preferred. | A paste that is nothing but paths to supported files becomes attachments. `@` searches files. |
| **aider** | Only through the `/paste` command, which has to be typed and entered. | Yes, multi-line text can be pasted. One paste for both: no. | `/add <file>`, entered as a command, or a file name on the command line at launch. |
| **Claude desktop app** | Documented for Claude in general. Not documented for the desktop app's Code tab, which documents the + button and drag and drop. | Yes, per the changelog. One paste for both: not documented. | `@` mention of files in the Code tab. |
| **ChatGPT desktop app** (was Codex desktop app) | Not documented for the desktop app, which documents holding Shift while dragging. Paste is documented for the web and the editor extension. | Not stated for the desktop app itself. A ChatGPT release note says pastes over 10,000 characters become attachments. One paste for both: not documented. | `@` inserts file paths. |
| **Cursor** (now Grok Build) | Yes. `Cmd+V` on macOS, `Ctrl+V` elsewhere. | Yes. One paste for both: not documented. | `@` mentions of files and folders. |
| **VS Code with Copilot** | Yes. The key is not named. | Yes. Pastes over 10,000 characters become an attachment. One paste for both: not established. | `#file` mentions. Add Context > Files accepts files from anywhere on disk. |
| **VS Code with Cline** | Yes, according to the source code. The documentation names only the + button and Shift-drag. | Yes. One paste for both: no. The text is discarded when the paste holds an image, unless the text is a single URL, which is inserted while the image is ignored. | `@/path` mentions. |
| **Windsurf** (now Devin Desktop) | Yes on the New Session page. Not documented for a session that is already open, or for legacy Cascade. | Yes, plain text can be pasted into the chat input. One paste for both: not documented. | `@` mentions. Files can be dragged in from the editor's file list. |
| **Zed** | Yes. The key is not named. | Yes. One paste for both: not documented. | `@` mention of a file, including an image file. |

## Table 2: entry points that need no keystrokes

These are the ways a separate program can reach an agent without pretending to
press keys. None of them lets a separate program place an image and text,
unsent, into a session that is already open.

| Agent | Entry point | What it carries | Where it lands | Sent or unsent |
| --- | --- | --- | --- | --- |
| Claude Code (terminal) | Link `claude-cli://open?q=…` | Text, at most 5,000 characters | A new terminal window with a new session | Unsent |
| Claude Code (VS Code extension) | Link `vscode://anthropic.claude-code/open?prompt=…&session=…` | Text | A new conversation, or a past session resumed by its identifier | Unsent |
| Claude desktop app | Link `claude://code/new?ssh_host=…&q=…` | Text | The page for starting a new session on a remote host | Unsent |
| Codex CLI | `codex -i <file> "<text>"` at launch | Image files and text | A new session | Sent |
| Codex CLI | `codex queue --thread <id> --message "<text>"` | Text | A session that already exists | Sent (queued as a message) |
| Codex CLI | The app server, over stdio or a Unix socket: `turn/start`, `thread/inject_items` | Text and images, including an image given as a local file path | A thread that already exists | Sent, or added to history without a user turn. Neither is the input. |
| ChatGPT desktop app | Link `codex://threads/new?prompt=…` | Text | A new chat | Unsent |
| Gemini CLI | `gemini -i "<text>"` at launch | Text | A new session | Sent |
| opencode | The local server's `tui.prompt.append` event | Text | The input of the running terminal interface that shows the same directory | Unsent |
| aider | `aider <image file>` and `--message` at launch | Image files and text | A new session | Files are added. A message given this way is sent. |
| Cursor | Link `cursor://anysphere.cursor-deeplink/prompt?text=…` | Text, in a link of at most 10,000 characters | "The chat". The documentation does not say whether that is a new chat. | Unsent |
| VS Code | Link `vscode://agents/new?prompt=…` | Text | The input of a new session. An existing draft is kept instead of replaced. | Unsent |
| VS Code | `code chat -a <file> "<text>"` | Files and text | A chat session | Sent |
| VS Code | Command `workbench.action.chat.open` with `isPartialQuery` and `attachFiles` | Text and files | The chat view | Unsent, but the command can only be run from inside VS Code |
| Zed | Link `zed://agent?prompt=…` | Text | A new thread in the agent panel | Unsent, and marked as needing review |
| Claude Code, Gemini CLI, Cursor | An MCP tool result | An image and text | The conversation, after the agent calls the tool | Not the input |

## The short list: paths that work for every agent

The ticket asks for the paths that work for every agent. Only the first of the
two entries below does. The second is listed because it is the closest thing to
a general path for an image.

1. **Text pasted from the clipboard into the focused input.** This reaches
   every agent, with the evidence for the ChatGPT desktop app being indirect.
   In a terminal agent the paste has to come from the terminal
   emulator's own paste command, so that it arrives as a bracketed paste. In a
   desktop agent it is the operating system's paste shortcut. Long pastes are
   folded into a placeholder or an attachment above a size that differs by
   agent, but the full text is still part of the message (see
   [Limits](#limits)). This path carries no image.

2. **An image on the clipboard, then the agent's paste key.** This is not
   available in aider and not fully established everywhere else. It is confirmed in documentation or source for
   Claude Code, Codex CLI, Gemini CLI, opencode, Cursor, VS Code with Copilot,
   VS Code with Cline and Zed. It is confirmed only in part for three: Devin
   Desktop (the New Session page only), the Claude desktop app (stated for
   Claude in general, not for the desktop app's Code tab) and the ChatGPT
   desktop app (stated for the web and the editor extension, not for the
   desktop app). The key differs:

   | Where the agent runs | Paste key for an image |
   | --- | --- |
   | Terminal agents on macOS and Linux | `Ctrl+V`. On macOS this is not the terminal's own `Cmd+V`, which pastes text only. |
   | Terminal agents on Windows | `Alt+V` for Claude Code. `Ctrl+V`, `Alt+V` or `Shift+Insert` for Codex CLI. `Ctrl+V` or `Alt+V` for Gemini CLI. `Ctrl+V` for opencode. |
   | Desktop agents | `Cmd+V` on macOS, `Ctrl+V` on Windows and Linux. Only Cursor's documentation names these keys. For the others this is the operating system's convention. |

There is no third entry. In particular:

- **No path carries the image and the text in one step for every agent.** A
  delivery built on the clipboard needs two steps, one for the screenshot and
  one for the text.
- **No path that avoids keystrokes works for every agent**, or even for most
  of them. Table 2 shows that each such entry point is text only, or opens a
  new session, or sends the message, or belongs to one agent alone.

Drag and drop is documented for Claude Code, Codex CLI ([prompting][oai-prompting]),
the Claude and ChatGPT desktop apps, Cursor, VS Code with Copilot, Cline, Devin
Desktop (from the editor's file list) and Zed. In a terminal it usually arrives
as a pasted path. A separate program would have to drive the mouse to use it, so
it is not counted here.

Two more paths are worth naming because they cover a useful group, even though
they do not cover every agent:

- **A file path pasted on its own.** Claude Code, Codex CLI and opencode turn
  a pasted image file path into an attached image, and Gemini CLI turns it into
  an `@` mention of the file. This uses the terminal's ordinary text paste, so it needs no
  image on the clipboard and no special key. It does not work in aider and is
  not documented for any desktop agent.
- **A file path written in the text of the message.** Any agent that can read
  files can open a screenshot file after the user sends the message. Reading
  an image file this way is documented for Claude Code ([tools
  reference][cc-tools]), present in Codex as a `view_image` tool
  ([source][codex-viewimage]), documented for Gemini CLI ([file system
  tools][gemini-fs]) and mentioned in Devin Desktop's changelog
  ([changelog][devin-changelog], v3.12.43). It was not verified for the other
  agents. The image is then not in the input. The agent fetches it later, if
  it chooses to and if it is allowed to read that location. This is the
  approach of one prior-art tool, which puts a text reference on the clipboard
  ([EYHN/appshots][prior-eyhn]).

## Findings for each agent

### Claude Code (terminal)

Read at version 2.1.353 ([changelog][cc-changelog]).

- **Image from the clipboard.** The key is `Ctrl+V`, or `Cmd+V` in iTerm2, or
  `Alt+V` on Windows and WSL. It inserts an `[Image #N]` marker at the cursor
  ([interactive mode][cc-interactive]). On Linux the agent needs the
  `wl-clipboard` or `xclip` package to read an image (changelog 2.1.332 and
  2.0.52). Over SSH a clipboard image cannot be read, and the agent tells the
  user to copy the file over and paste its path instead (changelog 2.1.314).
- **Text.** Text arrives through the terminal's paste. `Ctrl+V` also pastes
  text when the clipboard holds text and no image (changelog 2.1.181). A paste
  of more than 800 characters or three lines is marked, when sent, as text the
  user pasted from somewhere else rather than typed
  ([terminal configuration][cc-terminal]). What
  `Ctrl+V` does when the clipboard holds an image and text at once is not
  documented, and the source is closed.
- **Path or mention.** The documentation lists three ways to add an image:
  drag it into the window, paste it with the paste key, or give its path
  ([common workflows][cc-workflows]). The changelog confirms that an image
  path pasted or dragged into the input becomes an attachment (2.1.290,
  2.1.335). Version 2.1.311 stopped pasted text that merely mentions an image
  file from attaching the image and dropping the path, so the rule for a paste
  that is more than a bare path should be tested and not assumed. An `@path` mention includes a file's content
  ([common workflows][cc-workflows]).
- **Other entry points.**
  - The link `claude-cli://open?q=…` opens a new terminal window with the
    prompt filled in and not sent. It carries text only, shows a warning that
    the prompt came from an external link, and works on macOS, Linux and
    Windows once the user has sent one prompt in an interactive session, which
    is when the handler is registered ([deep links][cc-deeplinks]).
  - `claude "<text>"` starts a session and sends the text
    ([CLI reference][cc-cli]). No flag for an image was found on that page.
  - An MCP tool result may contain a PNG, JPEG, GIF or WebP image, which the
    model then sees ([MCP][cc-mcp]).
  - Channels, a research preview, let an MCP server push messages into a
    running session. They arrive as messages, not as unsent input, and need a
    plugin for this one agent ([channels][cc-channels]).

### Claude Code in VS Code

This is the same agent in an editor panel, so it is a desktop surface.

- An image can be pasted into the input, or attached with the + button. Files
  are referenced with `@` mentions ([VS Code guide][cc-vscode-guide]).
- The link `vscode://anthropic.claude-code/open?prompt=…` fills the input
  without sending. Its optional `session` parameter resumes a past session by
  its identifier, in the folder open in VS Code. This is the only link found
  in this research that can reach a chosen earlier session, and it carries
  text only ([VS Code settings][cc-vscode-settings]).
- The extension runs a local server on `127.0.0.1` for the terminal agent to
  connect to. It exposes editor diagnostics and code execution to the model.
  It offers nothing that writes to the input ([VS Code
  settings][cc-vscode-settings]).

### Claude desktop app

The app is closed source.

- **Image.** The page for the app's Code tab says files, images and PDFs are
  attached with the + button or by dragging them into the input. It does not
  mention the clipboard for the Code tab ([desktop][cc-desktop]). A support article about
  Claude in general says an image can be copied and pasted from the clipboard,
  without saying which apps that covers ([upload files][claude-upload]).
- **Text.** The changelog for version 2.1.349 fixes a fault with a request
  typed after a pasted email "in the desktop app and VS Code", so pasted text
  is accepted ([changelog][cc-changelog]).
- **Mention.** The Code tab supports `@` mentions of files
  ([desktop][cc-desktop]).
- **Other entry points.** The app handles `claude://` links. The one
  documented form that carries a prompt is `claude://code/new?ssh_host=…&q=…`,
  which opens the page for starting a session on a remote host and fills in
  the prompt without sending it ([SSH administration][cc-desktop-ssh]). A
  `claude://` link that fills the prompt of a local session was not found.
- **Platforms.** On Linux the app is in beta for Debian and Ubuntu
  ([desktop on Linux][cc-desktop-linux]).

### Codex CLI

Read at commit `37c4a20` of [openai/codex][codex-repo], whose latest release
was `rust-v0.179.0`.

- **Image from the clipboard.** The documentation says an image can be pasted
  into the input, without naming a key ([image inputs][oai-images]). The
  source names the keys: `Ctrl+V` and `Ctrl+Alt+V` are reserved for image
  paste ([keymap.rs][codex-keymap]), any `V` held with Control or Alt is
  accepted, and so is `Shift+Insert` on Windows ([clipboard.rs][codex-cwclip]).
  A bracketed paste that arrives empty, which is what a terminal sends when
  the clipboard holds only an image, also makes the agent read the image
  itself, but only when the agent runs directly on the local desktop and the
  terminal has focus ([app/clipboard.rs][codex-appclip]). The image is read with a clipboard
  library on macOS, Windows and Linux, with a fallback through PowerShell on
  WSL ([clipboard_paste.rs][codex-clippaste]).
- **Text.** Text arrives through the terminal's paste. If `Ctrl+V` finds no
  image, it falls back to pasting the clipboard's text, but only on Windows
  and on Linux when not over SSH or WSL, not on macOS. `Shift+Insert` on
  Windows falls back the same way, and `Alt+V` does not
  ([clipboard.rs][codex-cwclip]). When the paste key finds an image, the text
  is not used, so one paste does not carry both. For terminals without
  bracketed paste, the agent guesses that a fast burst of characters is a
  paste ([chat_composer.rs][codex-composer]).
- **Path or mention.** A paste of 2 to 1,000 characters that is, as a whole,
  the path of one existing image file becomes an attached image. File links
  starting with `file://`, quoted paths, shell-escaped paths and Windows paths
  are understood. A paste holding a path plus anything else is inserted as
  plain text ([paste_input.rs][codex-pasteinput],
  [clipboard_paste.rs][codex-clippaste]). `@` inserts a file path and
  `/mention` attaches a file. An image file can also be dragged into the
  terminal ([prompting][oai-prompting]).
- **Other entry points.**
  - `codex -i <file>` or `--image <file>` at launch, together with a prompt,
    which is sent ([image inputs][oai-images]).
  - `codex queue --thread <id> --message "<text>"` queues a text message for a
    session that already exists. It is text only and the message is sent
    ([command line options][oai-devcmds]).
  - The app server is a local socket interface. `turn/start` starts a turn
    with text and image items, including an image given as a local file path.
    `thread/inject_items` adds items to a thread's history without starting a
    turn. Neither writes to the input of the terminal interface, and no method
    that does was found in its documentation ([app server][oai-appserver]).

### ChatGPT desktop app (was the Codex desktop app)

The app is closed source.

- **Image.** For the desktop app and the editor extension, the documentation
  says to drag an image into the input while holding Shift. Pasting is stated
  for the web ([image inputs][oai-images]) and for the editor extension
  ([prompting][oai-prompting]), not for the desktop app.
- **Text.** A release note says pastes longer than 10,000 characters now
  become attachments "on every ChatGPT plan". It does not name the desktop app
  ([release notes, in the full documentation text][oai-full]). No page that was
  searched states outright that text can be pasted into the desktop app.
- **Other entry points.** `codex://threads/new?prompt=…` opens a new chat with
  the prompt in the input and does not send it. `codex://threads/<id>` opens
  an existing chat, and no prompt parameter is documented for that form
  ([commands][oai-commands]).
- **Appshots, the reference feature.** It is built into this app, works on
  macOS and Windows only, and by default delivers into a new chat, or into the
  chat used in the last 60 seconds. A setting can fix the destination to the
  current chat or a new one. The Codex CLI cannot create one ([Appshots][oai-appshots]).
  It is not an entry point for other programs.
- **Platforms.** The app runs on macOS, Windows and Linux. On Linux it uses
  XWayland in Wayland sessions ([Linux app][oai-linux]).

### Gemini CLI

Read at commit `84cf74b` of [google-gemini/gemini-cli][gemini-repo], whose
latest release was `v0.74.1`.

- **Image from the clipboard.** The paste action is bound to `Ctrl+V`,
  `Cmd+V` or `Win+V`, and `Alt+V` ([keyboard shortcuts][gemini-keys]). When
  the clipboard holds an image, the agent saves it to a temporary folder for
  the project and inserts an `@path` mention of that file at the cursor
  ([InputPrompt.tsx][gemini-inputprompt]). It checks the clipboard with
  `osascript` on macOS, PowerShell on Windows, and `wl-paste` or `xclip` on
  Linux, chosen by the session type ([clipboardUtils.ts][gemini-cliputils]).
- **Text.** The same paste action then reads the clipboard's text and inserts
  it as well. It does not stop after the image, so one press can deliver both
  when the clipboard holds both ([InputPrompt.tsx][gemini-inputprompt]). This
  comes from reading the source. The documentation does not promise it.
- **Path or mention.** A paste that consists only of existing file paths is
  rewritten into `@path` mentions. If any part of the paste is not a valid
  path, the whole paste stays plain text
  ([clipboardUtils.ts][gemini-cliputils], [text-buffer.ts][gemini-textbuffer]).
  An `@path` mention includes a file's content ([commands][gemini-commands]),
  and the file-reading tool supports images ([file system tools][gemini-fs]).
- **Other entry points.** `-i` or `--prompt-interactive` runs a prompt and
  stays in the session, so the prompt is sent ([CLI reference][gemini-cli]).
  No flag for an image was found there. An MCP tool result may contain an
  image ([MCP servers][gemini-mcp]).

### opencode

Read at commit `9aad99d` of [anomalyco/opencode][opencode-repo], whose latest
release was `v2.6.6`.

- **Image from the clipboard.** The `prompt.paste` action is bound to `Ctrl+V`
  ([keybinds][opencode-keybinds]). It asks the clipboard for a PNG image
  first and for plain text second, and uses whichever it gets
  ([clipboard.ts][opencode-clipboard], [prompt][opencode-prompt]). So an image
  wins over text, and one paste does not carry both. How the clipboard is read
  on each operating system is inside a library and was not verified. An empty
  bracketed paste also triggers the action, which the source says covers an
  image-only clipboard in Windows Terminal before version 1.25
  ([prompt][opencode-prompt]).
- **Text.** Pasted text is inserted. Text of three or more lines, or more
  than 150 characters, is folded into a placeholder
  ([prompt][opencode-prompt]).
- **Path or mention.** If the whole paste is one file path, or several paths
  that all point to supported files, the files are attached. At most 32 paths
  and 20 MiB in total are accepted
  ([local-attachment.ts][opencode-localattach]). `@` searches for files
  ([terminal interface][opencode-tui]).
- **Other entry points.** opencode runs a local server. An event named
  `tui.prompt.append` inserts text into the input of the running terminal
  interface without sending it ([tui-event.ts][opencode-tuievent],
  [prompt][opencode-prompt]). The documentation for version 1 gives the
  address as `POST /tui/append-prompt` and says editor plugins use it
  ([version 1 server][opencode-v1server]). The address in version 2 was not
  verified. It is text only.

### aider

Read at commit `5dc9490` of [Aider-AI/aider][aider-repo]. The repository's
last change was on 2026-05-22.

- **Image from the clipboard.** There is no paste key. The `/paste` command
  reads an image from the clipboard, saves it as a temporary file and adds
  that file to the chat ([images][aider-images], [commands.py][aider-cmds]).
  A command has to be typed and entered, so another program would have to
  press Enter in the agent. When an image is found, entering `/paste` sends
  nothing to the model. When no image is found, `/paste` takes the clipboard's
  text and that text is sent as the message ([commands.py][aider-cmds],
  [base_coder.py][aider-basecoder]). The clipboard is read with the Pillow
  library, which supports Windows, macOS and Linux and needs `wl-paste` or
  `xclip` on Linux ([Pillow][pillow-imagegrab]).
- **Text.** Multi-line text can be pasted into the input
  ([commands][aider-commands-doc]).
- **Path or mention.** `/add <file>` adds an image file, and so does naming
  the file on the command line at launch ([images][aider-images]). No handling
  of a pasted path was found in the source.

### Cursor (documented as Grok Build)

The editor is closed source.

- **Image from the clipboard.** `Cmd+V` or `Ctrl+V` pastes an image, and an
  image file can be dragged into the input ([prompting][cursor-prompting]).
- **Text.** Error messages, terminal output and logs can be pasted into the
  input ([finding and fixing bugs][cursor-bugs]).
- **Mention.** `@` mentions add files and folders
  ([prompting][cursor-prompting]).
- **Other entry points.**
  - The link `cursor://anysphere.cursor-deeplink/prompt?text=…` opens the app
    with the prompt filled in and never runs it by itself. A link may be at
    most 10,000 characters long. It is text only
    ([deeplinks][cursor-deeplinks]).
  - An MCP tool result may contain an image ([MCP][cursor-mcp]).
- **Platforms.** macOS, Windows and Linux ([install][cursor-install]).

### VS Code with GitHub Copilot

Read at commit `5752945` of [microsoft/vscode][vscode-repo] and commit
`98fd20e` of [microsoft/vscode-docs][vscode-docs-repo].

- **Image from the clipboard.** The documentation speaks of images "you paste
  or drop into chat" without naming a key ([chat context][vscode-context]).
  The source accepts PNG, JPEG, BMP, GIF and TIFF data from the clipboard
  ([chatPasteProviders.ts][vscode-paste]).
- **Text.** Text can be pasted, and a paste longer than 10,000 characters is
  added as an attachment. The threshold is the setting
  `chat.pasteAsAttachmentThreshold` ([chat context][vscode-context],
  [setting][vscode-threshold]). Whether text on the same clipboard is also
  inserted when an image is pasted was not established.
- **Path or mention.** `#file` mentions, and Add Context > Files, which
  accepts files from anywhere on disk ([chat context][vscode-context]).
- **Other entry points.**
  - The link `vscode://agents/new?prompt=…` prepares a new session with the
    prompt in the input and does not send it. If that input already holds a
    draft, the draft is kept and the link's text is dropped
    ([command line][vscode-cli]).
  - `code chat -a <file> "<text>"` starts a chat with files attached and asks
    the question, so it is sent ([command line][vscode-cli]).
  - The internal command `workbench.action.chat.open` accepts a query, a flag
    to fill it in without sending, a list of files to attach and a flag to
    attach a screenshot ([chatActions.ts][vscode-chatactions]). Commands can
    only be run from inside VS Code, by an extension or a key binding, and the
    project rules out an extension for each agent.
- **A built-in feature that overlaps with AppCap.** VS Code can attach a
  screenshot of another app's window to the chat input that last had focus,
  using a shortcut that works across the whole system. It is switched on by
  default in the Insiders build and off in the Stable build. It attaches the
  screenshot only, with no window text ([chat context][vscode-context]).

### VS Code with Cline

Read at commit `9989d14` of [cline/cline][cline-repo], whose latest release
was `v4.1.30`.

- **Image from the clipboard.** The documentation names the + button and
  dragging, with Shift held in VS Code ([working with files][cline-files]).
  The source also handles pasting: when the pasted data contains a PNG, JPEG
  or WebP image, the image is attached and the normal paste is cancelled, so
  any text in the same paste is discarded. The exception is text that is a
  single URL: it is checked first and inserted, and the image is ignored. This
  matters because app context can hold a URL. An image wider or taller than
  7,500 pixels is rejected ([ChatTextArea.tsx][cline-textarea]).
- **Text.** Pasted text is inserted when the paste holds no image
  ([ChatTextArea.tsx][cline-textarea]).
- **Mention.** `@/path` mentions add a file or a folder
  ([working with files][cline-files]).

### Windsurf (now Devin Desktop)

The editor is closed source. Read at version 3.17.27, dated 2026-12-20
([changelog][devin-changelog]).

- **Image from the clipboard.** The changelog for version 3.9.19 says
  clipboard images can be pasted into the New Session page. Nothing found
  states the same for a session that is already open, or for the legacy
  Cascade agent. Other entries show that images in a session are supported,
  for example conversion of image formats in version 3.16.11
  ([changelog][devin-changelog]).
- **Text.** On macOS, `Cmd+Shift+V` pastes plain text into the chat input,
  from version 3.15.14 ([changelog][devin-changelog]).
- **Mention.** `@` mentions exist ([Cascade (Legacy)][devin-cascade]), and a
  file dragged from the editor's file list is added to the input, from version
  3.12.43 ([changelog][devin-changelog]).
- **Other entry points.** No link scheme that fills the input was found. The
  full text of the documentation was searched for `windsurf://`, `devin://`
  and "deep link" ([full documentation text][devin-full]).

### Zed

Read at commit `424843e` of [zed-industries/zed][zed-repo], whose latest
release was `v1.33.0`.

- **Image from the clipboard.** The documentation says an image can be added
  by mentioning it with `@`, by dragging it from the file system into the
  input, or by copying and pasting it. It names no key
  ([agent panel][zed-agentpanel]).
- **Text.** Text can be pasted. Multi-line code copied from a Zed editor is
  turned into a mention of its file, and a separate action pastes raw text
  instead ([agent panel][zed-agentpanel]).
- **Other entry points.** The link `zed://agent?prompt=…` opens the agent
  panel and starts a new thread with the text as its initial content. The text
  is marked as needing review and is not submitted
  ([open_listener.rs][zed-openlistener], [agent_ui.rs][zed-agentui],
  [agent_panel.rs][zed-agentpanel-src]). This comes from the source. It was
  not found in the documentation pages that were read.
- **Other agents inside Zed.** Zed can host other agents, including Claude
  Code, Codex and opencode, in its own agent panel ([external
  agents][zed-external]). When a user runs an agent that way, the input is
  Zed's, and Zed's behaviour above applies instead of the terminal agent's.
- **Platforms.** macOS, Linux and Windows ([installation][zed-install]).

## Limits

### Image size and format

| Agent | Limit, as stated by the source |
| --- | --- |
| Claude Code | Pasted images are scaled down to 2,000 pixels (changelog 2.1.126). The file-reading tool accepts PNG, JPEG, GIF and WebP and refuses image files over 128 MB ([tools reference][cc-tools], changelog 2.1.302). |
| Claude desktop app | The general support article gives PNG, JPEG, GIF and WebP, at most 8000 × 8000 pixels, and 20 files in one chat ([upload files][claude-upload]). |
| Codex CLI | "Common image formats, including PNG and JPEG" ([image inputs][oai-images]). A pasted image may be at most 1 GiB ([clipboard_paste.rs][codex-clippaste]). |
| Gemini CLI | A clipboard image is saved as a file. The source lists the extensions `.png`, `.jpg`, `.jpeg`, `.webp`, `.heic` and `.heif` ([clipboardUtils.ts][gemini-cliputils]). |
| opencode | PNG, JPEG, GIF and WebP reach the model. An attachment may be at most 20 MiB. Images are resized to at most 2000 × 2000 pixels by default ([attachments][opencode-attachments]). |
| aider | Files ending in `.png`, `.jpg`, `.jpeg`, `.gif`, `.bmp`, `.tiff`, `.webp` or `.pdf` are treated as images ([utils.py][aider-utils]). |
| VS Code with Copilot | PNG, JPEG, BMP, GIF and TIFF from the clipboard ([chatPasteProviders.ts][vscode-paste]). |
| VS Code with Cline | PNG, JPEG and WebP from the clipboard, at most 7,500 pixels on either side ([ChatTextArea.tsx][cline-textarea]). |
| Devin Desktop | GIF, WebP and damaged JPEG images are converted for models that do not accept them ([changelog][devin-changelog], v3.16.11). |
| Cursor, Zed, ChatGPT desktop app | No size or format limit was found in the pages read. |

PNG and JPEG are on every stated list.

### Text length

A long paste is folded into a short placeholder or an attachment. In every
case below the source says the full text is still sent with the message.

| Agent | A paste is folded when it exceeds |
| --- | --- |
| Claude Code | more than 800 characters or three lines ([terminal configuration][cc-terminal]) |
| Codex CLI | 1,000 characters ([chat_composer.rs][codex-composer]) |
| Gemini CLI | 500 characters or five lines ([text-buffer.ts][gemini-textbuffer]) |
| opencode | 150 characters, or three lines or more ([prompt][opencode-prompt]) |
| VS Code with Copilot | 10,000 characters ([setting][vscode-threshold]) |
| ChatGPT (the release note does not name the desktop app) | 10,000 characters ([release notes][oai-full]) |

Other length limits found:

- Claude Code's documentation advises writing very large inputs to a file and
  asking the agent to read it, and warns that the terminal built into VS Code
  can drop characters from very large pastes
  ([terminal configuration][cc-terminal]).
- Claude Code's `@path` mention includes a file's content up to 25,000 tokens
  by default and leaves out a text file larger than 256 KB
  ([common workflows][cc-workflows]).
- The Claude Code VS Code extension attaches pasted text up to about 150 KB
  (changelog 2.1.341).
- A link can carry 5,000 characters of prompt for Claude Code
  ([deep links][cc-deeplinks]) and 10,000 characters of link for Cursor
  ([deeplinks][cursor-deeplinks]).

No agent's limit on pasted text is stated as a hard maximum, except the ones
above. Window text that includes off-screen text can be long, so it will be
folded in most agents.

### Bracketed paste in terminals

- Text reaches a terminal agent as a stream of characters. Without bracketed
  paste, a line break inside that stream is the Enter key, which sends the
  message. That would break the rule that AppCap never sends.
- The agents defend against this, which shows the risk is real. Codex CLI
  treats a fast burst of characters as a paste when the terminal gives no
  markers ([chat_composer.rs][codex-composer]). Claude Code fixed a fault in
  which multi-line pastes were submitted line by line after the terminal's
  bracketed paste mode had been reset (changelog 2.1.282), and another in
  which long pastes lost text in terminals without bracketed paste (changelog
  2.1.299), and another in which a slow connection split a multi-line paste
  into separately sent lines (changelog 2.1.339).
- A bracketed paste carries text only. This is why terminal agents read an
  image from the clipboard themselves when they see their paste key, and why
  on macOS the image key is `Ctrl+V` and not the terminal's `Cmd+V`
  ([interactive mode][cc-interactive]).
- Reading the clipboard only works when the agent runs on the same desktop as
  the clipboard. Claude Code says a clipboard image cannot be read over SSH
  (changelog 2.1.314). Codex CLI reads an image on an empty paste only in a
  local session ([app/clipboard.rs][codex-appclip]).
- On Linux the clipboard tools `wl-paste` or `xclip` have to be installed for
  Claude Code (changelog 2.1.332), Gemini CLI
  ([clipboardUtils.ts][gemini-cliputils]) and aider
  ([Pillow][pillow-imagegrab]).

## What this means for delivery

These are observations for the delivery decision. They are not decisions.

- **The standing constraint "one general delivery path serves all agents,
  terminal and desktop" cannot be met by any documented mechanism that puts
  the screenshot itself and the text into the input in one step.** The closest
  fit is one mechanism, clipboard plus a paste key, with a small table that
  says which key each kind of agent needs. Even that excludes aider and is
  unconfirmed for three desktop agents. A text reference to files (below) is a
  single path, but it does not show the screenshot in every agent.
- **The two agents to be tested before any release, Claude Code and Codex
  CLI, are well served.** Both accept a clipboard image on `Ctrl+V` on macOS
  and Linux, both accept text through the terminal's paste, and both turn a
  pasted image path into an attachment. On Windows their image keys differ:
  `Alt+V` for Claude Code, and `Ctrl+V`, `Alt+V` or `Shift+Insert` for Codex
  CLI. `Alt+V` is accepted by both.
- **The capture cannot arrive as one unit in one step.** The screenshot and
  the text need two steps, or the text has to stand in for the screenshot by
  naming a file.
- **Writing the capture to files and delivering a short text that names them
  is the only approach that uses nothing but the one universal path.** Its
  cost is that the screenshot is then not visible in the input, and that the
  agent has to be able, and allowed, to open the files. In Claude Code, Codex
  CLI and opencode a pasted image path becomes a real attachment, which removes
  that cost. That takes a paste of the path alone, so the other two parts need
  a separate step. Gemini CLI turns the path into a mention instead. aider does
  neither.
- **No link is documented to reach the session the user was last in.** The
  Claude Code VS Code link can resume a session only if its identifier is
  known, and Cursor does not say where its link lands. Delivery is meant to
  reach the agent the user most recently had in focus, so links do not fit.
- **Each clipboard step overwrites what the user had on the clipboard.** This
  follows from how the clipboard works and was not researched further.

## What could not be verified

- **Claude Code:** what `Ctrl+V` does when the clipboard holds an image and
  text at once, and the exact rule for a paste that mixes an image path with
  other words. The source is closed.
- **Claude desktop app:** whether an image can be pasted into the Code tab,
  whether pasted text is folded, and whether a `claude://` link can fill the
  prompt of a local session.
- **ChatGPT desktop app:** whether an image can be pasted into the desktop
  app's input, and its image limits.
- **Devin Desktop:** whether an image can be pasted into a session that is
  already open, and anything about image input in legacy Cascade.
- **Cursor:** how pasted text is handled, any image limit, and whether its
  link lands in a new chat or the open one.
- **VS Code with Copilot:** the paste key by name, and whether text is also
  inserted when an image is pasted.
- **Zed:** the paste key by name, image limits, and whether its link is
  documented anywhere.
- **opencode:** how the clipboard is read on each operating system, and the
  address of the append-to-input call in version 2.
- **Codex CLI:** whether an MCP tool result containing an image reaches the
  model. The MCP page that was read does not say.
- **Gemini CLI:** that an `@` mention of an image file delivers the picture
  itself to the model. The clipboard handler relies on it, and the
  file-reading tool supports images, but no page states it for mentions.
- **Terminal emulators:** which key or interface makes each terminal emulator
  paste as a bracketed paste. This research covered the agents, not the
  terminals they run in.
- **Reading an image file named in a message** was verified only for Claude
  Code, Codex, Gemini CLI and Devin Desktop.
- **Desktop agents' paste keys:** only Cursor's documentation names them.
- **MCP tool results with images** were verified only for Claude Code, Gemini
  CLI and Cursor.
- **Editor-extension APIs, local sockets and command-line flags** that reach
  the input were checked only where Table 2 lists one. For the other agents
  their absence was not established.
- Nothing here was tested by running the agents. Every finding comes from
  reading documentation and source code.

## Questions this research raised

1. Does a delivery that places only text in the input, naming a screenshot
   file and a window text file, satisfy the requirement that a capture is
   delivered as one unit, given that only some terminal agents turn a pasted
   image path into an attachment and no desktop agent is documented to?
2. For each terminal emulator AppCap will support on macOS, Windows and Linux,
   which key or interface pastes clipboard text as a bracketed paste, and can
   AppCap tell beforehand that bracketed paste is switched on, so that it
   never sends a message by accident?
3. How does AppCap learn which agent is running inside the terminal or editor
   window the user last had in focus, so that it can choose the right paste
   key?
4. Is aider in scope for the first release, given that it can receive an image
   only through a command that has to be entered?
5. Does VS Code's built-in feature for attaching a screenshot of another app's
   window change what AppCap should offer to VS Code users?
6. In a two-step clipboard delivery, how does AppCap know that the agent has
   finished reading the image before the clipboard is replaced with the text,
   and when is it safe to restore what the user had on the clipboard?
7. If delivery names files, where do they have to be so that each agent may
   read them without a permission prompt or a sandbox refusal, and when are
   they deleted?

## Sources and versions

Source code was read at these commits on 2026-12-21:

| Project | Commit | Latest release |
| --- | --- | --- |
| [openai/codex][codex-repo] | `37c4a209808a03963c1d4384cd1c64c4d2bac26f` | `rust-v0.179.0` |
| [google-gemini/gemini-cli][gemini-repo] | `84cf74b131c2fce9c57d6f7aa7fff2602149b146` | `v0.74.1` |
| [anomalyco/opencode][opencode-repo] | `9aad99d661fe277a10425a513259f84fa6f17d02` | `v2.6.6` |
| [Aider-AI/aider][aider-repo] | `5dc9490bb35f9729ef2c95d00a19ccd30c26339c` | tag `v0.86.3.dev` |
| [cline/cline][cline-repo] | `9989d14323e87ca176c90916100e9437751b9129` | `v4.1.30` |
| [zed-industries/zed][zed-repo] | `424843ec7fd80495be12ed3d7daaa4f4dbc4dacf` | `v1.33.0` |
| [microsoft/vscode][vscode-repo] | `5752945b2d8eb4caadb1b01aa3dfd02858643701` | not recorded |
| [microsoft/vscode-docs][vscode-docs-repo] | `98fd20ed40dfda56a143a4f10fa7f244e70ad07a` | not applicable |

Claude Code was read at version 2.1.353 and Devin Desktop at version 3.17.27.
The Claude desktop app, the ChatGPT desktop app, Cursor and Devin Desktop are
closed source, so only their documentation and changelogs could be read.

Prior art read: [EYHN/appshots][prior-eyhn], for macOS, copies a text
reference to the clipboard. [brianmulder/windows-appshots][prior-win], for
Windows, writes a bundle of files and offers it to the agent through MCP
tools.

[cc-changelog]: https://github.com/anthropics/claude-code/blob/main/CHANGELOG.md
[cc-interactive]: https://code.claude.com/docs/en/interactive-mode
[cc-workflows]: https://code.claude.com/docs/en/common-workflows
[cc-terminal]: https://code.claude.com/docs/en/terminal-config
[cc-tools]: https://code.claude.com/docs/en/tools-reference
[cc-cli]: https://code.claude.com/docs/en/cli-reference
[cc-deeplinks]: https://code.claude.com/docs/en/deep-links
[cc-mcp]: https://code.claude.com/docs/en/mcp
[cc-channels]: https://code.claude.com/docs/en/channels
[cc-vscode-guide]: https://code.claude.com/docs/en/vs-code-guide
[cc-vscode-settings]: https://code.claude.com/docs/en/vs-code-settings
[cc-desktop]: https://code.claude.com/docs/en/desktop
[cc-desktop-linux]: https://code.claude.com/docs/en/desktop-linux
[cc-desktop-ssh]: https://code.claude.com/docs/en/desktop-ssh-admin
[claude-upload]: https://support.claude.com/en/articles/8241126-upload-files-to-claude
[codex-repo]: https://github.com/openai/codex
[codex-keymap]: https://github.com/openai/codex/blob/37c4a209808a03963c1d4384cd1c64c4d2bac26f/codex-rs/tui/src/keymap.rs#L3247-L3248
[codex-cwclip]: https://github.com/openai/codex/blob/37c4a209808a03963c1d4384cd1c64c4d2bac26f/codex-rs/tui/src/chatwidget/clipboard.rs#L112-L157
[codex-appclip]: https://github.com/openai/codex/blob/37c4a209808a03963c1d4384cd1c64c4d2bac26f/codex-rs/tui/src/app/clipboard.rs#L26-L78
[codex-clippaste]: https://github.com/openai/codex/blob/37c4a209808a03963c1d4384cd1c64c4d2bac26f/codex-rs/tui/src/clipboard_paste.rs#L19
[codex-composer]: https://github.com/openai/codex/blob/37c4a209808a03963c1d4384cd1c64c4d2bac26f/codex-rs/tui/src/bottom_pane/chat_composer.rs#L520
[codex-pasteinput]: https://github.com/openai/codex/blob/37c4a209808a03963c1d4384cd1c64c4d2bac26f/codex-rs/tui/src/bottom_pane/chat_composer/paste_input.rs#L322-L360
[codex-viewimage]: https://github.com/openai/codex/blob/37c4a209808a03963c1d4384cd1c64c4d2bac26f/codex-rs/core/src/tools/handlers/view_image_spec.rs
[oai-images]: https://learn.chatgpt.com/docs/image-inputs
[oai-prompting]: https://learn.chatgpt.com/docs/prompting
[oai-devcmds]: https://learn.chatgpt.com/docs/developer-commands?surface=cli
[oai-appserver]: https://learn.chatgpt.com/docs/app-server
[oai-commands]: https://learn.chatgpt.com/docs/reference/commands
[oai-appshots]: https://learn.chatgpt.com/docs/appshots
[oai-linux]: https://learn.chatgpt.com/docs/linux/linux-app
[oai-full]: https://learn.chatgpt.com/docs/llms-full.txt
[gemini-repo]: https://github.com/google-gemini/gemini-cli
[gemini-keys]: https://github.com/google-gemini/gemini-cli/blob/84cf74b131c2fce9c57d6f7aa7fff2602149b146/docs/reference/keyboard-shortcuts.md
[gemini-inputprompt]: https://github.com/google-gemini/gemini-cli/blob/84cf74b131c2fce9c57d6f7aa7fff2602149b146/packages/cli/src/ui/components/InputPrompt.tsx#L535-L590
[gemini-cliputils]: https://github.com/google-gemini/gemini-cli/blob/84cf74b131c2fce9c57d6f7aa7fff2602149b146/packages/cli/src/ui/utils/clipboardUtils.ts#L22
[gemini-textbuffer]: https://github.com/google-gemini/gemini-cli/blob/84cf74b131c2fce9c57d6f7aa7fff2602149b146/packages/cli/src/ui/components/shared/text-buffer.ts#L37-L38
[gemini-commands]: https://github.com/google-gemini/gemini-cli/blob/84cf74b131c2fce9c57d6f7aa7fff2602149b146/docs/reference/commands.md
[gemini-fs]: https://github.com/google-gemini/gemini-cli/blob/84cf74b131c2fce9c57d6f7aa7fff2602149b146/docs/tools/file-system.md
[gemini-cli]: https://github.com/google-gemini/gemini-cli/blob/84cf74b131c2fce9c57d6f7aa7fff2602149b146/docs/cli/cli-reference.md
[gemini-mcp]: https://github.com/google-gemini/gemini-cli/blob/84cf74b131c2fce9c57d6f7aa7fff2602149b146/docs/tools/mcp-server.md
[opencode-repo]: https://github.com/anomalyco/opencode
[opencode-keybinds]: https://github.com/anomalyco/opencode/blob/9aad99d661fe277a10425a513259f84fa6f17d02/services/site/src/docs/content/cli/keybinds.mdx
[opencode-tui]: https://github.com/anomalyco/opencode/blob/9aad99d661fe277a10425a513259f84fa6f17d02/services/site/src/docs/content/cli/tui.mdx
[opencode-attachments]: https://github.com/anomalyco/opencode/blob/9aad99d661fe277a10425a513259f84fa6f17d02/services/site/src/docs/content/attachments.mdx
[opencode-clipboard]: https://github.com/anomalyco/opencode/blob/9aad99d661fe277a10425a513259f84fa6f17d02/packages/tui/src/clipboard.ts#L26
[opencode-prompt]: https://github.com/anomalyco/opencode/blob/9aad99d661fe277a10425a513259f84fa6f17d02/packages/tui/src/component/prompt/index.tsx#L1631-L1660
[opencode-localattach]: https://github.com/anomalyco/opencode/blob/9aad99d661fe277a10425a513259f84fa6f17d02/packages/tui/src/component/prompt/local-attachment.ts#L7-L31
[opencode-tuievent]: https://github.com/anomalyco/opencode/blob/9aad99d661fe277a10425a513259f84fa6f17d02/packages/schema/src/tui-event.ts#L11
[opencode-v1server]: https://github.com/anomalyco/opencode/blob/9aad99d661fe277a10425a513259f84fa6f17d02/services/site/src/docs/v1/content/server.mdx
[aider-repo]: https://github.com/Aider-AI/aider
[aider-images]: https://aider.chat/docs/usage/images-urls.html
[aider-commands-doc]: https://aider.chat/docs/usage/commands.html
[aider-cmds]: https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/commands.py#L1278-L1326
[aider-basecoder]: https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/coders/base_coder.py#L912-L934
[aider-utils]: https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/utils.py#L13
[pillow-imagegrab]: https://pillow.readthedocs.io/en/stable/reference/ImageGrab.html
[cursor-prompting]: https://docs.grok.com/build/agents-window/agent/prompting
[cursor-bugs]: https://docs.grok.com/build/agents-window/learn/finding-fixing-bugs
[cursor-deeplinks]: https://docs.grok.com/build/agents-window/reference/deeplinks
[cursor-mcp]: https://docs.grok.com/build/agents-window/mcp
[cursor-install]: https://docs.grok.com/build/agents-window/help/getting-started/install
[vscode-repo]: https://github.com/microsoft/vscode
[vscode-docs-repo]: https://github.com/microsoft/vscode-docs
[vscode-context]: https://github.com/microsoft/vscode-docs/blob/98fd20ed40dfda56a143a4f10fa7f244e70ad07a/docs/chat/copilot-chat-context.md
[vscode-cli]: https://github.com/microsoft/vscode-docs/blob/98fd20ed40dfda56a143a4f10fa7f244e70ad07a/docs/configure/command-line.md
[vscode-paste]: https://github.com/microsoft/vscode/blob/5752945b2d8eb4caadb1b01aa3dfd02858643701/src/vs/workbench/contrib/chat/browser/widget/input/editor/chatPasteProviders.ts#L61-L94
[vscode-threshold]: https://github.com/microsoft/vscode/blob/5752945b2d8eb4caadb1b01aa3dfd02858643701/src/vs/workbench/contrib/chat/browser/chat.shared.contribution.ts#L1068-L1073
[vscode-chatactions]: https://github.com/microsoft/vscode/blob/5752945b2d8eb4caadb1b01aa3dfd02858643701/src/vs/workbench/contrib/chat/browser/actions/chatActions.ts#L224-L248
[cline-repo]: https://github.com/cline/cline
[cline-files]: https://docs.cline.bot/core-workflows/working-with-files
[cline-replit]: https://docs.cline.bot/joining-replit
[cline-textarea]: https://github.com/cline/cline/blob/9989d14323e87ca176c90916100e9437751b9129/apps/vscode/webview-ui/src/components/chat/ChatTextArea.tsx#L866-L900
[devin-faq]: https://docs.devin.ai/desktop/devin-desktop-faq
[devin-cascade]: https://docs.devin.ai/desktop/cascade
[devin-changelog]: https://docs.devin.ai/desktop/changelog
[devin-full]: https://docs.devin.ai/llms-full.txt
[zed-repo]: https://github.com/zed-industries/zed
[zed-agentpanel]: https://github.com/zed-industries/zed/blob/424843ec7fd80495be12ed3d7daaa4f4dbc4dacf/docs/src/ai/agent-panel.md
[zed-external]: https://github.com/zed-industries/zed/blob/424843ec7fd80495be12ed3d7daaa4f4dbc4dacf/docs/src/ai/external-agents.md
[zed-install]: https://github.com/zed-industries/zed/blob/424843ec7fd80495be12ed3d7daaa4f4dbc4dacf/docs/src/installation.md
[zed-openlistener]: https://github.com/zed-industries/zed/blob/424843ec7fd80495be12ed3d7daaa4f4dbc4dacf/crates/zed/src/zed/open_listener.rs#L177-L241
[zed-agentui]: https://github.com/zed-industries/zed/blob/424843ec7fd80495be12ed3d7daaa4f4dbc4dacf/crates/agent_ui/src/agent_ui.rs#L577-L601
[zed-agentpanel-src]: https://github.com/zed-industries/zed/blob/424843ec7fd80495be12ed3d7daaa4f4dbc4dacf/crates/agent_ui/src/agent_panel.rs#L4544-L4561
[prior-eyhn]: https://github.com/EYHN/appshots
[prior-win]: https://github.com/brianmulder/windows-appshots
