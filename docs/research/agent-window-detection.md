# How AppCap can tell which window is a coding agent

Research note for ticket #6. Written on 2026-12-21 and checked against its sources on 2026-12-22, when corrections were made and a few links added. This note reports what is possible and how sure we can be. It does not decide anything.

## The question

AppCap delivers a capture to the agent the user most recently had focused. To do that it has to answer two things without the user telling it:

1. Is this window, or this part of a window, a coding agent?
2. Which agent did the user have focused most recently?

The hard case is the terminal agent. Claude Code and Codex CLI are programs that run inside a terminal window, so the window belongs to the terminal application and not to the agent. The agent may also sit inside one of several tabs or split panes, inside tmux, or inside the terminal panel of an editor.

## Terms used in this note

- **Desktop agent**: an agent that is its own desktop application with its own windows, such as the Claude desktop app.
- **Terminal agent**: an agent that is a command-line program running inside a terminal, such as Claude Code or Codex CLI.
- **Editor-hosted agent**: an agent shown as a panel inside a code editor such as VS Code or Cursor.
- **Pane**: one terminal surface inside a terminal window. A window with tabs or splits holds several panes. Each pane has its own shell.
- **Terminal device**: the operating-system object that connects a pane to the programs running in it. On macOS and Linux it appears as a file such as `/dev/ttys003` or `/dev/pts/4`.
- **Foreground process group**: on macOS and Linux, the set of processes that currently owns the keyboard of a terminal device. When a user types `claude` at a shell prompt, the shell makes the new program the foreground process group until it exits.
- **Focus history**: AppCap's own record of which windows had focus, most recent first.
- **Classification**. *Reliable* means the answer comes from the operating system, or from the program that owns the fact, through a documented interface, and is exact once the stated preconditions hold. *Heuristic* means an inference that can be wrong. *Impossible* means the primary sources show no interface that an ordinary program can use.

## Short answer

- **Desktop agents** can be recognised reliably on macOS, Windows and Linux under X11 by the identity of the application that owns the window. Under Wayland it depends on the compositor.
- **Terminal agents** need a chain of three facts: which pane of the window is selected, which terminal device belongs to that pane, and which program is in the foreground on that device.
  - The last link is reliable on macOS and Linux, because the kernel publishes it. It is a heuristic on Windows, which has no such concept.
  - The first two links have no general answer. They need each terminal's own interface. Terminal.app, iTerm2, Ghostty (macOS only), WezTerm, kitty (only after the user turns on remote control), Konsole and tmux have one. Windows Terminal, GNOME Terminal, Alacritty and the VS Code integrated terminal do not offer one to outside programs.
- **Editor-hosted agents** cannot be reliably told apart from the editor around them from outside the editor. The practical unit is the whole editor window.
- **Focus changes** can be observed reliably on macOS, Windows and X11. Wayland has no common mechanism. GNOME on Wayland has no compositor or shell interface for an ordinary program; the accessibility bus is the one possible route, and it is an untested heuristic.
- **The agents themselves** expose little. Claude Code documents a command that lists its running sessions with their process IDs, but it can be turned off, and a listed background session does not run in the user's pane. Codex CLI by default now connects its terminal interface to a shared background server. Neither agent tells other programs whether it has focus, and neither documents a stable name in the terminal title.

