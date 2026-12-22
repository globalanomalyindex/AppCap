# How much off-screen text can AppCap get from a terminal?

Research for [issue #31](https://github.com/globalanomalyindex/AppCap/issues/31). Checked on 2026-12-22 by reading documentation and source code. No program was run and no terminal was inspected or experimented on, so everything here says what the sources say and not what was observed.

It builds on the [Linux](https://github.com/globalanomalyindex/AppCap/blob/research/linux-capabilities/docs/research/linux-capabilities.md), [macOS](https://github.com/globalanomalyindex/AppCap/blob/research/macos-capabilities/docs/research/macos-capabilities.md) and [Windows](https://github.com/globalanomalyindex/AppCap/blob/research/windows-capabilities/docs/research/windows-capabilities.md) capability research and on the [terminal paste research](https://github.com/globalanomalyindex/AppCap/blob/research/terminal-paste-safety/docs/research/terminal-paste-safety.md). Here the terminal is the **target window**, for example one showing a long build log.

## Terms

- **Capture**, **target window**, **window text** and **off-screen text** have the meanings in `GLOSSARY.md`.
- **Screen**: the rows the terminal is showing now. **Scrollback**: the older rows the user can scroll up to. **View**: the screenful the user is looking at, which is part of the scrollback if they have scrolled up.
- **Alternate screen**: a second screen, without scrollback, that full-screen programs such as editors and pagers switch to ([xterm control sequences](https://invisible-island.net/xterm/ctlseqs/ctlseqs.html)).
- **Accessibility interface**: the system service that screen readers use. It is AX on macOS, UI Automation (UIA) on Windows and AT-SPI on Linux.
- **Route**: a local way to read a terminal's text other than accessibility, such as AppleScript, D-Bus, a command-line tool that talks to the terminal, or a system call.
- **Read-only**: reading it does not type, click, scroll, change the selection or touch the clipboard.
- **tmux**: a program that runs inside a terminal, divides it into panes and keeps each pane's scrollback itself.

## Short answer

It ranges from the whole scrollback to nothing, and no single method covers all terminals.

- **The whole scrollback through accessibility alone:** Ghostty on macOS, Windows Terminal and the classic Windows console. A third-party report says Apple Terminal too.
- **The last 1,000 lines by default:** iTerm2 through accessibility. Its AppleScript returns everything.
- **The view only:** terminals built on VTE (such as GNOME Terminal), and the VS Code terminal, which needs screen reader mode even for that.
- **The wrong text:** Konsole's source indicates that its accessibility text is the **oldest** screenful of the scrollback, not what is on screen. This needs a test, because earlier research recorded it as the visible screen.
- **Nothing, or one line, through accessibility, but everything through the terminal's own command line:** WezTerm (no setup) and kitty (the user must change its configuration).
- **Nothing:** Alacritty, and Ghostty on Linux. No route was found for either.
- **Inside tmux:** `tmux capture-pane` returns the pane's whole history with no setup, whatever the outer terminal is. The outer terminal does not hold that history.

Every route that returns text here is read-only as used. Some routes need a permission that also lets the holder type into the terminal.

## Table

"Says what is in view" means AppCap can learn which part of the returned text the user is looking at.

| Terminal | Accessibility returns | Says what is in view | Other route to scrollback | What the user must enable or permit for the route | Route is read-only |
| --- | --- | --- | --- | --- | --- |
| Apple Terminal (macOS) | Whole scrollback (third-party report only) | Yes (same report) | AppleScript `history` | macOS Automation permission, which also allows running commands | Yes, reading `history` |
| iTerm2 (macOS) | Last 1,000 lines, adjustable | **No**: claims all of it is in view | AppleScript `contents`; Python API | Automation permission; the Python API is also off by default | Yes, reading; the permission also allows typing |
| Ghostty (macOS) | Whole scrollback | **No**: claims all of it is in view | None that returns text without side effects | Not applicable | Not applicable |
| Ghostty (Linux) | No terminal text found | Not applicable | None found | Not applicable | Not applicable |
| WezTerm (macOS, Windows, Linux) | No terminal text found | Not applicable | `wezterm cli get-text` | Nothing | Yes |
| kitty (macOS, Linux) | macOS: only the cursor's line. Linux: none found | No | `kitten @ get-text --extent=all` | Remote control and a socket, both off by default; restart | Yes; can be limited to reading |
| Alacritty (all three) | No terminal text found | Not applicable | None found (Windows: the screen only, through the console API) | Nothing | Yes |
| Windows Terminal | Whole scrollback | Yes | None found | Not applicable | Not applicable |
| Windows console host | Whole screen buffer | Yes | Console API (`ReadConsoleOutput`) | Nothing at the same privilege level | Yes, but AppCap joins the console |
| GNOME Terminal and other VTE (Linux) | View only | The text is the view | None found | Not applicable | Not applicable |
| Konsole (Linux) | **Oldest screenful** of the scrollback (source reading) | No | D-Bus, **view only** | Nothing | Yes |
| VS Code terminal (all three) | View only, and only in screen reader mode; otherwise nothing | Yes, with line number and total | None found outside an extension | Not applicable | Not applicable |
| tmux inside any of these | The outer terminal shows tmux's screen, not pane history | Not from the outer terminal | `tmux capture-pane -p -S -` | Nothing, for the same user | Yes |

## Terminal by terminal

### Apple Terminal

Terminal is closed source and no Apple document describing its accessibility text was found.

- **Accessibility.** A user's Accessibility API dump, posted in a [Ghostty issue](https://github.com/ghostty-org/ghostty/issues/9932) as a comparison, shows Terminal's text area returning 3,050,007 characters in `AXValue`, with `AXVisibleCharacterRange` covering only the 12,387 characters in view. That is one third-party measurement from December 2025. iTerm2's source adds that Terminal exposes a text area without a document address or a settable value ([`PTYTextView.m`](https://github.com/gnachman/iTerm2/blob/156c65f7cf6bbf9cda886673313d3c14214c5777/sources/TerminalView/PTYTextView.m)).
- **AppleScript.** Terminal's scripting dictionary gives each tab a read-only `history` property, described as the contents of the entire scrolling buffer, and a read-only `contents` property, described as what is currently visible. The dictionary ships inside the app at `Terminal.app/Contents/Resources/Terminal.sdef` (read from Terminal 2.15; no web copy was found). It also gives each tab a `tty` and a `selected` flag.
- **Permission.** macOS asks the user before one app may control another, under Privacy & Security, Automation ([Apple](https://support.apple.com/guide/mac-help/mchl07817563/mac)). The same dictionary offers `do script`, which runs a command, so the permission is wider than reading.

### iTerm2

- **Accessibility.** The text area returns only the last N lines of the session, counting scrollback and screen. N is the advanced setting `numberOfLinesForAccessibility`, [1,000 by default](https://github.com/gnachman/iTerm2/blob/156c65f7cf6bbf9cda886673313d3c14214c5777/sources/Settings/iTermAdvancedSettingsModel.m), and the user can raise it ([`PTYTextView.m`](https://github.com/gnachman/iTerm2/blob/156c65f7cf6bbf9cda886673313d3c14214c5777/sources/TerminalView/PTYTextView.m), `accessibilityHelperNumberOfLines`).
- **View.** `AXVisibleCharacterRange` returns the whole exposed text, not the view ([`iTermTextViewAccessibilityHelper.m`](https://github.com/gnachman/iTerm2/blob/156c65f7cf6bbf9cda886673313d3c14214c5777/sources/Accessibility/iTermTextViewAccessibilityHelper.m), `visibleCharacterRange`).
- **AppleScript.** A session's `contents` and `text` properties are described as "the currently visible contents" in the [dictionary](https://github.com/gnachman/iTerm2/blob/156c65f7cf6bbf9cda886673313d3c14214c5777/iTerm2.sdef), but the code behind them returns every line from the first scrollback line to the bottom of the screen ([`PTYSession+Scripting.m`](https://github.com/gnachman/iTerm2/blob/156c65f7cf6bbf9cda886673313d3c14214c5777/sources/Applescript/PTYSession+Scripting.m), [`PTYTextView.m`](https://github.com/gnachman/iTerm2/blob/156c65f7cf6bbf9cda886673313d3c14214c5777/sources/TerminalView/PTYTextView.m), `contentWithAttributes`). The description and the code disagree, so this needs a test.
- **Python API.** It reads any line range and reports the first line in view (`first_visible_line_number`) and how many lines have been lost ([`session.py`](https://github.com/gnachman/iTerm2/blob/156c65f7cf6bbf9cda886673313d3c14214c5777/api/library/python/iterm2/iterm2/session.py)). It is off by default, and an outside program must get a cookie through AppleScript, which again needs Automation permission ([authentication](https://iterm2.com/python-api-auth.html)). It is a general control interface, so it also allows typing. AppCap would speak its protocol directly.

### Ghostty (1.4.0)

- **macOS accessibility.** `AXValue` is the text from the oldest scrollback line to the last written line, cached for half a second ([`SurfaceView_AppKit.swift`](https://github.com/ghostty-org/ghostty/blob/v1.4.0/macos/Sources/Ghostty/Surface%20View/SurfaceView_AppKit.swift), [meaning of "screen"](https://github.com/ghostty-org/ghostty/blob/v1.4.0/src/terminal/point.zig)). The default scrollback limit is 50 MB ([`Config.zig`](https://github.com/ghostty-org/ghostty/blob/v1.4.0/src/config/Config.zig)).
- **View.** `AXVisibleCharacterRange` returns the whole text. An [open issue](https://github.com/ghostty-org/ghostty/issues/9932) reports this.
- **AppleScript.** The [dictionary](https://github.com/ghostty-org/ghostty/blob/v1.4.0/macos/Ghostty.sdef) has no property that returns terminal text. `perform action` can run `write_scrollback_file`, but its only forms copy the file's path to the clipboard, paste the path into the terminal, or open the file in an editor ([`Binding.zig`](https://github.com/ghostty-org/ghostty/blob/v1.4.0/src/input/Binding.zig)). AppCap may not do any of these to the captured app.
- **Linux.** No accessibility code was found in the GTK application ([`surface.zig`](https://github.com/ghostty-org/ghostty/blob/v1.4.0/src/apprt/gtk/class/surface.zig)), and its D-Bus commands only open windows and tabs ([`ipc`](https://github.com/ghostty-org/ghostty/tree/v1.4.0/src/apprt/gtk/ipc)).

### WezTerm

- **Accessibility.** No accessibility code was found in its window layer for [macOS](https://github.com/wezterm/wezterm/blob/d3ea91de7c80dbf1d4833c1e636ca4c9efe42630/window/src/os/macos/window.rs), [Windows](https://github.com/wezterm/wezterm/blob/d3ea91de7c80dbf1d4833c1e636ca4c9efe42630/window/src/os/windows/window.rs), [X11](https://github.com/wezterm/wezterm/blob/d3ea91de7c80dbf1d4833c1e636ca4c9efe42630/window/src/os/x11/window.rs) or [Wayland](https://github.com/wezterm/wezterm/blob/d3ea91de7c80dbf1d4833c1e636ca4c9efe42630/window/src/os/wayland/window.rs), and the accessibility [request is still open](https://github.com/wezterm/wezterm/issues/913).
- **Command line.** [`wezterm cli get-text`](https://wezterm.org/cli/cli/get-text.html) prints a pane's text. By default it prints only the screen; `--start-line` with a large negative number reaches the start of the scrollback, because the value is clamped ([`get_text.rs`](https://github.com/wezterm/wezterm/blob/d3ea91de7c80dbf1d4833c1e636ca4c9efe42630/wezterm/src/cli/get_text.rs)). Scrollback is [3,500 lines by default](https://wezterm.org/config/lua/config/scrollback_lines.html).
- **Enabling.** The command finds the running program's local socket on its own ([`wezterm cli`](https://wezterm.org/cli/cli/index.html)). No setting is documented.
- **View.** Line numbers count from the live screen, and neither `get-text` nor [`cli list`](https://github.com/wezterm/wezterm/blob/d3ea91de7c80dbf1d4833c1e636ca4c9efe42630/wezterm/src/cli/list.rs) reports how far the user has scrolled.

### kitty (0.51.1)

- **macOS accessibility.** `AXValue` is only the line the cursor is on, with any lines it wraps onto ([`cocoa_window.m`](https://github.com/kovidgoyal/kitty/blob/v0.51.1/glfw/cocoa_window.m), [`screen.c`](https://github.com/kovidgoyal/kitty/blob/v0.51.1/kitty/screen.c)). Its value is also settable, and setting it **types** into the terminal, so AppCap must only read.
- **Linux accessibility.** No accessibility-bus code was found in the [source tree](https://github.com/kovidgoyal/kitty/tree/v0.51.1).
- **Remote control.** `kitten @ get-text --extent=all` returns screen and scrollback; `--extent=screen` returns what is in view, following the user's scrolling ([`get_text.py`](https://github.com/kovidgoyal/kitty/blob/v0.51.1/kitty/rc/get_text.py), [`window.py`](https://github.com/kovidgoyal/kitty/blob/v0.51.1/kitty/window.py), [`screen.c`](https://github.com/kovidgoyal/kitty/blob/v0.51.1/kitty/screen.c)). Comparing the two locates the view. The option `--clear-selection` would change the selection; AppCap would not pass it. Scrollback is [2,000 lines by default](https://github.com/kovidgoyal/kitty/blob/v0.51.1/kitty/options/definition.py).
- **Full-screen programs.** While one is running, `all` returns only its screen. `alternate_scrollback` returns the ordinary screen and scrollback behind it.
- **Enabling.** `allow_remote_control` is `no` and `listen_on` is unset by default, and a change to `listen_on` needs a restart ([options](https://github.com/kovidgoyal/kitty/blob/v0.51.1/kitty/options/definition.py)).
- **A read-only grant exists.** With `allow_remote_control password`, a socket, and `remote_control_password "" get-text ls`, a program may run only those two commands without a password ([options](https://github.com/kovidgoyal/kitty/blob/v0.51.1/kitty/options/definition.py), [checker](https://github.com/kovidgoyal/kitty/blob/v0.51.1/kitty/remote_control.py), [socket set-up](https://github.com/kovidgoyal/kitty/blob/v0.51.1/kitty/boss.py)). The same grant applies to programs that send requests from inside a kitty window, including on a remote host. A named password is harder to use from outside, because it has to be encrypted with a key kitty hands to the programs it starts. None of this was run.

### Alacritty

- **Accessibility.** None. A maintainer [wrote](https://github.com/alacritty/alacritty/issues/5933) that it does not support screen readers, and the current dependency list has no accessibility library ([`Cargo.lock`](https://github.com/alacritty/alacritty/blob/407c3980a89f5e938d0bc3facfa2222fe0af2a79/Cargo.lock)).
- **Messages.** `alacritty msg` can create a window and read or change the configuration, nothing else ([`cli.rs`](https://github.com/alacritty/alacritty/blob/407c3980a89f5e938d0bc3facfa2222fe0af2a79/alacritty/src/cli.rs)).
- It keeps [10,000 lines by default](https://github.com/alacritty/alacritty/blob/407c3980a89f5e938d0bc3facfa2222fe0af2a79/alacritty_terminal/src/term/mod.rs), none of which another program can reach.
- On Windows, the console API described below can read the visible screen of the program running in it.

### Windows Terminal (1.25)

- **Accessibility.** The terminal control supports the UIA Text pattern ([`TermControlAutomationPeer.cpp`](https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/cascadia/TerminalControl/TermControlAutomationPeer.cpp)). Its document range starts at the top of the buffer, so it includes all scrollback, and ends after the cursor or last character ([`UiaTextRangeBase.cpp`](https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/types/UiaTextRangeBase.cpp)). `GetText(-1)` applies no limit.
- **View.** `GetVisibleRanges` returns the rows in view ([`ScreenInfoUiaProviderBase.cpp`](https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/types/ScreenInfoUiaProviderBase.cpp)).
- **Limit.** The scrollback setting `historySize` is [9,001 lines by default](https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/inc/DefaultSettings.h) and is capped at 32,767 ([`Terminal.cpp`](https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/cascadia/TerminalCore/Terminal.cpp), [`ClampToShortMax`](https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/types/inc/utils.hpp)).
- **Full-screen programs.** UIA reads the active buffer ([`terminalrenderdata.cpp`](https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/cascadia/TerminalCore/terminalrenderdata.cpp)), so while one is running AppCap gets its screen only.

### Windows console host (the classic console window)

- **Accessibility.** It uses the same UIA code, with the document running from the top of the screen buffer ([`screenInfoUiaProvider.hpp`](https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/interactivity/win32/screenInfoUiaProvider.hpp), [`renderData.cpp`](https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/host/renderData.cpp)). The buffer holds [9,001 rows by default](https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/host/settings.cpp) on the desktop, and the user can change it.
- **Console API.** A program can join another process's console with [`AttachConsole`](https://learn.microsoft.com/en-us/windows/console/attachconsole), open `CONOUT$` ([screen buffers](https://learn.microsoft.com/en-us/windows/console/console-screen-buffers)) and copy cells with [`ReadConsoleOutput`](https://learn.microsoft.com/en-us/windows/console/readconsoleoutput), which leaves the buffer unchanged. Microsoft no longer recommends that function for new programs. While attached, AppCap would also receive that console's [Ctrl+C signals](https://learn.microsoft.com/en-us/windows/console/ctrl-c-and-ctrl-break-signals). UIA already gives the same text, so this route adds nothing here.
- **Under another terminal it sees only the screen.** When a terminal such as Windows Terminal hosts a program, the console behind it is a pseudoconsole whose buffer is created at the size of the window, with no scrollback ([`settings.cpp`](https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/host/settings.cpp), `ApplyCommandlineArguments`).

### GNOME Terminal and other VTE terminals

- **Accessibility.** VTE builds the text from the row the view is scrolled to, for one screen height ([`vte.cc`, `get_text_displayed_a11y`](https://github.com/GNOME/vte/blob/392b1a73da3a9e12fa4df978ea1c15bf543a76e7/src/vte.cc#L6926)), in both the [GTK 3](https://github.com/GNOME/vte/blob/392b1a73da3a9e12fa4df978ea1c15bf543a76e7/src/vteaccess.cc) and [GTK 4](https://github.com/GNOME/vte/blob/392b1a73da3a9e12fa4df978ea1c15bf543a76e7/src/vteaccess-gtk4.cc) bridges. If the user has scrolled up, AppCap gets what they are looking at.
- **Route.** GNOME Terminal's [D-Bus interface](https://github.com/GNOME/gnome-terminal/blob/18605d5d69940fc6bf46e563bf193efadd4f7f41/src/org.gnome.Terminal.xml) creates terminals and runs commands; it has no method that returns text. No other route was found. Other VTE-based terminals share the accessibility behaviour; their own command interfaces were not examined.

### Konsole

- **Accessibility returns the oldest rows, not the view.** The accessible text asks the screen for character positions from 0 to one screenful ([`TerminalDisplayAccessible.cpp`, `visibleText`](https://github.com/KDE/konsole/blob/cc13570be7b443297f292ab0880f4ca081f2a51f/src/widgets/TerminalDisplayAccessible.cpp)). In that function line 0 is the first line of **history** whenever there is any ([`Screen.cpp`, `writeToStream` and `copyLineToStream`](https://github.com/KDE/konsole/blob/cc13570be7b443297f292ab0880f4ca081f2a51f/src/Screen.cpp)), and nothing adds the view's offset, unlike the selection and D-Bus code. The same two pieces are in releases [26.08.0](https://github.com/KDE/konsole/blob/v26.08.0/src/widgets/TerminalDisplayAccessible.cpp) and [26.12.0](https://github.com/KDE/konsole/blob/v26.12.0/src/widgets/TerminalDisplayAccessible.cpp). So once a session has scrollback, AppCap would read the first screenful of the session and present it as current. **This is a conclusion from reading the code. It must be tested.** It differs from the earlier Linux research, which recorded "the lines on display".
- **D-Bus.** `getAllDisplayedText` and `getDisplayedText` on a session object return the view, correctly offset, and refuse line numbers outside it ([`Session.cpp`](https://github.com/KDE/konsole/blob/cc13570be7b443297f292ab0880f4ca081f2a51f/src/session/Session.cpp)). They are not behind the "security sensitive D-Bus API" setting that guards `sendText` and `runCommand`. No D-Bus method returning scrollback was found ([`Session.h`](https://github.com/KDE/konsole/blob/cc13570be7b443297f292ab0880f4ca081f2a51f/src/session/Session.h)).

### VS Code terminal (1.151.1)

The terminal is drawn by the [xterm.js](https://github.com/xtermjs/xterm.js) library.

- **Without screen reader mode there is no text.** The library builds its accessible rows only when `screenReaderMode` is on ([`CoreBrowserTerminal.ts`](https://github.com/xtermjs/xterm.js/blob/196f7bca6f8c60137c8ee7dbfdbb7859c5b2fe7b/src/browser/CoreBrowserTerminal.ts)), and its drawn rows are hidden from accessibility ([`DomRenderer.ts`](https://github.com/xtermjs/xterm.js/blob/196f7bca6f8c60137c8ee7dbfdbb7859c5b2fe7b/src/browser/renderer/dom/DomRenderer.ts)). VS Code turns the mode on when it considers itself screen reader optimised ([`terminalInstance.ts`](https://github.com/microsoft/vscode/blob/1.151.1/src/vs/workbench/contrib/terminal/browser/terminalInstance.ts)): the setting `editor.accessibilitySupport` is `on`, or it is `auto` (the default) and a screen reader is detected ([`accessibilityService.ts`](https://github.com/microsoft/vscode/blob/1.151.1/src/vs/platform/accessibility/browser/accessibilityService.ts)).
- **With it, the view only.** There is one element per visible row, each carrying its line number (`aria-posinset`) and the buffer's total number of lines (`aria-setsize`) ([`AccessibilityManager.ts`](https://github.com/xtermjs/xterm.js/blob/196f7bca6f8c60137c8ee7dbfdbb7859c5b2fe7b/src/browser/AccessibilityManager.ts)). So AppCap can say how much is missing.
- **The whole buffer needs a key press.** VS Code's [terminal accessible view](https://code.visualstudio.com/docs/configure/accessibility/accessibility) shows it after Alt+F2 (Option+F2 on macOS). AppCap may not press it.
- **No outside route was found.** VS Code's extension API can stream the output of commands run through shell integration ([`vscode.d.ts`](https://github.com/microsoft/vscode/blob/1.151.1/src/vscode-dts/vscode.d.ts)), but editor extensions are out of scope.
- **Side effect to test.** Screen reader mode visibly changes VS Code; folding and the minimap are disabled ([VS Code docs](https://code.visualstudio.com/docs/configure/accessibility/accessibility)). Setting `AXManualAccessibility`, the way AppCap would switch accessibility on for an Electron app, tells the app that accessibility support changed ([`electron_application.mm`](https://github.com/electron/electron/blob/54b8578b4db6f629df14f2ee884235863ef710c8/shell/browser/mac/electron_application.mm)). Whether that flips VS Code into screen reader mode was not established.
- Scrollback is [1,000 lines by default](https://github.com/microsoft/vscode/blob/1.151.1/src/vs/workbench/contrib/terminal/common/terminalConfiguration.ts).

### tmux (3.8a) inside any terminal

- **The outer terminal does not have the history.** By default tmux switches the outer terminal to the alternate screen when it attaches (`clear-on-attach`, [manual](https://github.com/tmux/tmux/blob/3.8a/tmux.1)). What the outer terminal shows is tmux's drawing of the current window, with split panes side by side in the same rows.
- **Route.** `tmux capture-pane -p -t <pane> -S -` prints a pane from the start of its history to the bottom of the screen. Without `-S` it prints only the screen. With `-p` the text goes to standard output; without it tmux creates a paste buffer, so AppCap must pass `-p` ([manual](https://github.com/tmux/tmux/blob/3.8a/tmux.1)). `-J` rejoins wrapped lines. The default history is [2,000 lines](https://github.com/tmux/tmux/blob/3.8a/options-table.c).
- **View.** `scroll_position` and `pane_in_mode` tell whether the user has scrolled back in tmux's copy mode.
- **Enabling.** Nothing for the same user. AppCap has to find the server's socket: by default it is `default` in a `tmux-UID` folder under `/tmp` or `TMUX_TMPDIR`, but users can name another with `-L` or `-S` ([manual](https://github.com/tmux/tmux/blob/3.8a/tmux.1)).
- **Remote tmux is out of reach.** When tmux runs on another machine over SSH, its history is there, and AppCap makes no network connections.

## Choosing the right tab or pane

A route can read any session, so AppCap has to pick the one in the target window. These are the handles the sources offer. Whether each reliably matches the window with focus was not tested.

| Terminal | Handle |
| --- | --- |
| Apple Terminal | front window, then its `selected` tab |
| iTerm2 | current window, then current session ([dictionary](https://github.com/gnachman/iTerm2/blob/156c65f7cf6bbf9cda886673313d3c14214c5777/iTerm2.sdef)) |
| Ghostty | front window, selected tab, focused terminal ([dictionary](https://github.com/ghostty-org/ghostty/blob/v1.4.0/macos/Ghostty.sdef)) |
| WezTerm | the focused pane in [`cli list-clients`](https://wezterm.org/cli/cli/list-clients.html); with several WezTerm processes, AppCap must pick the right socket ([`wezterm cli`](https://wezterm.org/cli/cli/index.html)) |
| kitty | `is_focused` in `kitten @ ls` ([`window.py`](https://github.com/kovidgoyal/kitty/blob/v0.51.1/kitty/window.py)) |
| Konsole | the window's `currentSession` ([`ViewManager.h`](https://github.com/KDE/konsole/blob/cc13570be7b443297f292ab0880f4ca081f2a51f/src/ViewManager.h)) |
| tmux | match the outer tab's terminal device to `client_tty` in `list-clients`, then take that client's active pane ([manual](https://github.com/tmux/tmux/blob/3.8a/tmux.1)) |

The tmux match needs the outer terminal to say which device or process belongs to the selected tab. Apple Terminal, iTerm2 and Ghostty have a `tty` property, WezTerm lists `tty_name`, and kitty and Konsole report a process id from which the device can be found. VTE terminals and VS Code were not found to say which tab is selected, which agrees with the [agent-detection research](https://github.com/globalanomalyindex/AppCap/blob/research/agent-window-detection/docs/research/agent-window-detection.md).

## What this means for window text

These are inferences for the design, not sourced facts.

1. **A visible-range answer can be false.** iTerm2 and Ghostty report all their text as in view. The [window text decision](https://github.com/globalanomalyindex/AppCap/issues/12#issuecomment-7953982997) cuts off-screen material first and, where an app does not report the view, cuts the middle of the longest text, keeping start and end. For a terminal whose whole scrollback is one long text, that keeps the **oldest** lines, and if AppCap believes the false range it would mark nothing as off-screen.
2. **The size cap will be reached often.** A full 9,001-row buffer can far exceed 100,000 characters.
3. **"Partial" can be said precisely in some places.** VS Code reports the total line count. For VTE, Konsole and remote tmux AppCap cannot tell how much is missing.
4. **Full-screen programs hide the scrollback.** While one is running, several routes return only its screen.
5. **Only read.** Several accessibility interfaces also accept writes: kitty's value setter types, and Konsole's and iTerm2's selection setters change the selection ([kitty](https://github.com/kovidgoyal/kitty/blob/v0.51.1/glfw/cocoa_window.m), [Konsole](https://github.com/KDE/konsole/blob/cc13570be7b443297f292ab0880f4ca081f2a51f/src/widgets/TerminalDisplayAccessible.cpp), [iTerm2](https://github.com/gnachman/iTerm2/blob/156c65f7cf6bbf9cda886673313d3c14214c5777/sources/Accessibility/iTermTextViewAccessibilityHelper.m)).

## What could not be verified

- Nothing was run. Every row of the table needs a test on a real terminal before AppCap relies on it.
- Apple Terminal is closed source. Its accessibility behaviour rests on one third-party report, and its default scrollback size was not checked.
- The Konsole conclusion comes from reading the code only.
- Sources for iTerm2, WezTerm, Alacritty, VTE and Konsole are development branches at fixed commits (current on or around 2026-12-21), which may differ from the released versions people run. The xterm.js commit read may not be the exact one VS Code 1.151.1 ships.
- "None found" means a search of the source or documentation turned up nothing. It is not proof that nothing exists.
- Whether macOS 27.3's per-app approval affects reading a terminal's text through accessibility, and whether it has any effect on the AppleScript route, is untested.
- How Chromium passes `aria-posinset` and `aria-setsize` to each platform's accessibility interface was not checked.
- What the routes return while a full-screen program runs was traced only for kitty, Windows Terminal and, partly, tmux.
- The classic console's "legacy mode" was not examined.
- Warp, Tabby, Hyper, the JetBrains and Zed terminals, GNU screen, iTerm2's tmux integration and tmux inside Windows Subsystem for Linux were not examined.

## Questions this raises

1. **Should AppCap read terminals through their own routes, or only through accessibility?** Routes add the full scrollback for WezTerm, kitty, iTerm2 and tmux, at the price of code for each terminal and, for some, a new permission or a configuration change. A related point is whether setup asks for these up front or only when a capture first needs one.
2. **How should terminal text be cut?** Keeping the newest lines probably matters most for a log, which is not what the current cutting order does when the view is unknown.
3. **What should a Konsole capture say** if a test confirms that accessibility returns the oldest rows? Using D-Bus for the view would avoid presenting old text as current.
4. **Which panes belong to a capture of a split terminal window** (the focused one, or all that are visible), and does that include tmux panes?
5. **May AppCap ask the user to turn on screen reader mode in VS Code**, and does switching accessibility on already do it by itself?
