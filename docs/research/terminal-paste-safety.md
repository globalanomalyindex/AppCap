# How can a paste into a terminal be kept from running as commands?

Research for [issue #24](https://github.com/globalanomalyindex/AppCap/issues/24). Checked on 2026-12-22 by reading documentation and source code. No test programs were run and no terminal was experimented on, so everything here describes what the sources say and not what was observed.

It builds on two earlier findings: [how agents take input](https://github.com/globalanomalyindex/AppCap/blob/research/agent-input-paths/docs/research/agent-input-paths.md) (pasted text is the only input that reaches every agent) and [how to detect which agent is in a window](https://github.com/globalanomalyindex/AppCap/blob/research/agent-window-detection/docs/research/agent-window-detection.md).

## Short answer

A capture includes window text taken from arbitrary apps and web pages. If that text is pasted into a terminal as it is, a line break in it can press Enter, and the text can then run as commands.

1. **No terminal setting or prior check makes a multi-line paste safe in general.** The protection that exists, bracketed paste, works only while the program that is reading has switched it on. Of the terminal programs examined, only tmux was found to let an outside program ask whether it is on ([tmux format][tmux-format]).
2. **The dependable protection is in what AppCap pastes.** A single line with no control characters cannot press Enter, whether or not bracketed paste is on. The recommended shape is one short line, written entirely by AppCap, that names files holding the screenshot, the window text and the app context. No text taken from the captured window goes into the line.
3. **A single line is not enough by itself.** A program that acts on single keystrokes (a yes/no prompt, a permission dialog, an editor's command mode) can still react to it, and a line that starts with `!` turns [Claude Code][cc-interactive] and [Codex CLI][codex-shellprefix] into shell-command mode. So AppCap should also confirm that the program in the receiving pane is a known agent, immediately before pasting.
4. **If window text must be pasted inline**, require all three of: the foreground program is a known agent; AppCap has removed the control characters itself; and bracketed paste is known to be on. Outside tmux the third condition cannot be checked, only assumed from which agent it is.
5. **Never use a terminal's "send text" or "type this" interface.** Several of them execute what they are given (details below).

## Terms

- A **paste** puts text into a program in one operation. A **terminal** is the window program (for example iTerm2 or Windows Terminal). The program running inside it, such as a shell or a coding agent, receives the pasted text as if it were keyboard input.
- A **shell** is a command interpreter: zsh, bash, fish, PowerShell or cmd.
- **Bracketed paste** (also called DEC private mode 2004) is a convention. A program writes the sequence `ESC [ ? 2004 h` to ask for it, and the terminal then puts `ESC [ 200 ~` before pasted text and `ESC [ 201 ~` after it ([xterm control sequences][xterm]). The second one is the **end marker**. A program that understands the markers can treat everything between them as text rather than as key presses. The terminal does not enforce anything; the program does.
- A **control character** is a non-printing character such as Escape (`ESC`), carriage return (`CR`, what the Enter key sends), line feed (`LF`) or Ctrl+C. Those numbered U+0000 to U+001F are the **C0** set, U+007F is `DEL`, and U+0080 to U+009F are the **C1** set.
- An **agent**, a **capture** and **delivery** have the meanings in the project's `GLOSSARY.md`. Delivery places the capture in the agent's input unsent.

## Ways pasted text can run

**The reading program has not asked for bracketed paste.** Terminals then send each line break as Enter. Apple warns that a pasted return character makes Terminal run the command immediately ([Apple][apple-paste]). A Windows console program reading in line mode receives its input when a carriage return arrives ([SetConsoleMode][ms-consolemode]). Unix terminals normally translate `CR` to a newline, which ends the line ([POSIX][posix-tty]).

**The mode is off because a command is running.** GNU Readline (bash's line editor) switches bracketed paste on while it reads a line and off again before the command runs ([rltty.c][rl-rltty]). zsh enables it only while its line editor is active ([zsh parameter docs][zsh-params]). fish disables it around commands ([tty_handoff.rs][fish-tty]). Text pasted while a command is busy is therefore unmarked, waits in the input queue, and can be read by the shell afterwards as ordinary typing.

**The terminal's idea of the mode is wrong.** A program that exits without switching the mode off leaves the terminal adding markers that the next program may not understand. Windows Terminal's source notes this case ([TerminalPage.cpp][wt-page]). Claude Code's [changelog][cc-changelog] records bugs in both directions: the mode left on after a suspended session was killed (fixed in 2.1.238) or after `claude logs` exited (2.1.248), and multi-line pastes sent line by line after the mode was reset mid-session (2.1.282) or when a slow connection interrupted the paste (2.1.339).

**tmux sits in between.** tmux is a terminal multiplexer: it runs inside a terminal and holds its own panes. It switches bracketed paste on in the outer terminal whenever that terminal supports it, regardless of what the program in the pane asked for ([tty.c][tmux-tty]). It passes the markers to the pane only if the pane asked ([input-keys.c][tmux-inputkeys]), while the pasted content itself is written through unchanged ([server-client.c][tmux-serverclient], [window.c][tmux-window]). So a pane running a program without bracketed paste receives raw line breaks, and the outer terminal, believing the paste is bracketed, shows no warning.

**Control characters act even inside the markers.** When the reading program leaves signal handling on (as an ordinary running command does), Ctrl+C, Ctrl+Z and Ctrl+\ send a signal to it and by default discard the input queued so far ([POSIX][posix-tty]). Whatever follows in the paste is then read by whoever comes next. A [WezTerm issue][wez-8455] reports exactly this: a Ctrl+C inside a bracketed paste, after which Bash ran the following text.

**Text can end the paste early.** If the pasted text itself contains the end marker and the terminal does not remove it, the program believes the paste is over and reads the rest as typing.

**The program reads single keys.** Yes/no prompts, menus, permission dialogs and editor command modes act on individual characters. In bash's vi command mode, Readline binds the paste markers only for the emacs and vi insert keymaps ([readline.c][rl-readline]).

**The interface types instead of pasting.** These send text to a terminal session without the protection of a paste:

| Interface | What it does |
| --- | --- |
| Terminal.app AppleScript `do script` | Its scripting dictionary describes it as running a script or command. (The dictionary ships inside macOS at `Terminal.app/Contents/Resources/Terminal.sdef`; no web copy was found.) |
| iTerm2 AppleScript `write text` | Sends raw text and by default appends a carriage return ([dictionary][it-sdef], [source][it-scripting]). |
| `wezterm cli send-text --no-paste` | Writes raw text. Without the flag it pastes ([send_text.rs][wez-sendtext]). |
| `kitten @ send-text` | Bracketing is off unless `--bracketed-paste` is given ([send_text.py][kitty-sendtext]). |
| Konsole D-Bus `sendText`, `runCommand` | Send raw text; refused unless a security-sensitive setting is turned on, which is off by default ([Session.cpp][ko-session], [konsole.kcfg][ko-kcfg]). |
| tmux `send-keys`, or `paste-buffer` without `-p` | No bracketing. `paste-buffer` also turns line feeds into carriage returns unless `-r` or `-s` is given ([cmd-paste-buffer.c][tmux-paste]). |
| VS Code extension `Terminal.sendText` | Executes by default and does not bracket ([API][vsc-api], [source][vsc-instance]). |
| Ghostty AppleScript `input text` | Described as input "as if it was pasted" ([dictionary][gh-sdef]) and it does bracket when the mode is on, but it goes through a path that skips Ghostty's paste protection ([command][gh-inputtext], [surface][gh-swift], [Surface.zig][gh-surface]). |

## Terminals

"Warns" means a confirmation dialog for a multi-line paste with default settings. "State" means whether an outside program can learn, before pasting, that bracketed paste is on.

| Terminal (version read) | How an outside program makes it paste | Honours bracketed paste | State readable beforehand | Warns about multi-line paste |
| --- | --- | --- | --- | --- |
| Apple Terminal (closed source) | Press Cmd+V ([shortcuts][apple-keys]) | Yes ([Apple security note][apple-cve]) | None found | No multi-line warning documented. macOS 26.4 and later may warn based on where the text was copied from ([Apple][apple-protect]) |
| iTerm2 (development branch) | Press Cmd+V, or call the built-in function `iterm2.paste` ([source][it-builtin]) | Yes; a profile setting can turn it off ([source][it-session]) | None found ([variables][it-vars]) | Only at a shell prompt detected by shell integration ([source][it-paste]) |
| Ghostty 1.4.0 | Press Cmd+V (macOS) or Ctrl+Shift+V (Linux) ([Config.zig][gh-config]) | Yes ([paste.zig][gh-paste]) | None found ([dictionary][gh-sdef]) | Yes when bracketed paste is off, or the text holds the end marker ([Surface.zig][gh-surface]) |
| kitty 0.51.1 | Press Ctrl+Shift+V or Cmd+V ([source][kitty-def]), or `kitten @ send-text --bracketed-paste=auto` (remote control is off by default) | Yes ([window.py][kitty-window]) | Not reported by `kitten @ ls` ([window.py][kitty-window]). `auto` applies it at write time but sends raw text if it is off ([send_text.py][kitty-sendtext]) | Yes when bracketed paste is off, or the text holds control codes ([window.py][kitty-window]) |
| WezTerm (development branch) | Press Cmd+V or Ctrl+Shift+V ([keys][wez-keys]), or `wezterm cli send-text` | Yes ([source][wez-state]) | None found. `send-text` applies it at write time but sends raw text if it is off | No ([open feature request][wez-2900]) |
| Alacritty (development branch) | Press Cmd+V or Ctrl+Shift+V ([bindings][al-bind]) | Yes ([event.rs][al-event]) | None found | No ([event.rs][al-event]) |
| Windows Terminal 1.25 | Press Ctrl+V, Ctrl+Shift+V or Shift+Insert ([defaults][wt-defaults]) | Yes ([ControlCore.cpp][wt-core]) | None found | Yes when bracketed paste is off; also for any paste over 5 KiB ([TerminalPage.cpp][wt-page], [settings][wt-settings]) |
| Windows console host (the older console window) | Keystroke or mouse (not researched) | Only if the program turned on both virtual-terminal input and the mode ([Clipboard.cpp][conhost]) | None found | No dialog in its paste code ([Clipboard.cpp][conhost]) |
| GNOME Terminal (VTE library, development branch) | Press Ctrl+Shift+V ([default][gt-schema]) | Yes ([pastify.cc][vte-pastify]) | None found | None found |
| Konsole (development branch) | Press Ctrl+Shift+V or Shift+Insert ([source][ko-controller]) | Yes ([TerminalDisplay.cpp][ko-display]) | None found | No multi-line warning; asks about control characters and pastes over 8,000 characters ([source][ko-display]) |
| VS Code terminal 1.151.1 | Press Cmd+V or Ctrl+V; Ctrl+Shift+V on Linux ([source][vsc-contrib]) | Yes, unless the `ignoreBracketedPasteMode` setting is on ([source][vsc-instance], [xterm.js][xtermjs]) | None found | Yes when bracketed paste is off; the dialog is modal ([source][vsc-clip], [setting][vsc-config]) |
| tmux 3.8a (inside any of the above) | `load-buffer`, then `paste-buffer -p` ([manual][tmux-man]) | Yes, if the pane asked ([source][tmux-paste]) | **Yes:** `#{bracket_paste_flag}`, added in 3.7 ([CHANGES][tmux-changes], [format.c][tmux-format]) | No ([source][tmux-paste]) |

For terminals marked "development branch", the code read is the current main branch at a fixed commit, which may differ from the latest release. "None found" means a search of the documentation and source turned up no such feature; it is not proof that none exists. Warp, Tabby, Hyper, the JetBrains and Zed terminals, and GNU screen were not examined.

## Programs that receive the paste

### Shells

| Shell | Bracketed paste | What a multi-line paste does |
| --- | --- | --- |
| zsh (the macOS default since 10.15, [Apple][apple-zsh]) | On by default while editing, in emacs and vi modes ([NEWS][zsh-news], [keymaps][zsh-keymap], [params][zsh-params]) | Inserted into the command line, not run ([zle_misc.c][zsh-misc]) |
| bash with Readline 8.1 or later | On by default ([manual][rl-manual], [changes][rl-changes]); not on terminals Readline treats as dumb | Inserted, not run ([kill.c][rl-kill]); vi command mode is not covered ([readline.c][rl-readline]) |
| bash with Readline 7.0 to 8.0 | Available but off by default ([changes][rl-changes]) | Each complete line runs |
| `/bin/bash` on macOS (bash 3.2, [Apple source][apple-bash]) | None; the feature arrived in Readline 7.0 ([changes][rl-changes]) | Each complete line runs |
| fish 4.10.0 | On ([tty_handoff.rs][fish-tty]) | Inserted, with control characters removed ([reader][fish-input], [paste function][fish-paste]) |
| PowerShell with PSReadLine | No. Support is an [open request][psrl-1471], and no source file contains the sequences | A terminal paste arrives as typed keys, so each complete line runs ([AcceptLine][psrl-basic]). PSReadLine's own Ctrl+V command inserts safely ([KillYank.cs][psrl-killyank]), but Windows Terminal takes Ctrl+V for itself ([defaults][wt-userdefaults]) |
| cmd | Assumed none; no Microsoft documentation was found either way | Each line runs |

Even where a shell inserts the paste without running it, the text now sits on a command line, and the user's next Enter runs all of it.

### Agents

| Agent | How bracketed paste is enabled |
| --- | --- |
| Codex CLI 0.179.0 | Enables it when setting up the terminal ([tui.rs][codex-tui]). On Windows it reads console input records instead of escape sequences ([tui.rs][codex-tui], [windows_console.rs][codex-winconsole]) and also guesses that a burst of fast keys is a paste ([paste_burst.rs][codex-burst]) |
| Claude Code (closed source) | Its [changelog][cc-changelog] shows that it relies on bracketed paste and copes with terminals without it. No documentation says exactly when it enables it |
| Gemini CLI | Always enables it ([source][gemini-cap]); also treats a very fast Enter as a line break for terminals that paste without markers ([source][gemini-keys]) |
| aider | Built on prompt_toolkit ([io.py][aider-io]), which enables it while reading ([renderer][ptk-renderer], [output][ptk-vt100]) |
| opencode | Built on opentui, which has code to enable it during terminal setup ([source][opentui-terminal]). The exact conditions were not traced |

Paste handling inside agents matters for two more reasons.

- **A leading `!` changes the meaning of the paste.** Claude Code [documents][cc-interactive] that pasting text starting with `!` into an empty prompt enters shell mode. Codex does the same when the pasted text is inserted at the start of the input ([paste_input.rs][codex-shellprefix]). In shell mode the next Enter runs the text as a command. Anything AppCap pastes must not start with `!`.
- **Permission prompts.** Claude Code has fixed bugs where pasted text was lost behind a permission prompt (2.1.339 for the terminal; 2.1.349 for the VS Code extension, where the following Enter approved the request) ([changelog][cc-changelog]). In Codex's source, the approval overlay has no paste handler and the default handler ignores pastes ([view trait][codex-view]).

## Which combinations are safe

| Situation | Verdict |
| --- | --- |
| One line, no control characters, not starting with `!`, known agent in the foreground | **Safe** from running. The agent's own dialogs remain: the text could be lost at one, and an agent that receives the paste as unmarked keystrokes (possible for Codex on Windows) could act on single characters |
| One line, no control characters, shell at its prompt | Does not run on its own. It stays on the command line, and the user's next Enter would try to run it |
| One line, no control characters, a program reading single keys | **Not safe**: individual characters can be acted on |
| Cleaned multi-line text, tmux, flag is 1, known agent in the foreground | Safe from running, apart from the moment between the check and the paste |
| Cleaned multi-line text, known agent in the foreground, no tmux | Relies on the agent having the mode on. Likely but cannot be checked |
| Multi-line text, zsh, fish or bash 8.1+ at the prompt | Inserted, not run, but **not safe** to leave there: the next Enter runs it |
| Multi-line text, bash 3.2, PowerShell or cmd | **Unsafe**: lines run, unless the terminal's warning stops the paste |
| Multi-line text while a command is running | **Unsafe** |
| Multi-line text into tmux where the pane has not asked for bracketed paste | **Unsafe**, and the outer terminal does not warn |
| Multi-line text, foreground program unknown (for example over SSH, or in Windows terminals) | **Unsafe** |
| Any "send text" or "type" interface with multi-line text | **Unsafe** |

A terminal's warning dialog is not protection AppCap can rely on: it can be switched off, and most terminals show none when bracketed paste is on. It is also an obstacle to delivery, because it interrupts the paste. AppCap should never dismiss one by pressing Enter, which would accept the paste.

## The end marker and other control characters

Terminals differ a great deal in what they remove, so AppCap cannot rely on them.

| Terminal | What it does to pasted text |
| --- | --- |
| GNOME Terminal (VTE) | Makes C0 controls (other than NUL, tab, CR, LF) and `DEL` visible symbols and replaces C1, which neutralises the end marker ([pastify.cc][vte-pastify]) |
| Windows Terminal | Removes C0 controls other than tab, LF, CR, plus `DEL` and C1 ([utils.cpp][wt-utils], [ControlCore.cpp][wt-core]) |
| Windows console host | In bracketed paste, removes only `ESC` ([Clipboard.cpp][conhost]) |
| Ghostty | Replaces a list of C0 controls, including `ESC` and Ctrl+C, and `DEL` with spaces; leaves C1 ([paste.zig][gh-paste]) |
| iTerm2 | Removes C0 controls other than tab, LF, form feed, CR; leaves `DEL` and C1 ([source][it-paste]) |
| kitty | In bracketed paste, removes the end marker in both its forms, repeatedly ([utils.py][kitty-utils]); asks before pasting control codes ([window.py][kitty-window]) |
| WezTerm | Removes the two markers in a single pass and nothing else ([source][wez-state]). Open reports say the single pass can be got round ([issue 7784][wez-7784]) and that Ctrl+C passes ([issue 8455][wez-8455]) |
| Alacritty | In bracketed paste, removes only `ESC` and Ctrl+C ([event.rs][al-event]) |
| Konsole | In bracketed paste, removes only `ESC`; offers to strip other control characters in a dialog the user can silence ([source][ko-display]) |
| VS Code (xterm.js) | In bracketed paste, replaces `ESC` with a visible symbol; other controls pass. Unbracketed text is not cleaned ([Clipboard.ts][xtermjs]) |
| tmux `paste-buffer` | By default makes `ESC` and most control characters visible text; lets backspace, bell, CR, LF, tab and C1 through. `-S` (3.7+) turns this off ([source][tmux-paste], [vis.c][tmux-vis], [utf8.c][tmux-utf8]) |
| Apple Terminal | Not known. A 2018 [security fix][apple-cve] addressed command injection in its bracketed paste handling |

**Recommended cleaning, done by AppCap before anything reaches the clipboard or a paste buffer** (this is a design proposal, not a sourced fact):

1. Turn `CR LF`, `CR` and the Unicode separators U+2028 and U+2029 into `LF`.
2. Remove every C0 control except `LF` and tab, then remove `DEL` and all C1 controls. Removing `ESC` and U+009B takes away both forms of the end marker without any pattern matching.
3. For a single-line paste, also remove `LF` and tab (tab can trigger completion in a shell).
4. Start the pasted text with a fixed word of AppCap's own, so that it never starts with `!` or with `/`. A file path on macOS or Linux starts with `/`, which agents also use to introduce their [own commands][cc-interactive].
5. In the single-line form, avoid characters that a shell interprets (`;`, `&`, `|`, `$`, `<`, `>`, parentheses, quotes and backquotes), so that the line fails harmlessly if it ever reaches a shell and is entered.

Invisible Unicode such as zero-width and direction-changing characters cannot press Enter, but it can hide instructions from the person reading the input. Claude Code [removes such characters][cc-interactive] when the prompt is sent. This matters for the text files too, because an agent reading them treats their content as material: window text should be labelled as captured content and not as instructions.

## The check to make before pasting

This is a proposed procedure that follows from the findings above.

1. **Find the receiving pane and its foreground program** using the methods in the [detection research](https://github.com/globalanomalyindex/AppCap/blob/research/agent-window-detection/docs/research/agent-window-detection.md). If it is not a known agent, do not paste. Keep the capture available and tell the user.
2. **In tmux, also read `#{bracket_paste_flag}`** for that pane. If it is not 1, send only the single-line form, or nothing. Read `#{pane_in_mode}` too: tmux discards a terminal paste into a pane that is in copy mode ([window.c][tmux-window]).
3. **Build the text** as described above: by default one line, written by AppCap, naming the files.
4. **Use a paste operation**, never a typing interface, and **never send Enter**.
5. **Check focus and the foreground program again immediately before the keystroke.** A small window remains in which either can change; no interface examined offers "paste only if this program is still in front".

Where step 1 cannot be done (Windows terminals that do not report the pane, remote sessions, containers), only the single-line form keeps the promise that AppCap never sends anything, and even it can reach a program that reads single keys.

## What could not be verified

- Nothing was tested by running it.
- Apple Terminal is closed source: what it filters today and whether anything can read its bracketed paste state are unknown.
- Claude Code is closed source: exactly when it enables bracketed paste, what it does with an embedded end marker, and how it treats a paste in vim NORMAL mode or at every kind of dialog are unknown.
- That cmd never asks for bracketed paste is an assumption.
- Whether Codex on Windows ever receives a marked paste, given how it reads input, and whether an unmarked burst of keys could answer one of its approval prompts.
- What the bash vi command mode does with the unhandled markers.
- Whether an agent that opens an external editor still looks like the agent to the foreground-program check.
- The library versions that opencode and aider actually ship (current library source was read).
- "None found" entries in the tables are the result of searching, not proof of absence.

## Questions this raises

1. **Should delivery to a terminal agent paste only a one-line reference to files, never the window text itself?** This research points that way. It would mean a capture reaches the agent as files it then reads, which needs a decision on whether that still counts as delivering the capture as one unit into the agent's input.
2. **Do agents reliably act on such a line?** Claude Code and Codex attach an image when its path is pasted (see the input-path research). It is not established here that a line with a leading word, naming both a screenshot and a text file, does the same, or that reading files outside the project folder does not raise a permission prompt.
3. **What should AppCap do when it cannot confirm the foreground program**, in particular on Windows and over SSH: refuse and leave the capture on the clipboard, or send the one-line form anyway?
4. **Where do capture files live, who can read them, and when are they deleted?** A reference-style delivery makes them necessary.

[xterm]: https://invisible-island.net/xterm/ctlseqs/ctlseqs.html
[posix-tty]: https://pubs.opengroup.org/onlinepubs/9799919799/basedefs/V1_chap11.html
[ms-consolemode]: https://learn.microsoft.com/en-us/windows/console/setconsolemode

[tmux-format]: https://github.com/tmux/tmux/blob/3.8a/format.c
[tmux-paste]: https://github.com/tmux/tmux/blob/3.8a/cmd-paste-buffer.c
[tmux-man]: https://github.com/tmux/tmux/blob/3.8a/tmux.1
[tmux-changes]: https://github.com/tmux/tmux/blob/3.8a/CHANGES
[tmux-tty]: https://github.com/tmux/tmux/blob/3.8a/tty.c
[tmux-inputkeys]: https://github.com/tmux/tmux/blob/3.8a/input-keys.c
[tmux-serverclient]: https://github.com/tmux/tmux/blob/3.8a/server-client.c
[tmux-window]: https://github.com/tmux/tmux/blob/3.8a/window.c
[tmux-vis]: https://github.com/tmux/tmux/blob/3.8a/compat/vis.c
[tmux-utf8]: https://github.com/tmux/tmux/blob/3.8a/utf8.c

[apple-paste]: https://support.apple.com/guide/terminal/copy-text-into-a-terminal-window-trml1019/mac
[apple-keys]: https://support.apple.com/guide/terminal/keyboard-shortcuts-trmlshtcts/mac
[apple-cve]: https://support.apple.com/en-us/103689
[apple-protect]: https://support.apple.com/en-lb/guide/security/sece3b202c4b/web
[apple-zsh]: https://support.apple.com/en-us/102360
[apple-bash]: https://github.com/apple-oss-distributions/bash

[rl-manual]: https://tiswww.case.edu/php/chet/readline/readline.html
[rl-changes]: https://sources.debian.org/data/main/r/readline/8.3-5/CHANGES
[rl-rltty]: https://sources.debian.org/data/main/r/readline/8.3-5/rltty.c
[rl-kill]: https://sources.debian.org/data/main/r/readline/8.3-5/kill.c
[rl-readline]: https://sources.debian.org/data/main/r/readline/8.3-5/readline.c

[zsh-news]: https://github.com/zsh-users/zsh/blob/9f2a94f1a97441a55382926b33c4ffc47bb68d7a/NEWS
[zsh-keymap]: https://github.com/zsh-users/zsh/blob/9f2a94f1a97441a55382926b33c4ffc47bb68d7a/Src/Zle/zle_keymap.c
[zsh-misc]: https://github.com/zsh-users/zsh/blob/9f2a94f1a97441a55382926b33c4ffc47bb68d7a/Src/Zle/zle_misc.c
[zsh-params]: https://github.com/zsh-users/zsh/blob/9f2a94f1a97441a55382926b33c4ffc47bb68d7a/Doc/Zsh/params.yo

[fish-tty]: https://github.com/fish-shell/fish-shell/blob/4.10.0/src/tty_handoff.rs
[fish-input]: https://github.com/fish-shell/fish-shell/blob/4.10.0/src/reader/input.rs#L72
[fish-paste]: https://github.com/fish-shell/fish-shell/blob/4.10.0/share/functions/__fish_paste.fish

[psrl-1471]: https://github.com/PowerShell/PSReadLine/issues/1471
[psrl-basic]: https://github.com/PowerShell/PSReadLine/blob/a2d143f78904f8a954f8d4b055e55ceca6939bfc/PSReadLine/BasicEditing.cs#L315
[psrl-killyank]: https://github.com/PowerShell/PSReadLine/blob/a2d143f78904f8a954f8d4b055e55ceca6939bfc/PSReadLine/KillYank.cs

[wt-defaults]: https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/cascadia/TerminalSettingsModel/defaults.json#L781
[wt-userdefaults]: https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/cascadia/TerminalSettingsModel/userDefaults.json
[wt-core]: https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/cascadia/TerminalControl/ControlCore.cpp
[wt-page]: https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/cascadia/TerminalApp/TerminalPage.cpp
[wt-settings]: https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/cascadia/TerminalSettingsModel/MTSMSettings.h
[wt-utils]: https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/types/utils.cpp
[conhost]: https://github.com/microsoft/terminal/blob/v1.25.3521.0/src/interactivity/win32/Clipboard.cpp

[it-paste]: https://github.com/gnachman/iTerm2/blob/156c65f7cf6bbf9cda886673313d3c14214c5777/sources/Pasting/iTermPasteHelper.m
[it-session]: https://github.com/gnachman/iTerm2/blob/156c65f7cf6bbf9cda886673313d3c14214c5777/sources/PTYSession/PTYSession.m
[it-scripting]: https://github.com/gnachman/iTerm2/blob/156c65f7cf6bbf9cda886673313d3c14214c5777/sources/Applescript/PTYSession+Scripting.m
[it-sdef]: https://github.com/gnachman/iTerm2/blob/156c65f7cf6bbf9cda886673313d3c14214c5777/iTerm2.sdef
[it-builtin]: https://github.com/gnachman/iTerm2/blob/156c65f7cf6bbf9cda886673313d3c14214c5777/sources/Language/BuiltInFunctions/PasteBuiltInFunction.swift
[it-vars]: https://iterm2.com/documentation-variables.html

[gh-paste]: https://github.com/ghostty-org/ghostty/blob/v1.4.0/src/input/paste.zig
[gh-config]: https://github.com/ghostty-org/ghostty/blob/v1.4.0/src/config/Config.zig#L6713
[gh-surface]: https://github.com/ghostty-org/ghostty/blob/v1.4.0/src/Surface.zig#L6264
[gh-sdef]: https://github.com/ghostty-org/ghostty/blob/v1.4.0/macos/Ghostty.sdef
[gh-inputtext]: https://github.com/ghostty-org/ghostty/blob/v1.4.0/macos/Sources/Features/AppleScript/ScriptInputTextCommand.swift#L38
[gh-swift]: https://github.com/ghostty-org/ghostty/blob/v1.4.0/macos/Sources/Ghostty/Ghostty.Surface.swift#L47

[kitty-def]: https://github.com/kovidgoyal/kitty/blob/v0.51.1/kitty/options/definition.py
[kitty-window]: https://github.com/kovidgoyal/kitty/blob/v0.51.1/kitty/window.py
[kitty-utils]: https://github.com/kovidgoyal/kitty/blob/v0.51.1/kitty/utils.py
[kitty-sendtext]: https://github.com/kovidgoyal/kitty/blob/v0.51.1/kitty/rc/send_text.py#L261

[wez-state]: https://github.com/wezterm/wezterm/blob/d3ea91de7c80dbf1d4833c1e636ca4c9efe42630/term/src/terminalstate/mod.rs#L947
[wez-sendtext]: https://github.com/wezterm/wezterm/blob/d3ea91de7c80dbf1d4833c1e636ca4c9efe42630/wezterm/src/cli/send_text.rs
[wez-keys]: https://wezterm.org/config/default-keys.html
[wez-2900]: https://github.com/wezterm/wezterm/issues/2900
[wez-7784]: https://github.com/wezterm/wezterm/issues/7784
[wez-8455]: https://github.com/wezterm/wezterm/issues/8455

[al-bind]: https://github.com/alacritty/alacritty/blob/407c3980a89f5e938d0bc3facfa2222fe0af2a79/alacritty/src/config/bindings.rs
[al-event]: https://github.com/alacritty/alacritty/blob/407c3980a89f5e938d0bc3facfa2222fe0af2a79/alacritty/src/event.rs

[vte-pastify]: https://github.com/GNOME/vte/blob/392b1a73da3a9e12fa4df978ea1c15bf543a76e7/src/pastify.cc
[gt-schema]: https://github.com/GNOME/gnome-terminal/blob/18605d5d69940fc6bf46e563bf193efadd4f7f41/src/org.gnome.Terminal.gschema.xml#L407

[ko-display]: https://github.com/KDE/konsole/blob/cc13570be7b443297f292ab0880f4ca081f2a51f/src/terminalDisplay/TerminalDisplay.cpp
[ko-controller]: https://github.com/KDE/konsole/blob/cc13570be7b443297f292ab0880f4ca081f2a51f/src/session/SessionController.cpp#L725
[ko-session]: https://github.com/KDE/konsole/blob/cc13570be7b443297f292ab0880f4ca081f2a51f/src/session/Session.cpp
[ko-kcfg]: https://github.com/KDE/konsole/blob/cc13570be7b443297f292ab0880f4ca081f2a51f/src/settings/konsole.kcfg

[vsc-contrib]: https://github.com/microsoft/vscode/blob/1.151.1/src/vs/workbench/contrib/terminalContrib/clipboard/browser/terminal.clipboard.contribution.ts
[vsc-clip]: https://github.com/microsoft/vscode/blob/1.151.1/src/vs/workbench/contrib/terminalContrib/clipboard/browser/terminalClipboard.ts
[vsc-config]: https://github.com/microsoft/vscode/blob/1.151.1/src/vs/workbench/contrib/terminal/common/terminalConfiguration.ts#L165
[vsc-instance]: https://github.com/microsoft/vscode/blob/1.151.1/src/vs/workbench/contrib/terminal/browser/terminalInstance.ts
[vsc-api]: https://github.com/microsoft/vscode/blob/1.151.1/src/vscode-dts/vscode.d.ts
[xtermjs]: https://github.com/xtermjs/xterm.js/blob/196f7bca6f8c60137c8ee7dbfdbb7859c5b2fe7b/src/browser/Clipboard.ts

[codex-tui]: https://github.com/openai/codex/blob/rust-v0.179.0/codex-rs/tui/src/tui.rs#L265
[codex-winconsole]: https://github.com/openai/codex/blob/rust-v0.179.0/codex-rs/tui/src/tui/windows_console.rs#L12
[codex-burst]: https://github.com/openai/codex/blob/rust-v0.179.0/codex-rs/tui/src/bottom_pane/paste_burst.rs
[codex-shellprefix]: https://github.com/openai/codex/blob/rust-v0.179.0/codex-rs/tui/src/bottom_pane/chat_composer/paste_input.rs#L108
[codex-view]: https://github.com/openai/codex/blob/rust-v0.179.0/codex-rs/tui/src/bottom_pane/bottom_pane_view.rs#L160
[cc-changelog]: https://github.com/anthropics/claude-code/blob/50820811acfa1bac3853e9931903fe4904eba719/CHANGELOG.md
[cc-interactive]: https://code.claude.com/docs/en/interactive-mode
[gemini-cap]: https://github.com/google-gemini/gemini-cli/blob/84cf74b131c2fce9c57d6f7aa7fff2602149b146/packages/cli/src/ui/utils/terminalCapabilityManager.ts#L326
[gemini-keys]: https://github.com/google-gemini/gemini-cli/blob/84cf74b131c2fce9c57d6f7aa7fff2602149b146/packages/cli/src/ui/contexts/KeypressContext.tsx#L228
[aider-io]: https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/io.py
[ptk-renderer]: https://github.com/prompt-toolkit/python-prompt-toolkit/blob/6c7fbc1080dd331a031a2be1f96d4ebc0421f7ea/src/prompt_toolkit/renderer.py#L607
[ptk-vt100]: https://github.com/prompt-toolkit/python-prompt-toolkit/blob/6c7fbc1080dd331a031a2be1f96d4ebc0421f7ea/src/prompt_toolkit/output/vt100.py#L608
[opentui-terminal]: https://github.com/anomalyco/opentui/blob/56d37916b2f37f72271c2b557e18b9221ef5dabd/packages/native/src/terminal.zig#L470