The full table is in [Summary of techniques](#summary-of-techniques).

## 1. The chain of facts AppCap needs

Recognising a terminal agent breaks into five separate questions. Each has its own sources and its own reliability, so the rest of this note treats them one at a time.

1. Which window has focus, and when does that change? (Section 2)
2. Which application and process own that window? (Section 3)
3. If the application is a terminal: which pane is selected, and which terminal device belongs to it? (Section 4.3)
4. Which program is in the foreground on that terminal device? (Section 4.1)
5. Is that program an agent? (Section 4.2)

A desktop agent needs only questions 1 and 2. A terminal agent needs all five. tmux and editor terminals add a layer between 3 and 4 (Sections 4.4 and 4.5).

## 2. Observing focus changes system-wide

AppCap has to notice focus changes as they happen, because the operating systems do not keep a history that can be read afterwards.

### macOS: reliable

- `NSWorkspace.didActivateApplicationNotification` is posted when an application is activated. It is delivered only through `NSWorkspace.shared.notificationCenter`, and carries an `NSRunningApplication` that gives the bundle identifier and process ID. ([notification](https://developer.apple.com/documentation/appkit/nsworkspace/didactivateapplicationnotification), [bundleIdentifier](https://developer.apple.com/documentation/appkit/nsrunningapplication/bundleidentifier), [processIdentifier](https://developer.apple.com/documentation/appkit/nsrunningapplication/processidentifier))
- That notification is per application, not per window. To see a change of window inside one application, AppCap can register an accessibility observer on the application for `kAXFocusedWindowChangedNotification` or `kAXMainWindowChangedNotification`. Observers are added per application element; the system-wide element does not support notifications. ([AXObserverAddNotification](https://developer.apple.com/documentation/applicationservices/1462089-axobserveraddnotification), [focused window changed](https://developer.apple.com/documentation/applicationservices/kaxfocusedwindowchangednotification), [main window changed](https://developer.apple.com/documentation/applicationservices/kaxmainwindowchangednotification), [AXUIElementCreateApplication](https://developer.apple.com/documentation/applicationservices/1459374-axuielementcreateapplication))
- The accessibility interface only works for a process the user has approved as an accessibility client. `AXIsProcessTrustedWithOptions` reports whether that is the case and can ask the system to prompt the user. ([AXIsProcessTrustedWithOptions](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions)) The reference feature, Appshots, already asks for the Accessibility permission to read window text, so this is not an extra permission in kind. ([Appshots](https://learn.chatgpt.com/codex/appshots))

### Windows: reliable

- `SetWinEventHook` with the event `EVENT_SYSTEM_FOREGROUND` calls AppCap back whenever the window the user is working with changes, including a change between two windows of the same thread. The callback receives the window handle. The thread that installs the hook must run a message loop. ([SetWinEventHook](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setwineventhook), [event constants](https://learn.microsoft.com/en-us/windows/win32/winauto/event-constants), [GetForegroundWindow](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getforegroundwindow))
- From a window handle, `GetWindowThreadProcessId` gives the owning process, `QueryFullProcessImageNameW` gives the path of its executable, and `GetClassNameW` gives the window class. ([GetWindowThreadProcessId](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getwindowthreadprocessid), [QueryFullProcessImageNameW](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-queryfullprocessimagenamew), [GetClassNameW](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getclassnamew))

### Linux under X11: reliable

- A window manager that follows the Extended Window Manager Hints specification keeps the property `_NET_ACTIVE_WINDOW` on the root window. It holds the ID of the window with focus. AppCap can watch that property for changes. ([EWMH root window properties](https://specifications.freedesktop.org/wm-spec/latest/ar01s03.html))
- On the window itself, `WM_CLASS` holds the application's instance and class names, and `_NET_WM_PID`, if the application set it, holds its process ID. `_NET_WM_PID` is optional and is written by the application, so it can be absent. ([ICCCM, WM_CLASS](https://www.x.org/releases/X11R7.6/doc/xorg-docs/specs/ICCCM/icccm.html), [EWMH application window properties](https://specifications.freedesktop.org/wm-spec/latest/ar01s05.html))

### Linux under Wayland: depends on the compositor

Wayland's window protocol, xdg-shell, only lets an application describe its own windows; it has no request that shows one application the windows of another. ([xdg-shell](https://wayland.app/protocols/xdg-shell)) Anything more is an extension that each compositor may or may not offer.

| Compositor family | What exists | Classification |
| --- | --- | --- |
| Sway, Hyprland, niri, labwc, river, Wayfire | The protocol `wlr-foreign-toplevel-management-unstable-v1` reports each window's title, application ID and state, including an "activated" flag. It does not report a process ID. ([protocol and support table](https://wayland.app/protocols/wlr-foreign-toplevel-management-unstable-v1)) | Reliable for focus. The process ID needs the compositor's own interface, below. |
| Sway | The IPC socket lets a program subscribe to `window` events with a `focus` change, and each window node carries `pid`, `app_id` and `focused`. ([sway-ipc(7)](https://github.com/swaywm/sway/blob/master/sway/sway-ipc.7.scd)) | Reliable. |
| Hyprland | A second socket streams events, including `activewindow` (class and title) and `activewindowv2` (window address). ([Hyprland IPC](https://wiki.hypr.land/IPC/)) | Reliable for focus. How to obtain the process ID was not verified. |
| niri | `niri msg event-stream`, or the same over the niri socket, streams events. ([niri IPC](https://niri-wm.github.io/niri/IPC.html)) | Likely reliable. The exact fields were not verified. |
| KDE Plasma (KWin) | KWin is not listed as supporting either foreign-toplevel protocol. Its scripting interface has a `windowActivated` signal and a window object with `pid`, `resourceClass`, `desktopFileName` and `caption`. ([KWin scripting API](https://develop.kde.org/docs/plasma/kwin/api/)) | Reliable only from inside a KWin script that AppCap would have to install and load. A script can send data out with its `callDBus` function; loading one from another program was not verified. |
| GNOME (Mutter) | Mutter is not listed as supporting either foreign-toplevel protocol. GNOME Shell's `org.gnome.Shell.Introspect` service has a `GetWindows` method with `app-id`, `title` and `has-focus`, but it returns no process ID and refuses every caller except two desktop-portal services unless the shell is in "unsafe mode". ([introspect.js](https://github.com/GNOME/gnome-shell/blob/main/js/misc/introspect.js), [util.js](https://github.com/GNOME/gnome-shell/blob/main/js/misc/util.js)) | No compositor or shell interface for an ordinary program. Needs a GNOME Shell extension, or the heuristic accessibility-bus route below. |

Two further notes on Wayland:

- The newer standard protocol `ext-foreign-toplevel-list-v1` lists windows with title and application ID but has no event for which one is activated, so it cannot drive a focus history by itself. ([protocol](https://wayland.app/protocols/ext-foreign-toplevel-list-v1))
- The accessibility bus (AT-SPI) defines window events, including activation, that work the same under X11 and Wayland because they travel over D-Bus. ([atspi crate, window events](https://docs.rs/atspi/latest/atspi/events/window/index.html)) They only arrive from applications that implement accessibility, so as a focus source this is a heuristic. Whether terminals and Electron applications emit them without extra setup was not verified.
- COSMIC and Cinnamon's Muffin are also listed as not supporting the wlr protocol. ([support table](https://wayland.app/protocols/wlr-foreign-toplevel-management-unstable-v1)) Neither was examined further.

### Focus changes inside a window

None of the mechanisms above fire when the user switches tab or pane inside the same terminal window, because the window with focus does not change. Three things can fill the gap:

- A terminal's own event stream, where one exists: iTerm2's `FocusMonitor` reports window, tab and session changes ([iTerm2 focus API](https://iterm2.com/python-api/focus.html)); tmux control mode sends `%window-pane-changed` and `%session-window-changed` ([tmux control mode](https://github.com/tmux/tmux/wiki/Control-Mode)); a VS Code extension receives `onDidChangeActiveTerminal` ([VS Code API](https://code.visualstudio.com/api/references/vscode-api)).
- A general "something changed in this window" signal, used as a cue to look again: `kAXTitleChangedNotification` and `kAXFocusedUIElementChangedNotification` on macOS, `EVENT_OBJECT_NAMECHANGE` on Windows. ([title changed](https://developer.apple.com/documentation/applicationservices/kaxtitlechangednotification), [focused element changed](https://developer.apple.com/documentation/applicationservices/kaxfocuseduielementchangednotification), [event constants](https://learn.microsoft.com/en-us/windows/win32/winauto/event-constants)) This is a heuristic.
- Asking at the moment of the trigger instead of tracking. See [Consequences for the decision](#consequences-for-the-decision).

## 3. Desktop agents

A desktop agent is recognised by the identity of the application that owns the window. This is a lookup in a list that AppCap ships and maintains.

| Platform | Identity | Source | Classification |
| --- | --- | --- | --- |
| macOS | Bundle identifier of the application | [NSRunningApplication.bundleIdentifier](https://developer.apple.com/documentation/appkit/nsrunningapplication/bundleidentifier) | Reliable |
| Windows | Executable path; for packaged applications also the package family name and application user model ID | [QueryFullProcessImageNameW](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-queryfullprocessimagenamew), [GetPackageFamilyName](https://learn.microsoft.com/en-us/windows/win32/api/appmodel/nf-appmodel-getpackagefamilyname), [GetApplicationUserModelId](https://learn.microsoft.com/en-us/windows/win32/api/appmodel/nf-appmodel-getapplicationusermodelid) | Reliable |
| Linux, X11 | `WM_CLASS`, and the executable behind `_NET_WM_PID` when present | [ICCCM](https://www.x.org/releases/X11R7.6/doc/xorg-docs/specs/ICCCM/icccm.html), [EWMH](https://specifications.freedesktop.org/wm-spec/latest/ar01s05.html) | Reliable |
| Linux, Wayland | Application ID, which the application sets and which should match its desktop file name | [xdg-shell set_app_id](https://wayland.app/protocols/xdg-shell) | Reliable where the compositor exposes it (Section 2); otherwise impossible |

Known identities, as far as primary sources give them:

- The Claude desktop app contains Claude Code in its Code tab, on macOS, Windows, and in beta on Ubuntu and Debian. ([Claude Code overview](https://code.claude.com/docs/en/overview), [desktop app on Linux](https://code.claude.com/docs/en/desktop-linux)) Its Windows data folder is documented under the package name `Claude_pzs8sxrjxfjjc`. ([Code tab data](https://code.claude.com/docs/en/hipaa-setup#code-tab-data)) Its macOS bundle identifier is listed as `com.anthropic.claudefordesktop` by the Homebrew cask, which is a secondary source. ([Homebrew cask data](https://formulae.brew.sh/api/cask/claude.json))
- The ChatGPT desktop app is where Appshots places its captures, on macOS and Windows. ([Appshots](https://learn.chatgpt.com/codex/appshots)) Its identifiers were not verified.

One limit applies even here. Application identity says that the window belongs to an application that contains an agent. It does not say that the agent's view is the one showing. The Claude desktop app, for example, has Chat and Cowork views beside Code. ([desktop app on Linux](https://code.claude.com/docs/en/desktop-linux)) Telling those apart is the same problem as the editor-hosted agent in Section 5.

## 4. Terminal agents

### 4.1 Which program is in the foreground of a terminal device

**macOS and Linux: reliable.** The kernel tracks, for every terminal device, which process group is in the foreground.

- The standard call for this, `tcgetpgrp`, only works on the caller's own controlling terminal, so AppCap cannot call it for someone else's pane. ([POSIX tcgetpgrp](https://pubs.opengroup.org/onlinepubs/9799919799/functions/tcgetpgrp.html)) Terminals and tmux do call it, on the end of the device that they hold, which shows it is the accepted way to answer the question. ([kitty child.py](https://github.com/kovidgoyal/kitty/blob/master/kitty/child.py), [tmux osdep-linux.c](https://github.com/tmux/tmux/blob/master/osdep-linux.c), [tmux osdep-darwin.c](https://github.com/tmux/tmux/blob/master/osdep-darwin.c))
- The kernel publishes the same value for every process. On Linux, `/proc/<pid>/stat` has the fields `ppid` (parent), `pgrp` (process group), `session`, `tty_nr` (controlling terminal device) and `tpgid` (foreground process group of that terminal). None of these five is behind a permission check. ([proc_pid_stat(5)](https://man7.org/linux/man-pages/man5/proc_pid_stat.5.html))
- On macOS, `proc_pidinfo` with the flavor `PROC_PIDTBSDINFO` returns a structure with `pbi_ppid`, `pbi_pgid`, `e_tdev` (controlling terminal device) and `e_tpgid` (its foreground process group). ([xnu proc_info.h](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/sys/proc_info.h)) This flavor is only allowed for processes of the same user, unless the caller is privileged. A shorter flavor, `PROC_PIDT_SHORTBSDINFO`, is allowed for any process but has no terminal fields. ([xnu proc_info.c](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/kern/proc_info.c)) The shell and the agent run as the user, so the same-user rule does not get in the way. A `login` process often sits between a macOS terminal and the shell ([iTerm2 variables, `pid`](https://iterm2.com/documentation-variables.html)); it normally runs as root, so only the short form would be available for it, which is enough to follow parent links.

So, given a terminal device, AppCap can list the user's processes, keep those whose controlling terminal is that device, and read which process group is in the foreground. A device path reported by a terminal is matched to the kernel's device number through the file's device ID. ([POSIX sys/stat.h, `st_rdev`](https://pubs.opengroup.org/onlinepubs/9799919799/basedefs/sys_stat.h.html))

The foreground group can hold more than the agent, for example helper processes the agent started ([iTerm2 variables, `jobName`](https://iterm2.com/documentation-variables.html)), so AppCap should look at every member. And if the agent runs on another machine over SSH, or inside a container, the program on the device is the SSH or container client and this lookup does not see the agent. That follows from how the lookup works and was not tested.

**Windows: heuristic.** Windows has no controlling terminal and no foreground process group.

- WezTerm's documentation says so directly: on Windows it looks at the process tree under the program it started and assumes the most recently started descendant is the foreground one, and calls this a heuristic. ([WezTerm get_foreground_process_info](https://wezterm.org/config/lua/pane/get_foreground_process_info.html))
- `GetConsoleProcessList` lists the processes attached to a console, but only for the console the caller itself is attached to. A process can be attached to one console at a time, so AppCap would have to attach to each candidate in turn. Microsoft marks the function as not recommended. ([GetConsoleProcessList](https://learn.microsoft.com/en-us/windows/console/getconsoleprocesslist), [AttachConsole](https://learn.microsoft.com/en-us/windows/console/attachconsole))
- What Windows does give is the process tree. A modern terminal creates a pseudoconsole and then starts the shell itself with `CreateProcess`, so the shell is a child of the terminal process, and each process records its parent's ID. ([Creating a pseudoconsole session](https://learn.microsoft.com/en-us/windows/console/creating-a-pseudoconsole-session), [PROCESSENTRY32](https://learn.microsoft.com/en-us/windows/win32/api/tlhelp32/ns-tlhelp32-processentry32)) This holds for shells the terminal starts. A console program started from outside, which Windows then hands to the default terminal, may not appear beneath it (not verified).
- An agent running inside WSL 2 runs in a Linux kernel inside a virtual machine. ([Comparing WSL versions](https://learn.microsoft.com/en-us/windows/wsl/compare-versions)) Claude Code's own documentation notes that processes inside that virtual machine are not visible to Windows-side endpoint detection sensors. ([WSL sessions](https://code.claude.com/docs/en/admin-setup#wsl-sessions-in-claude-code-desktop)) It follows that AppCap on Windows would not find such an agent in the Windows process list. This inference was not tested.

### 4.2 Recognising the agent process

Once AppCap has a process, it has to decide whether it is an agent. This is a comparison against a list that AppCap ships.

- **Claude Code.** The recommended installer puts a launcher at `~/.local/bin/claude` on macOS and Linux, as a link into `~/.local/share/claude/versions/`, and `claude.exe` under `%USERPROFILE%\.local\bin` on Windows. It can also be installed through npm, Homebrew, WinGet and Linux package managers, and users may replace the launcher with their own script. ([troubleshoot install](https://code.claude.com/docs/en/troubleshoot-install), [custom launchers](https://code.claude.com/docs/en/setup#custom-launchers)) The path of the running executable therefore varies between installs, and the short process name the kernel reports may not be `claude`. A match should look at the executable path and the command line as well as the name.
- **Claude Code also lists its own sessions.** `claude agents --json` prints every session with a running process, plus background sessions still working or blocked, with its working directory, its kind (`interactive` or `background`), and, while the process is alive, its process ID and status. The documentation calls this the supported way to read session state from outside Claude Code. ([agent view, list sessions as JSON](https://code.claude.com/docs/en/agent-view#list-sessions-as-json)) It means AppCap starts the `claude` program to ask. Four limits apply:
  - The same page says interactive sessions open in other terminals do not appear in the agent view screen until backgrounded. The JSON field table and the sessions page do describe `interactive` entries ([sessions](https://code.claude.com/docs/en/sessions#name-your-sessions)), so ordinary sessions appear to be in the JSON. This was not tested.
  - The command belongs to agent view, which is a research preview and can be turned off with a setting or an environment variable; that turns off `claude agents`. ([environment variables](https://code.claude.com/docs/en/env-vars))
  - A background session runs as its own process under a supervisor, not in a terminal pane. ([supervisor process](https://code.claude.com/docs/en/agent-view#the-supervisor-process)) When the user attaches to one, the process in the pane is therefore probably not the listed one (inferred).
  - It covers Claude Code only.
- **Codex CLI.** The npm package's launcher locates a native binary named `codex` (`codex.exe` on Windows) and either replaces itself with it or starts it as a child. ([codex.js](https://github.com/openai/codex/blob/main/codex-cli/bin/codex.js)) No documented command that prints running Codex sessions with process IDs was found. `codex agents` opens an interactive browser of chats ([commands](https://learn.chatgpt.com/docs/developer-commands)), and the app-server protocol has `thread/list` and `thread/loaded/list`, whose documentation shows no process IDs ([app server](https://learn.chatgpt.com/docs/app-server)).
- **Codex CLI uses a shared background server.** In the current stable release (0.179.0) the feature `daemon_auto_start` is on by default: an interactive launch starts a local server if needed and connects to it, unless `--no-daemon` or one of several other conditions applies. ([features](https://github.com/openai/codex/blob/rust-v0.179.0/codex-rs/features/src/lib.rs), [startup](https://github.com/openai/codex/blob/rust-v0.179.0/codex-rs/tui/src/startup_orchestration.rs), [exclusions](https://github.com/openai/codex/blob/rust-v0.179.0/codex-rs/tui/src/daemon_startup.rs)) The terminal interface is still a `codex` process in the pane, so the foreground lookup still finds it. It follows, though it was not tested, that the commands and hooks of a session run beneath the server and not beneath the pane, and that the server's environment reflects whichever launch started it. AppCap should not mistake the server for a terminal agent, or use its pane identifiers.
- **An environment variable is not a marker.** Claude Code sets `CLAUDECODE=1` in the processes it starts (its shell tool, hooks, status line commands), and its editor extensions set it in the editor's terminals. ([Claude Code environment variables](https://code.claude.com/docs/en/env-vars)) It marks the children of an agent, not the agent, so matching on it would give wrong answers.

Classification: reliable for Claude Code through its own session list; otherwise a maintained list of executable names and paths, which is reliable for the layouts it knows and a heuristic for the rest.

### 4.3 From window to pane to terminal device, terminal by terminal

This is the link with no general answer. The window system knows the window; only the terminal knows which pane is selected and which terminal device is behind it.

| Terminal | Interface an outside program can use | What the user must allow | Classification |
| --- | --- | --- | --- |
| Terminal.app (macOS) | Apple events. A window has a `selected tab`; a tab has `tty`, `processes` (the programs running in it), `busy` and `selected`. (Scripting definition shipped inside the app, read on macOS 26.4 at `/System/Applications/Utilities/Terminal.app/Contents/Resources/Terminal.sdef`; it has no web page.) | macOS asks the user once to let AppCap control Terminal. ([NSAppleEventsUsageDescription](https://developer.apple.com/documentation/bundleresources/information-property-list/nsappleeventsusagedescription)) | Reliable |
| iTerm2 (macOS) | Apple events: `current session` of `current tab` of `current window`, with the session's `tty`. iTerm2 also keeps per-session variables `jobName`, `jobPid`, `commandLine` and `tty`. ([scripting](https://iterm2.com/documentation-scripting.html), [variables](https://iterm2.com/documentation-variables.html)) A richer socket interface with focus events exists but is off until the user enables it. ([API security](https://iterm2.com/python-api-auth.html), [focus](https://iterm2.com/python-api/focus.html)) | The same one-time macOS prompt for Apple events. The documentation labels this scripting interface "deprecated" in its navigation. | Reliable |
| Ghostty (macOS, 1.4.0 and later) | Apple events: `focused terminal` of `selected tab` of `front window`. A terminal has `tty`, `working directory`, and `pid`, described as the process ID of the foreground process. AppleScript support began in 1.3.0, but `tty` and `pid` are missing from 1.3.x and present in 1.4.0. ([Ghostty AppleScript](https://ghostty.org/docs/features/applescript), [Ghostty.sdef at 1.3.1](https://github.com/ghostty-org/ghostty/blob/v1.3.1/macos/Ghostty.sdef), [at 1.4.0](https://github.com/ghostty-org/ghostty/blob/v1.4.0/macos/Ghostty.sdef)) | The same macOS prompt. On by default; the user can turn it off with `macos-applescript = false`. | Reliable on macOS. No equivalent for Ghostty on Linux was verified. |
| WezTerm | `wezterm cli list-clients --format json` gives `focused_pane_id`. `wezterm cli list --format json` gives, per pane, `pane_id`, `title`, `cwd` and `tty_name`. The command finds a running instance by itself. ([list-clients](https://wezterm.org/cli/cli/list-clients.html), [list](https://wezterm.org/cli/cli/list.html), [list.rs](https://github.com/wezterm/wezterm/blob/main/wezterm/src/cli/list.rs), [cli](https://wezterm.org/cli/cli/index.html)) | Nothing | Reliable on macOS and Linux for the pane last focused. `list-clients` names one focused pane per client, and `list` marks the active pane of each tab but not the selected tab, so a second background window cannot be resolved this way. On Windows there is no terminal device to match, so the agent has to be tied to the pane another way (see the note on pane identifiers below; not verified there). |
| kitty (macOS, Linux) | `kitten @ ls` returns every window with `is_focused`, `is_active`, `pid`, `cwd` and `foreground_processes`, each with its process ID and command line. `is_active` still answers when the kitty window is in the background, and each OS window carries `platform_window_id`, which ties it to the window the system reports. ([remote control](https://sw.kovidgoyal.net/kitty/remote-control/), [window.py](https://github.com/kovidgoyal/kitty/blob/master/kitty/window.py), [boss.py](https://github.com/kovidgoyal/kitty/blob/master/kitty/boss.py), [platforms](https://sw.kovidgoyal.net/kitty/quickstart/)) | The user must set `allow_remote_control` and `listen_on` in kitty's configuration. Both are off by default. ([kitty.conf](https://sw.kovidgoyal.net/kitty/conf/)) | Reliable once enabled; otherwise no interface |
| Konsole (KDE) | D-Bus. The window object has `currentSession()` and `sessionList()`; the session object has `processId()` and `foregroundProcessId()`. Each Konsole process registers as `org.kde.konsole-<PID>`. ([Konsole scripting](https://docs.kde.org/stable_kf6/en/konsole/konsole/scripting.html), [ViewManager.h](https://github.com/KDE/konsole/blob/master/src/ViewManager.h), [Session.h](https://github.com/KDE/konsole/blob/master/src/session/Session.h)) | Nothing | Reliable. Matching a window on screen to Konsole's window numbering was not verified. |
| Alacritty | None that reports anything. Its socket accepts only `create-window`, `config` and `get-config`. ([alacritty-msg](https://github.com/alacritty/alacritty/blob/master/extra/man/alacritty-msg.1.scd)) Alacritty has no tabs or splits by design. ([README](https://github.com/alacritty/alacritty/blob/master/README.md)) | Nothing | Reliable in the usual case of one window per process, because the window then has exactly one pane. A heuristic when one process serves several windows. |
| Windows Terminal | None that reports anything. The documented `wt` command can create and move tabs and panes and move focus, but has no command that lists them or says which is selected. ([wt command line](https://learn.microsoft.com/en-us/windows/terminal/command-line-arguments)) | Nothing | Heuristic only |
| GNOME Terminal | None that reports anything. Its D-Bus interface only creates terminals and reports that a child exited. ([org.gnome.Terminal.xml](https://github.com/GNOME/gnome-terminal/blob/master/src/org.gnome.Terminal.xml)) | Nothing | Heuristic only |

**A second way to tie an agent to a pane: pane identifiers in the environment.** Several terminals put the pane's identifier into the environment of the shell they start, and child processes inherit it: `KITTY_WINDOW_ID` ([kitty glossary](https://sw.kovidgoyal.net/kitty/glossary/)), `WEZTERM_PANE` ([wezterm cli](https://wezterm.org/cli/cli/index.html)), `TMUX_PANE` ([tmux(1)](https://man.openbsd.org/tmux.1)), `KONSOLE_DBUS_SESSION` and `KONSOLE_DBUS_WINDOW` ([Konsole scripting](https://docs.kde.org/stable_kf6/en/konsole/konsole/scripting.html)), `WT_SESSION` in Windows Terminal ([ConptyConnection.cpp](https://github.com/microsoft/terminal/blob/main/src/cascadia/TerminalConnection/ConptyConnection.cpp)), `ALACRITTY_WINDOW_ID` ([Alacritty tty/unix](https://github.com/alacritty/alacritty/blob/master/alacritty_terminal/src/tty/unix/mod.rs)), `GNOME_TERMINAL_SCREEN` ([terminal-defines.hh](https://github.com/GNOME/gnome-terminal/blob/master/src/terminal-defines.hh)), and `TERM_PROGRAM=vscode` in the VS Code terminal ([VS Code shell integration](https://code.visualstudio.com/docs/terminal/shell-integration)).

AppCap can read the environment a process started with: on Linux from `/proc/<pid>/environ`, subject to a same-user style check ([proc_pid_environ(5)](https://man7.org/linux/man-pages/man5/proc_pid_environ.5.html)); on macOS through a system call that is limited to the caller's own user and leaves the environment out for processes the system marks as restricted ([xnu kern_sysctl.c](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/kern/kern_sysctl.c)). This lets AppCap start from an agent process and learn which pane it lives in, then compare with the pane the terminal reports as focused. It is reliable where the terminal can also report its focused pane by the same identifier (kitty, WezTerm, tmux, Konsole). It leads nowhere for Windows Terminal and GNOME Terminal, which set an identifier but offer no way to ask which one is selected. Read the environment of the process that is actually in the pane: a Claude Code background session or the Codex background server (Section 4.2) may carry identifiers from somewhere else.

**Shell integration adds no separate route.** Shell integration is a channel from the shell to its own terminal or editor. An outside program sees its results only through that host's interface, for example kitty's `last_reported_cmdline` ([window.py](https://github.com/kovidgoyal/kitty/blob/master/kitty/window.py)) or VS Code's command-start event, which needs shell integration and is visible only to extensions ([vscode.d.ts](https://github.com/microsoft/vscode/blob/main/src/vscode-dts/vscode.d.ts)). A shell snippet shipped by AppCap could report a command and a pane identifier, but would not learn which tab is selected; this idea was not researched.

### 4.4 tmux

tmux is a second terminal inside the terminal. It runs as a server that owns the panes; what the outer terminal shows is a tmux client. ([tmux(1)](https://man.openbsd.org/tmux.1)) Two consequences follow.

- The agent is a descendant of the tmux server, not of the terminal window's process. Walking the process tree from the terminal never reaches it.
- The foreground program on the outer terminal device is the tmux client, not the agent.

tmux can be asked directly, and the answer is reliable. ([tmux(1), FORMATS](https://man.openbsd.org/tmux.1))

- `list-clients` gives each client's `client_tty` (the outer terminal device), `client_pid`, `client_session` and `client_activity` (when the client last had activity).
- `list-panes` gives each pane's `pane_active`, `window_active`, `pane_tty` (the inner terminal device), `pane_pid` and `pane_current_command`.

The chain is then: outer pane's terminal device, to the tmux client on that device, to that client's session, to its active window and active pane, to the inner terminal device, and from there Section 4.1 again. tmux derives `pane_current_command` the same way, from the foreground process group of the pane's device. ([osdep-linux.c](https://github.com/tmux/tmux/blob/master/osdep-linux.c), [osdep-darwin.c](https://github.com/tmux/tmux/blob/master/osdep-darwin.c)) A user can run several tmux servers on different sockets with `-L` and `-S`, so AppCap has to find the right socket. ([tmux(1)](https://man.openbsd.org/tmux.1)) For live updates, a control-mode client receives notifications when the active pane or window changes. ([control mode](https://github.com/tmux/tmux/wiki/Control-Mode))

The whole chain is only as reliable as its first step, which is Section 4.3 for the outer terminal.

### 4.5 An editor's integrated terminal

From outside the editor: **heuristic only.** No documented interface lets an outside program ask VS Code or Cursor which of its terminals is showing or has focus. The shells are processes somewhere beneath the editor, and their environment says `TERM_PROGRAM=vscode` (documented for VS Code, assumed for Cursor), so AppCap can tell that an agent is running in some terminal of some editor. ([VS Code shell integration](https://code.visualstudio.com/docs/terminal/shell-integration)) It cannot tell which one the user is looking at, or even, without testing, which editor window it belongs to.

From inside the editor, through an extension: **reliable for the terminal, with a gap.** The extension interface gives `window.activeTerminal`, defined as the terminal that has focus or most recently had it, each terminal's shell `processId`, `window.state.focused` for the editor window, and events when the active terminal changes or a command starts. ([vscode.d.ts](https://github.com/microsoft/vscode/blob/main/src/vscode-dts/vscode.d.ts), [VS Code API](https://code.visualstudio.com/api/references/vscode-api)) The gap is that "has focus or most recently had it" does not say whether the keyboard is in the terminal or in the code editor at this moment.

### 4.6 What the agents expose about themselves

- **Terminal title.** Claude Code sets the tab title to a title it generates from the conversation, or to the session name once the user has named it, and puts a status mark in front of it in most terminals. The user can turn title updates off. ([terminalTitleFromRename](https://code.claude.com/docs/en/settings-reference#terminaltitlefromrename), [session status](https://code.claude.com/docs/en/terminal-config), [environment variables](https://code.claude.com/docs/en/env-vars)) Codex CLI sets the title from a configurable list that defaults to a spinner and the project name, and can also be turned off. ([Codex config reference](https://learn.chatgpt.com/docs/config-file/config-reference)) Neither documents a title with a fixed name of the agent. Matching on the title is a weak heuristic.
- **Hooks.** Both agents can run a user-configured command at points such as session start, prompt submitted, and turn finished, and pass it the session ID and working directory. ([Claude Code hooks](https://code.claude.com/docs/en/hooks), [Codex hooks](https://learn.chatgpt.com/docs/hooks)) A hook could tell AppCap "an agent session is alive here" or "the user just sent a prompt in this session". Neither agent has a hook for gaining or losing focus. Claude Code runs hooks without a controlling terminal on macOS and Linux, so a hook cannot find its pane by asking for its own terminal. Codex requires the user to review and trust a hook before it runs.
- **Focus.** Terminals can tell the program in a pane when the pane gains or loses focus, if the program asks for it. ([xterm control sequences, mode 1004](https://invisible-island.net/xterm/ctlseqs/ctlseqs.html)) Both agents document behaviour that depends on terminal focus: Codex can notify only when the terminal is unfocused, and Claude Code writes a session recap while it is unfocused. ([Codex config reference](https://learn.chatgpt.com/docs/config-file/config-reference), [Claude Code session recap](https://code.claude.com/docs/en/interactive-mode#session-recap)) So each agent can know when it has focus. Neither documents a way for another program to read that.

### 4.7 Fallbacks when the terminal offers nothing

For Windows Terminal, GNOME Terminal, and any terminal not on AppCap's list, these inferences remain. All are heuristics.

- **One pane only.** If the terminal process has a single shell beneath it, the window has one pane and there is nothing to choose.
- **One agent only.** If several panes exist but exactly one hosts an agent, treat the window as that agent's window. This identifies the agent but not whether its pane is the one showing.
- **Title.** Compare the window title with what the agent is known to write there. Weak, as described in Section 4.6.
- **Recent typing.** On Linux, reading from a terminal device updates the device file's access time, so the pane the user typed in last has the newest time. The kernel deliberately updates it at most every eight seconds. ([Linux tty_io.c, `tty_update_time`](https://github.com/torvalds/linux/blob/master/drivers/tty/tty_io.c)) Whether macOS behaves the same was not verified.
- **Accessibility tree.** Read the terminal window's accessibility tree and look for the selected tab. Not verified for any terminal.

## 5. Editor-hosted agents

The Claude Code extension (`anthropic.claude-code`) adds a chat panel to VS Code, Cursor and other editors built on VS Code, and can also open as an editor tab. ([Claude Code in VS Code](https://code.claude.com/docs/en/vs-code), [overview](https://code.claude.com/docs/en/overview)) The Codex extension (`openai.chatgpt`) adds a sidebar panel in VS Code, Cursor and Windsurf. ([Codex IDE extension](https://learn.chatgpt.com/docs/ide))

**From outside the editor: impossible to do reliably.** The panel is drawn by the editor's own process inside the editor's own window. The window system sees one window owned by one application. The only outside view into the window is the accessibility tree. Electron applications switch that tree on when they detect assistive technology; on macOS an outside tool can also switch it on by setting the `AXManualAccessibility` attribute on the application. ([Electron accessibility](https://www.electronjs.org/docs/latest/tutorial/accessibility)) AppCap could then ask which element has keyboard focus and look at what contains it. That depends on labels the extension authors chose and can change at any release, so it is a heuristic. It was not tested.

**From inside the editor, through an extension: partial.**

- The tab interface covers the editor area only. A chat opened as an editor tab appears as a tab with a webview type, and the active tab can be read. ([vscode.d.ts, `Tab` and `TabInputWebview`](https://github.com/microsoft/vscode/blob/main/src/vscode-dts/vscode.d.ts))
- Panels in the sidebar are not part of that interface. A webview panel's `active` flag and a sidebar view's `visible` flag belong to the objects held by the extension that created them; the published interface has no member through which a different extension can read them. ([vscode.d.ts, `WebviewPanel` and `WebviewView`](https://github.com/microsoft/vscode/blob/main/src/vscode-dts/vscode.d.ts))
- Cursor's own built-in agent panel is not an extension. Nothing was verified about it.

The practical position is that an editor window with an agent extension installed is one unit: AppCap can know the window is an editor, and can know an agent process exists somewhere beneath the editor application, but not which editor window it serves (Section 4.5) or whether the user's attention was on the agent panel.

## Summary of techniques

"X11" and "Wayland" mean Linux under each.

| # | Technique | macOS | Windows | X11 | Wayland | Classification |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Observe which window has focus | Yes | Yes | Yes | Per compositor; GNOME only by the untested accessibility bus | Reliable, except Wayland as noted |
| 2 | Identify a desktop agent by application identity | Bundle identifier | Executable path, package name | `WM_CLASS`, process ID | Application ID where exposed | Reliable where 1 works |
| 3 | Read the foreground process group of a terminal device | Yes | No such concept | Yes | Yes | Reliable on macOS and Linux; impossible on Windows |
| 4 | Guess the foreground program from the process tree | Yes | Yes | Yes | Yes | Heuristic; the only option on Windows |
| 5 | Recognise an agent process from a list of executables | Yes | Yes | Yes | Yes | Reliable for known layouts, heuristic otherwise |
| 6 | Ask Claude Code for its sessions (`claude agents --json`) | Yes | Yes | Yes | Yes | Documented; Claude Code only; unavailable if agent view is off; background sessions are not in the pane |
| 7 | Ask the terminal for the selected pane: Terminal.app, iTerm2, Ghostty | Yes | n/a | n/a | n/a | Reliable; needs the user's consent to Apple events; Ghostty needs 1.4.0 |
| 8 | Ask the terminal for the selected pane: WezTerm | Yes | Pane reported; tying an agent to it not verified | Yes | Yes | Reliable for the pane last focused; other background windows unresolved |
| 9 | Ask the terminal for the selected pane: kitty | Yes | n/a | Yes | Yes | Reliable only after the user enables remote control |
| 10 | Ask the terminal for the selected pane: Konsole | n/a | n/a | Yes | Yes | Reliable; matching to the on-screen window not verified |
| 11 | Ask the terminal for the selected pane: Alacritty | No interface | No interface | No interface | No interface | Not needed when one window is one process; heuristic otherwise |
| 12 | Ask the terminal for the selected pane: Windows Terminal, GNOME Terminal | n/a | No interface | No interface | No interface | No documented interface; heuristics only (accessibility tree untested) |
| 13 | Resolve through tmux (`list-clients`, `list-panes`) | Yes | Not verified (tmux runs inside WSL) | Yes | Yes | Reliable, given the outer terminal's pane |
| 14 | Tie an agent to a pane by pane identifier in its environment | Yes | Not verified | Yes | Yes | Reliable with 8, 9, 10, 13 for the process in the pane; dead end with 12 |
| 15 | Editor's integrated terminal, from outside | No interface | No interface | No interface | No interface | Heuristic |
| 16 | Editor's integrated terminal, from an extension inside the editor | Yes | Yes | Yes | Yes | Reliable for which terminal is active; not for whether it has the keyboard |
| 17 | Tell an editor-hosted agent panel from the editor, from outside | No | No | No | No | Impossible reliably; accessibility tree is a heuristic |
| 18 | Same, from an extension inside the editor | Editor tabs only | Editor tabs only | Editor tabs only | Editor tabs only | Partial; sidebar panels impossible |
| 19 | Match on the terminal title | Yes | Yes | Yes | Where title is exposed | Heuristic, weak |
| 20 | Most recently typed-in terminal device | Not verified | No | Yes, eight-second steps | Yes, eight-second steps | Heuristic |
| 21 | Agent hooks reporting session activity | Yes | Yes | Yes | Yes | Reliable for "a session is active"; says nothing about focus |
| 22 | Agent reporting its own focus | No | No | No | No | Impossible today; neither agent exposes it |
| 23 | Shell integration | Via host | Via host | Via host | Via host | No independent route; only as good as the terminal's or editor's interface |

## Consequences for the decision

This section is analysis by the author of this note, not something the sources state.

1. **Detection is per terminal.** There is no single mechanism that covers every terminal. AppCap needs a small adapter for each terminal it supports and a list of agent executables. The parts shared by all adapters are the focus history and the foreground lookup of Section 4.1.
2. **The focus history can stay at window level, with the pane resolved at the trigger.** A window's selected pane does not normally change while the window is in the background (a script or a second tmux client can change it). Where the terminal reports the selected pane of each window (Terminal.app, iTerm2, Ghostty, kitty, Konsole), AppCap can record only which windows had focus, and at the trigger walk that list and ask each terminal window which pane is selected now and what runs there. This avoids tracking tab switches. It does not work for background windows in WezTerm beyond the last focused one, or at all where nothing reports the pane. It also has a blind spot: if the user worked with an agent in one tab, then switched to a plain shell tab in the same window before leaving, the window no longer shows the agent and AppCap would pass over it.
3. **macOS, the first platform to build, is the best covered.** Terminal.app, iTerm2 and Ghostty (1.4.0 and later) all answer through Apple events. The cost is one consent prompt per terminal application, on top of the Accessibility permission.
4. **Windows is the weakest platform for terminal agents.** Its default terminal has no interface, the system has no foreground process group, and an agent inside WSL is out of sight of the Windows process list.
5. **Linux depends on the desktop.** X11 is fine. On Wayland, wlroots-based compositors and Sway are fine, KDE needs a KWin script, and GNOME needs a shell extension unless the accessibility bus proves good enough. GNOME is the default desktop of the largest distributions, so this is the main Linux risk.
6. **Editor-hosted agents are window-level.** AppCap can treat "an editor window, when an agent process runs beneath that editor" as the agent. It cannot do better without an editor extension, which would help with the integrated terminal and editor tabs but not sidebar panels.

## Tension with the map's standing constraints

Nothing here contradicts ADR 0001: every technique is a conversation with another program on the same machine (Apple events, D-Bus, local sockets, running a command), which the ADR says is not a network connection. Two cautions: kitty's remote control can listen on a TCP address as well as a UNIX socket, and only the latter is plainly outside the question ([kitty.conf, `listen_on`](https://sw.kovidgoyal.net/kitty/conf/)); and running `claude agents --json` starts the agent's own program, whose network behaviour is the agent's and was not examined.

No constraint is contradicted outright. Three points are under strain.

- **"The receiving agent is the one the user most recently had focused", with v1 done only when all three platforms work.** The rule can be followed exactly only where focus is observable and something reports which pane is selected. No documented interface reports the pane in Windows Terminal (the usual Windows terminal) or GNOME Terminal (Section 4.3), or tells an editor's sidebar panel from the editor (Section 5). On GNOME under Wayland even window focus has only the untested accessibility-bus route (Section 2). For those cases v1 must accept a guess, add a helper inside the host, or define a different rule.
- **"Delivery places the capture in the agent's input unsent", through one general path.** This is a dependency on detection more than a conflict. Bringing a window to the front puts delivery in whatever pane is selected. Where AppCap has only guessed that the window holds an agent ("one agent only", Section 4.7), the selected pane may be a shell, and pasting multi-line text into a shell can run it, depending on how the paste is handled. Paste handling and selecting a pane from outside were not researched here.
- **"Per-agent plugins or extensions" are out of scope.** (This is in the map's "Out of scope" list, not its Notes.) It plainly covers a hook that AppCap configures in an agent. It is unclear whether it covers helpers that belong to an editor or a desktop rather than to an agent (a VS Code extension, a GNOME Shell extension, a KWin script), or calling Claude Code's own command. Without the helpers, the editor's integrated terminal stays a heuristic, KDE has no focus source that was found, and GNOME has only the accessibility bus. An editor extension would not rescue sidebar panels either way.

## Rust crates

Versions are the latest shown on docs.rs on 2026-12-21.

| Need | Crate | Notes |
| --- | --- | --- |
| Process list, parent, executable, command line, environment | [sysinfo 0.40.5](https://docs.rs/sysinfo/latest/sysinfo/struct.Process.html) | Has `parent()`, `session_id()`, `exe()`, `cmd()`, `environ()`. Has nothing for the controlling terminal or the foreground process group, so it cannot answer Section 4.1 alone. |
| Controlling terminal and foreground group, macOS | [libproc 0.15.0](https://docs.rs/libproc/latest/libproc/bsd_info/struct.BSDInfo.html) | `BSDInfo` has `e_tdev` and `e_tpgid`. |
| Controlling terminal and foreground group, Linux | [procfs 0.18.0](https://docs.rs/procfs/latest/procfs/process/struct.Stat.html) | `Stat` has `tty_nr`, `tpgid`, `pgrp`, `session`, `ppid`. |
| Window with focus, cross-platform, by polling | [active-win-pos-rs 0.11.0](https://docs.rs/active-win-pos-rs/latest/active_win_pos_rs/), [x-win 5.8.1](https://docs.rs/crate/x-win/latest) | Both return the current window on request; neither offers change events. x-win documents Windows, macOS, X11, and GNOME on Wayland only through a GNOME Shell extension that it installs; on macOS it returns an empty title without the Screen Recording permission. |
| macOS notifications and accessibility | [objc2-app-kit 0.3.2](https://docs.rs/crate/objc2-app-kit/latest), [objc2-application-services 0.3.2](https://docs.rs/crate/objc2-application-services/latest) | Bindings; not examined in detail. |
| Windows hooks and process queries | [windows 0.101.0](https://docs.rs/crate/windows/latest) | Microsoft's bindings; not examined in detail. |
| X11 | [x11rb 0.14.0](https://docs.rs/crate/x11rb/latest) | Not examined in detail. |
| Wayland foreign-toplevel protocol | [wayland-protocols-wlr 0.3.12](https://docs.rs/crate/wayland-protocols-wlr/latest) | Not examined in detail. |
| D-Bus (Konsole, KWin) and accessibility bus | [zbus 6.8.0](https://docs.rs/crate/zbus/latest), [atspi 0.30.0](https://docs.rs/atspi/latest/atspi/) | Not examined in detail. |
| tmux | [tmux_interface 0.4.0](https://docs.rs/crate/tmux_interface/latest) | Not examined in detail; running the `tmux` command directly is the alternative. |

No crate was found that answers the whole question. The pieces above would have to be combined.

## Not verified

Nothing in this research was run; it is reading only. The following were looked for and could not be confirmed from a primary source, or were inferred and not tested.

- The short process name the kernel reports for a running Claude Code under each install method.
- Whether Codex CLI has any documented way to list its running sessions.
- Bundle identifiers, executable names, window classes and application IDs of the ChatGPT desktop app, Cursor, Windsurf, and the Claude desktop app on Linux. The Claude macOS bundle identifier comes from a secondary source.
- Whether Windows Terminal's accessibility tree exposes the selected tab well enough to use, and whether any undocumented query interface exists. Only the absence from its documented command line was established.
- How Windows Terminal hands off consoles when it is the system default terminal, and what that does to the process tree.
- That an agent inside WSL 2 is absent from the Windows process list. This is inferred from two documentation statements.
- Whether reading another process's environment works without elevation on Windows.
- How the pane identifiers that WezTerm, kitty and Konsole report relate to the window identifiers the operating system reports, when one terminal process has several windows.
- How another program installs and loads a KWin script, and how Hyprland and niri report a window's process ID.
- Whether terminals and Electron-based editors emit accessibility-bus window events on Linux without extra setup.
- Whether a terminal device's access time tracks typing on macOS.
- How VS Code arranges terminal shells beneath its processes, and whether a shell can be traced to one editor window from outside.
- Anything about Cursor's built-in agent panel.
- Ghostty on Linux, GNOME Console and Ptyxis: no query interface was found, but their sources were not read.
- Whether an agent hook's parent process is the agent process itself.
- That ordinary interactive sessions appear in `claude agents --json`, what it does when agent view is turned off, and which process runs in a pane attached to a background session.
- Where hooks and commands run, and whose environment they see, when Codex uses its background server.
- Which tab a background WezTerm window is showing, when there is more than one WezTerm window.
- Recognising an agent behind SSH or inside a container.
- COSMIC and Cinnamon (Muffin) as desktops.

## Sources

Operating systems and standards

- POSIX: [tcgetpgrp](https://pubs.opengroup.org/onlinepubs/9799919799/functions/tcgetpgrp.html), [sys/stat.h](https://pubs.opengroup.org/onlinepubs/9799919799/basedefs/sys_stat.h.html)
- Linux: [proc_pid_stat(5)](https://man7.org/linux/man-pages/man5/proc_pid_stat.5.html), [proc_pid_environ(5)](https://man7.org/linux/man-pages/man5/proc_pid_environ.5.html), [drivers/tty/tty_io.c](https://github.com/torvalds/linux/blob/master/drivers/tty/tty_io.c)
- macOS kernel: [proc_info.h](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/sys/proc_info.h), [proc_info.c](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/kern/proc_info.c), [kern_sysctl.c](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/kern/kern_sysctl.c)
- Apple: [didActivateApplicationNotification](https://developer.apple.com/documentation/appkit/nsworkspace/didactivateapplicationnotification), [NSRunningApplication.bundleIdentifier](https://developer.apple.com/documentation/appkit/nsrunningapplication/bundleidentifier), [AXObserverAddNotification](https://developer.apple.com/documentation/applicationservices/1462089-axobserveraddnotification), [AXIsProcessTrustedWithOptions](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions), [kAXFocusedWindowChangedNotification](https://developer.apple.com/documentation/applicationservices/kaxfocusedwindowchangednotification), [NSAppleEventsUsageDescription](https://developer.apple.com/documentation/bundleresources/information-property-list/nsappleeventsusagedescription)
- Microsoft: [SetWinEventHook](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setwineventhook), [event constants](https://learn.microsoft.com/en-us/windows/win32/winauto/event-constants), [GetWindowThreadProcessId](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getwindowthreadprocessid), [QueryFullProcessImageNameW](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-queryfullprocessimagenamew), [PROCESSENTRY32](https://learn.microsoft.com/en-us/windows/win32/api/tlhelp32/ns-tlhelp32-processentry32), [GetConsoleProcessList](https://learn.microsoft.com/en-us/windows/console/getconsoleprocesslist), [AttachConsole](https://learn.microsoft.com/en-us/windows/console/attachconsole), [Creating a pseudoconsole session](https://learn.microsoft.com/en-us/windows/console/creating-a-pseudoconsole-session), [Comparing WSL versions](https://learn.microsoft.com/en-us/windows/wsl/compare-versions)
- X11 and Wayland: [EWMH](https://specifications.freedesktop.org/wm-spec/latest/), [ICCCM](https://www.x.org/releases/X11R7.6/doc/xorg-docs/specs/ICCCM/icccm.html), [xdg-shell](https://wayland.app/protocols/xdg-shell), [wlr-foreign-toplevel-management](https://wayland.app/protocols/wlr-foreign-toplevel-management-unstable-v1), [ext-foreign-toplevel-list](https://wayland.app/protocols/ext-foreign-toplevel-list-v1)
- Desktops: [GNOME Shell introspect.js](https://github.com/GNOME/gnome-shell/blob/main/js/misc/introspect.js), [GNOME Shell util.js](https://github.com/GNOME/gnome-shell/blob/main/js/misc/util.js), [KWin scripting API](https://develop.kde.org/docs/plasma/kwin/api/), [sway-ipc(7)](https://github.com/swaywm/sway/blob/master/sway/sway-ipc.7.scd), [Hyprland IPC](https://wiki.hypr.land/IPC/), [niri IPC](https://niri-wm.github.io/niri/IPC.html)
- [xterm control sequences](https://invisible-island.net/xterm/ctlseqs/ctlseqs.html)

Terminals

- Terminal.app: scripting definition inside the application, macOS 26.4 (no web page)
- iTerm2: [scripting](https://iterm2.com/documentation-scripting.html), [variables](https://iterm2.com/documentation-variables.html), [focus API](https://iterm2.com/python-api/focus.html), [API security](https://iterm2.com/python-api-auth.html)
- Ghostty: [AppleScript](https://ghostty.org/docs/features/applescript), [Ghostty.sdef 1.3.1](https://github.com/ghostty-org/ghostty/blob/v1.3.1/macos/Ghostty.sdef), [Ghostty.sdef 1.4.0](https://github.com/ghostty-org/ghostty/blob/v1.4.0/macos/Ghostty.sdef)
- WezTerm: [cli](https://wezterm.org/cli/cli/index.html), [cli list](https://wezterm.org/cli/cli/list.html), [list.rs](https://github.com/wezterm/wezterm/blob/main/wezterm/src/cli/list.rs), [cli list-clients](https://wezterm.org/cli/cli/list-clients.html), [get_foreground_process_info](https://wezterm.org/config/lua/pane/get_foreground_process_info.html)
- kitty: [remote control](https://sw.kovidgoyal.net/kitty/remote-control/), [kitty.conf](https://sw.kovidgoyal.net/kitty/conf/), [glossary](https://sw.kovidgoyal.net/kitty/glossary/), [window.py](https://github.com/kovidgoyal/kitty/blob/master/kitty/window.py), [boss.py](https://github.com/kovidgoyal/kitty/blob/master/kitty/boss.py), [quickstart](https://sw.kovidgoyal.net/kitty/quickstart/), [child.py](https://github.com/kovidgoyal/kitty/blob/master/kitty/child.py)
- Alacritty: [alacritty-msg](https://github.com/alacritty/alacritty/blob/master/extra/man/alacritty-msg.1.scd), [README](https://github.com/alacritty/alacritty/blob/master/README.md), [tty/unix/mod.rs](https://github.com/alacritty/alacritty/blob/master/alacritty_terminal/src/tty/unix/mod.rs)
- Windows Terminal: [command line arguments](https://learn.microsoft.com/en-us/windows/terminal/command-line-arguments), [ConptyConnection.cpp](https://github.com/microsoft/terminal/blob/main/src/cascadia/TerminalConnection/ConptyConnection.cpp)
- GNOME Terminal: [org.gnome.Terminal.xml](https://github.com/GNOME/gnome-terminal/blob/master/src/org.gnome.Terminal.xml), [terminal-defines.hh](https://github.com/GNOME/gnome-terminal/blob/master/src/terminal-defines.hh)
- Konsole: [scripting](https://docs.kde.org/stable_kf6/en/konsole/konsole/scripting.html), [Session.h](https://github.com/KDE/konsole/blob/master/src/session/Session.h), [ViewManager.h](https://github.com/KDE/konsole/blob/master/src/ViewManager.h)
- tmux: [tmux(1)](https://man.openbsd.org/tmux.1), [control mode](https://github.com/tmux/tmux/wiki/Control-Mode), [osdep-linux.c](https://github.com/tmux/tmux/blob/master/osdep-linux.c), [osdep-darwin.c](https://github.com/tmux/tmux/blob/master/osdep-darwin.c)

Editors

- VS Code: [API reference](https://code.visualstudio.com/api/references/vscode-api), [vscode.d.ts](https://github.com/microsoft/vscode/blob/main/src/vscode-dts/vscode.d.ts), [shell integration](https://code.visualstudio.com/docs/terminal/shell-integration)
- Electron: [accessibility](https://www.electronjs.org/docs/latest/tutorial/accessibility)

Agents

- Claude Code: [overview](https://code.claude.com/docs/en/overview), [environment variables](https://code.claude.com/docs/en/env-vars), [hooks](https://code.claude.com/docs/en/hooks), [terminal configuration](https://code.claude.com/docs/en/terminal-config), [settings reference](https://code.claude.com/docs/en/settings-reference#terminaltitlefromrename), [agent view](https://code.claude.com/docs/en/agent-view#list-sessions-as-json), [setup](https://code.claude.com/docs/en/setup#custom-launchers), [troubleshoot install](https://code.claude.com/docs/en/troubleshoot-install), [VS Code](https://code.claude.com/docs/en/vs-code), [desktop on Linux](https://code.claude.com/docs/en/desktop-linux), [sessions](https://code.claude.com/docs/en/sessions#name-your-sessions), [session recap](https://code.claude.com/docs/en/interactive-mode#session-recap), [admin setup](https://code.claude.com/docs/en/admin-setup#wsl-sessions-in-claude-code-desktop)
- Codex: [config reference](https://learn.chatgpt.com/docs/config-file/config-reference), [hooks](https://learn.chatgpt.com/docs/hooks), [IDE extension](https://learn.chatgpt.com/docs/ide), [codex.js](https://github.com/openai/codex/blob/main/codex-cli/bin/codex.js), [commands](https://learn.chatgpt.com/docs/developer-commands), [app server](https://learn.chatgpt.com/docs/app-server), [features](https://github.com/openai/codex/blob/rust-v0.179.0/codex-rs/features/src/lib.rs), [startup](https://github.com/openai/codex/blob/rust-v0.179.0/codex-rs/tui/src/startup_orchestration.rs), [daemon policy](https://github.com/openai/codex/blob/rust-v0.179.0/codex-rs/tui/src/daemon_startup.rs), [Appshots](https://learn.chatgpt.com/codex/appshots)
