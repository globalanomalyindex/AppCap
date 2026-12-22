# What Linux offers AppCap for capture, text, hotkeys and delivery, from Rust

Research for issue #5. Written 2026-12-22.

This document answers one question: which Linux interfaces and Rust crates would AppCap use for each thing it has to do, and what is impossible or needs the user's consent? Linux is not one platform, so the answers are given separately for four environments: **X11**, **GNOME on Wayland**, **KDE Plasma on Wayland**, and **wlroots-style compositors** (Sway and Hyprland).

It was produced by reading only. Sources are freedesktop.org specifications, Wayland protocol files, the source code of the compositors, portal backends, toolkits and browsers named, project documentation, and crate registry data, read on 2026-12-21 and 2026-12-22. No test program was written or run, so nothing here has been observed on a running Linux desktop. Every point a source did not settle is marked "not verified", and section 9 collects them. Source links point at the project's main branch unless a version tag appears in the link.

## Summary

- **X11 can do everything AppCap needs, with no consent prompt** (a document's file path is the one item no environment provides). It is also disappearing: GNOME 50 removed its X11 backend, and KDE Plasma 6.8 removed the X11 session.
- **Reading window text works the same way everywhere**, because it goes over the AT-SPI accessibility bus, not through the compositor. What limits it is the target app: some apps only build their accessibility tree when something switches accessibility on, and VTE-based terminals, Konsole and virtualised lists expose only what is on screen or already loaded, so there is no terminal scrollback.
- **GNOME on Wayland is the hardest environment.** It offers third parties no supported way to ask which window has focus, to capture that window without the user choosing it, or to bring another app's window to the front. A GNOME Shell extension, installed and enabled by the user, closes those gaps.
- **KDE Plasma on Wayland has a route for each need.** Up to Plasma 6.7, AppCap would have to declare the privileged interfaces it uses in its installed desktop file; from Plasma 6.8, unsandboxed programs get them without any declaration.
- **Sway and Hyprland have a route for each need** through Wayland protocols and their own IPC sockets, mostly without prompts. Per-window capture needs Sway 1.12 or later.
- **A double-modifier trigger (both Alt keys, or one key twice) is the weakest capability.** It is straightforward on X11 and possible on Hyprland. Elsewhere it needs read access to the kernel's input devices, which the user or an installer must grant.
- **The portal screenshot option that captures the active window without a picker exists in the specification but, on the date of writing, in none of the four portal backends read.**
- **A Flatpak-packaged AppCap is very unlikely to be able to read other apps' window text**, so Flatpak is not a viable way to ship AppCap as things stand.

## Terms used in this document

**AppCap's own words.** A *capture* is everything one trigger produces: a *screenshot*, the *window text* (including *off-screen text*, the part scrolled out of view) and the *app context* (app name, window title, and document path or URL where available), all for one *target window*, the window that has focus at the moment of the trigger. The *agent* is the coding agent that receives the capture. *Delivery* is placing the capture in the agent's input without sending it. These come from `GLOSSARY.md`.

**X11** is the older Linux display system. Any program connected to it can, by design, see and drive other programs' windows. **XWayland** is the compatibility server that runs X11 programs inside a Wayland session.

**Wayland** is the newer display system. A **compositor** is the program that draws the screen and manages windows under Wayland. By default a Wayland program can see only its own windows; anything more needs an extra **protocol** that the compositor chooses to offer. **Mutter** is GNOME's compositor (GNOME Shell is the program built on it), **KWin** is KDE Plasma's, and **wlroots** is a library for building compositors, used by Sway. Hyprland started on wlroots and now has its own base, but offers most of the same protocols.

**Portal.** *xdg-desktop-portal* is a D-Bus service that lets programs ask the desktop to do privileged things, usually after showing the user a dialog. Each desktop supplies its own **backend** that implements the portal's interfaces. **D-Bus** is the standard Linux message bus between programs.

**AT-SPI** is the Linux accessibility interface. An app publishes its user interface as a tree of objects on a separate accessibility bus, and another program (normally a screen reader) reads it. AppCap would be such a reader.

**Sandboxed** means running inside Flatpak or Snap with restricted access. **Unsandboxed** means installed natively, for example from a distribution package or a downloaded binary.

## 0. Environments, versions and the binding layer

### Which versions this describes

| Component | Version read | Why the version matters | Source |
| --- | --- | --- | --- |
| GNOME Shell and Mutter | 51 (released September 2026) | GNOME 49 disabled the X11 backend by default and Mutter 50 removed it | [GNOME 51](https://release.gnome.org/51/), [GNOME 49](https://release.gnome.org/49/), [Mutter NEWS](https://github.com/GNOME/mutter/blob/main/NEWS) |
| KDE Plasma and KWin | 6.8 (released 14 October 2026), with 6.2 to 6.7 compared | 6.8 dropped the X11 session and changed which clients may use privileged interfaces | [Plasma 6.8 announcement](https://kde.org/announcements/plasma/6/6.8.0/), section 1 |
| Sway | 1.12 (May 2026) | First version with capture of a single window | [Sway releases](https://github.com/swaywm/sway/releases) |
| Hyprland | 0.57.2 (November 2026) | 0.57 added a client-bindable hotkey protocol | [Hyprland releases](https://github.com/hyprwm/Hyprland/releases) |
| xdg-desktop-portal | 1.22 | 1.22 added a window target to the Screenshot portal | [portal releases](https://github.com/flatpak/xdg-desktop-portal/releases) |

Many users run older versions than these. Where a capability depends on a version, the section says so. Which versions specific distributions ship was not checked.

### Rust crates used as the base layer

| Crate | Version (date) | Licence | What AppCap would use it for |
| --- | --- | --- | --- |
| [`x11rb`](https://crates.io/crates/x11rb) | 0.14.0 (2026-07-16) | MIT or Apache-2.0 | The whole X11 protocol, including the XInput, XTEST, Composite and XFixes extensions |
| [`wayland-client`](https://crates.io/crates/wayland-client), [`wayland-protocols`](https://crates.io/crates/wayland-protocols) | 0.31.15, 0.32.13 (2026) | MIT | Wayland client and the standard protocols |
| [`wayland-protocols-wlr`](https://crates.io/crates/wayland-protocols-wlr), [`wayland-protocols-plasma`](https://crates.io/crates/wayland-protocols-plasma) | 0.3.12 (2026-03-31) | MIT | wlroots and KDE protocols |
| [`zbus`](https://crates.io/crates/zbus) | 6.8.0 (2026-12-19) | MIT | D-Bus |
| [`ashpd`](https://crates.io/crates/ashpd) | 0.14.3 (2026-11-21) | MIT | Typed wrappers for the portals: Screenshot, ScreenCast, RemoteDesktop, Clipboard, GlobalShortcuts |
| [`atspi`](https://crates.io/crates/atspi) | 0.30.0 (2026-05-06) | Apache-2.0 or MIT | AT-SPI |
| [`evdev`](https://crates.io/crates/evdev) | 0.13.2 (2025-09-15) | Apache-2.0 or MIT | Reading kernel input devices directly |

All of these are actively released. `atspi` and `ashpd` are still before version 1.0, so their interfaces can change.

**A licence warning.** AppCap is dual-licensed MIT or Apache-2.0. Two Hyprland-specific crates are not compatible with shipping under those terms alone: [`hyprland`](https://crates.io/crates/hyprland) is GPL-3.0-or-later (both 0.3.13 and 0.4.0-beta.3), and [`wayland-protocols-hyprland`](https://crates.io/crates/wayland-protocols-hyprland) is LGPL-3.0-only. AppCap can avoid both by talking to Hyprland's IPC socket itself and generating protocol bindings from the XML files with [`wayland-scanner`](https://crates.io/crates/wayland-scanner).

## 1. Identifying the target window and its app

AppCap needs, at the moment of the trigger, which window has focus, its title, and which program owns it. It also needs to notice focus changes all the time, because the receiving agent is the one the user most recently had focused.

### X11

- **Interface.** The window manager publishes the focused window in the `_NET_ACTIVE_WINDOW` property of the root window ([EWMH, root window properties](https://specifications.freedesktop.org/wm/latest/ar01s03.html)). Each window carries a UTF-8 title (`_NET_WM_NAME`) and usually a process ID (`_NET_WM_PID`) ([EWMH, application window properties](https://specifications.freedesktop.org/wm/latest/ar01s05.html)), plus a class name (`WM_CLASS`) that identifies the app ([ICCCM](https://www.x.org/releases/current/doc/xorg-docs/icccm/icccm.html#wm_class_property)). Watching `_NET_ACTIVE_WINDOW` for changes gives focus tracking.
- **Rust.** `x11rb` directly. Ready-made wrappers are [`x-win`](https://crates.io/crates/x-win) (5.8.1, 2026-12-09), [`xcap`](https://crates.io/crates/xcap) and [`active-win-pos-rs`](https://crates.io/crates/active-win-pos-rs) (0.11.0, 2026-05-26). Using `x11rb` directly is a small amount of code and avoids their extra behaviour.
- **Failure cases.** The title, class and process ID are set by the app itself, so they can be missing or wrong. A process ID is only meaningful if the app runs on the same machine. A window manager that does not follow EWMH gives no `_NET_ACTIVE_WINDOW`. On a Wayland session this X11 route sees only XWayland windows, so AppCap must detect the session type and not fall back to X11 there.

### GNOME on Wayland

There is no supported interface for a third-party program.

- Mutter implements no window-list protocol: its build lists no foreign-toplevel protocol ([mutter `src/meson.build`](https://github.com/GNOME/mutter/blob/main/src/meson.build)).
- GNOME Shell's D-Bus method that lists windows with a focus flag (`org.gnome.Shell.Introspect.GetWindows`) answers only the GNOME and GTK portal backends ([`introspect.js`](https://github.com/GNOME/gnome-shell/blob/main/js/misc/introspect.js)).
- Running JavaScript inside the shell (`org.gnome.Shell.Eval`) works only in its developer "unsafe mode" ([`shellDBus.js`](https://github.com/GNOME/gnome-shell/blob/main/js/ui/shellDBus.js)).

The routes that do work:

- **A GNOME Shell extension** shipped with AppCap, which runs inside the shell and can report the focused window, its title, app and process ID over D-Bus. The user must install and enable it. Extensions declare the GNOME Shell versions they support ([extension anatomy](https://gjs.guide/extensions/overview/anatomy.html)), so AppCap would need to update it with each GNOME release. `xcap` 0.11.0 (released 2026-12-22) and `x-win` ship such extensions ([xcap README](https://github.com/nashaofu/xcap/blob/v0.11.0/README.md), [x-win](https://github.com/miniben-90/x-win)); `x-win` states it was tested up to GNOME 45.
- **AT-SPI**, with no consent: find the application window whose accessible state is "active", and listen for window activation events. This only covers apps that publish an accessibility tree (section 3), so a focused app that does not is invisible, and AppCap cannot tell that case from "nothing is focused". How reliably the active state is set across toolkits was not verified.

### KDE Plasma on Wayland

- **Interface.** KWin's `org_kde_plasma_window_management` protocol lists windows with title, app ID, process ID, a unique window ID and an "active" state flag, sends changes as events, and can activate a window ([protocol file](https://github.com/KDE/plasma-wayland-protocols/blob/master/src/protocols/plasma-window-management.xml)).
- **Rust.** `wayland-protocols-plasma`, module `plasma_window_management`. The command-line tool [`kdotool`](https://github.com/jinliu/kdotool) reaches the same information by loading a script into KWin over D-Bus, and is what `active-win-pos-rs` uses on KDE.
- **Consent, by version.** Up to KWin 6.7, the protocol is offered only to programs whose installed `.desktop` file lists it under `X-KDE-Wayland-Interfaces` and whose executable path matches that file ([`wayland_server.cpp`, 6.7.5](https://github.com/KDE/kwin/blob/v6.7.5/src/wayland_server.cpp)). The package installs that file; the user sees no prompt. From KWin 6.8, the restriction applies only to sandboxed clients ([`wayland_server.cpp`, 6.8.4](https://github.com/KDE/kwin/blob/v6.8.4/src/wayland_server.cpp)).
- **Failure cases.** On 6.7 and earlier, a binary run from a build directory or downloaded without installing a desktop file is refused. A Flatpak AppCap is refused on every version.

### wlroots compositors (Sway, Hyprland)

- **Generic protocol.** `wlr-foreign-toplevel-management` reports each window's title, app ID and state, including "activated", and can activate it ([protocol](https://wayland.app/protocols/wlr-foreign-toplevel-management-unstable-v1)). It gives no process ID. The newer standard `ext-foreign-toplevel-list` gives only identifier, title and app ID, with no focus state ([protocol](https://wayland.app/protocols/ext-foreign-toplevel-list-v1)), so it cannot find the target window by itself. Rust: `wayland-protocols-wlr`, `wayland-protocols`.
- **Sway IPC.** A JSON tree over a local socket with, for each window, name, focus flag, process ID, app ID, geometry and the identifier used by the capture protocol ([`sway-ipc(7)`, 1.12](https://github.com/swaywm/sway/blob/1.12/sway/sway-ipc.7.scd)). Rust: [`swayipc`](https://crates.io/crates/swayipc) 4.0.0 (2025-10-26, MIT).
- **Hyprland IPC.** A request socket that answers the same commands as `hyprctl`, including `activewindow`, and an event socket that announces focus changes ([Hyprland IPC](https://wiki.hypr.land/IPC/), [hyprctl commands](https://github.com/hyprwm/hyprland-wiki/blob/main/content/configuring/core/advanced-configuration/using-hyprctl.md)). Window records include address, class, title and process ID, as modelled by the [`hyprland` crate's `Client` type](https://github.com/hyprland-community/hyprland-rs/blob/master/src/data/regular.rs); mind the licence warning in section 0.
- **Consent.** None for unsandboxed programs. Sway hides these protocols only from clients that connect through a sandbox security context ([`server.c`, 1.12](https://github.com/swaywm/sway/blob/1.12/sway/server.c)); Hyprland does the same ([`Compositor.cpp`, 0.57.2](https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/Compositor.cpp)).

## 2. Screenshot of the target window

### The portals, on every desktop

**Screenshot portal** ([documentation](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.Screenshot.html), [interface XML](https://github.com/flatpak/xdg-desktop-portal/blob/main/data/org.freedesktop.portal.Screenshot.xml)). Version 3 of the interface adds a `target` option (screen, a window the user picks, an area, or the active window) and an `AvailableTargets` property. It was added in xdg-desktop-portal 1.21.2 and first appears in the stable 1.22.0 ([pull request](https://github.com/flatpak/xdg-desktop-portal/pull/1981), [releases](https://github.com/flatpak/xdg-desktop-portal/releases)). An "active window" target without a picker would be exactly what AppCap needs. It depends on the backend implementing version 3, and on the date of writing none of the four backends read does:

| Backend | What a request does | Source |
| --- | --- | --- |
| GNOME | Interface version 2. Interactive requests open GNOME Shell's screenshot tool. Non-interactive requests show a confirmation dialog; once permission is stored, the dialog is skipped and the default shot is returned | [`screenshot.c`](https://github.com/GNOME/xdg-desktop-portal-gnome/blob/main/src/screenshot.c), [`screenshotdialog.c`](https://github.com/GNOME/xdg-desktop-portal-gnome/blob/main/src/screenshotdialog.c) |
| KDE | Version 2. Non-interactive takes the full screen and saves a file in Pictures; interactive shows a dialog | [`screenshot.cpp`](https://github.com/KDE/xdg-desktop-portal-kde/blob/master/src/screenshot.cpp) |
| wlr | Runs the `grim` tool on all outputs, or `grim` with a region selected by `slurp` | [`screenshot.c`](https://github.com/emersion/xdg-desktop-portal-wlr/blob/master/src/screenshot/screenshot.c) |
| Hyprland | Version 2, the same pattern as wlr | [`Screenshot.cpp`](https://github.com/hyprwm/xdg-desktop-portal-hyprland/blob/master/src/portals/Screenshot.cpp) |

A non-interactive request also has a permission step in the portal itself: the first time, the user is asked whether the app may take screenshots, and the answer is stored and can be changed in privacy settings. Unsandboxed programs with no app ID share one stored answer ([`desktop-portal/screenshot.c`](https://github.com/flatpak/xdg-desktop-portal/blob/main/desktop-portal/screenshot.c)). Rust: `ashpd`, which already exposes the new `target` option.

**ScreenCast portal** ([documentation](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.ScreenCast.html)) can stream a single window, but the user picks which window in a dialog and the choice can be remembered for that window only. It does not fit "whatever has focus".

So on the portal alone, getting an image of exactly the target window means the user picking it at each trigger.

### X11

- **Interface.** Read the window's pixels with `GetImage` (optionally through shared memory). Parts hidden behind other windows are only reliable if the window is redirected off-screen with the Composite extension, which a compositing window manager does ([Composite protocol](https://xorg.freedesktop.org/archive/X11R7.7/doc/compositeproto/compositeproto.txt)). No consent.
- **Rust.** `x11rb` (features `composite`, `shm`) or `xcap`.
- **Failure cases.** Without a compositing manager, covered or off-screen parts of the window can be stale or blank. A minimised window has no pixels, though a focused window is not minimised. `xcap` warns that obscured regions may come out incomplete ([README](https://github.com/nashaofu/xcap/blob/v0.11.0/README.md)).

### GNOME on Wayland

- **Portal.** Interactive: the user chooses the window each time. This is the only supported way to get just one window without an extension. A non-interactive request can, after one consent, return a shot without any dialog, but it is not of the target window (the default appears to be the whole screen, not verified), and Wayland does not tell AppCap where the target window is so that it could crop.
- **GNOME Shell's own screenshot D-Bus service** would capture the focused window, but accepts calls only from GNOME's media-keys daemon and GNOME portal backend ([`screenshot.js`](https://github.com/GNOME/gnome-shell/blob/main/js/ui/screenshot.js), [`util.js`](https://github.com/GNOME/gnome-shell/blob/main/js/misc/util.js)). Not usable.
- **GNOME Shell extension.** Runs inside the shell, so it can capture the focused window. Needs the user to install and enable it. `xcap`'s extension supports GNOME 50 and has a separate "Allow window capture" switch that is off by default; turning it on lets any program on the session bus capture windows ([README](https://github.com/nashaofu/xcap/blob/v0.11.0/README.md)). AppCap's own extension should check who is calling.
- **Mutter's private ScreenCast API.** Reading the source shows that `org.gnome.Mutter.ScreenCast` applies no check on who may create a session, and that `RecordWindow` called without a window ID records the currently focused window into a PipeWire stream ([`meta-screen-cast.c`](https://github.com/GNOME/mutter/blob/main/src/backends/meta-screen-cast.c), [`meta-screen-cast-session.c`](https://github.com/GNOME/mutter/blob/main/src/backends/meta-screen-cast-session.c)). That would give AppCap a consent-free screenshot of the target window. It is a private, undocumented-for-third-parties interface that GNOME can change or lock down in any release, it works only unsandboxed, whether the shell shows a sharing indicator was not verified, and none of it was run. Rust: `zbus` plus [`pipewire`](https://crates.io/crates/pipewire) 0.10.1. Whether AppCap may depend on it is a product decision.

### KDE Plasma on Wayland

- **Interface.** `org.kde.KWin.ScreenShot2.CaptureActiveWindow` over D-Bus; KWin writes raw pixels into a pipe the caller supplies and returns size, format, scale and window ID ([KWin screenshot plugin](https://github.com/KDE/kwin/blob/v6.7.5/src/plugins/screenshot/screenshotdbusinterface2.cpp)). Rust: `zbus`.
- **Consent, by version.** Up to KWin 6.7 the caller's installed desktop file must list the interface under `X-KDE-DBUS-Restricted-Interfaces`, otherwise the call fails with `NoAuthorized` ([6.7.5](https://github.com/KDE/kwin/blob/v6.7.5/src/plugins/screenshot/screenshotdbusinterface2.cpp)). KWin 6.8 has no such check ([6.8.4](https://github.com/KDE/kwin/blob/v6.8.4/src/plugins/screenshot/screenshotdbusinterface2.cpp)). No prompt in either case.
- **Failure cases.** A newer `ScreenShot3` interface exists only in KWin's development branch, so the version 2 interface will need to be replaced eventually.

### wlroots compositors

- **Sway 1.12 and later** offers per-window capture: `ext-image-copy-capture` with a capture source created from a window in the foreign-toplevel list ([`server.c`, 1.12](https://github.com/swaywm/sway/blob/1.12/sway/server.c)). Sway 1.11 has image copy capture but no per-window source ([1.11](https://github.com/swaywm/sway/blob/1.11/sway/server.c)); there AppCap could only capture the output and crop to the window's rectangle from Sway IPC, which includes anything drawn on top of the window.
- **Hyprland** offers both `ext-image-copy-capture` with a window source ([`ImageCaptureSource.cpp`](https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/protocols/ImageCaptureSource.cpp)) and its older `hyprland-toplevel-export` protocol ([`ToplevelExport.cpp`](https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/protocols/ToplevelExport.cpp)).
- **Rust.** `wayland-protocols` (staging features), or [`libwayshot`](https://crates.io/crates/libwayshot) 0.10.0 (2026-11-08, BSD-2-Clause), which has a `screenshot_toplevel` function, or `xcap` 0.11.0.
- **Consent.** None by default. Hyprland has an optional permission system, off by default; when a user enables it, screen capture asks first and a denied capture comes out black ([permissions](https://github.com/hyprwm/hyprland-wiki/blob/main/content/configuring/core/advanced-configuration/permissions.md)).
- **Failure cases.** Linking the focused window (from the wlr protocol or IPC) to the capture protocol's window identifier needs care: Sway IPC reports that identifier directly, and Hyprland has a separate mapping protocol for it.

A note on `xcap`: version 0.11.0 was released on the day this document was written and reworked its Linux window support (native toplevel capture, an optional KWin bridge, an optional GNOME extension). Its own README still calls Wayland support incomplete. It is worth watching, not yet worth depending on for the Wayland paths.

## 3. Window text, including off-screen text

### The interface: AT-SPI, the same on all four environments

AT-SPI runs on its own D-Bus, separate from the session bus. A program asks the service `org.a11y.Bus` for that bus's address, then walks the tree: the registry lists applications, each application has windows, and each window has child objects ([at-spi2-core bus README](https://github.com/GNOME/at-spi2-core/blob/main/bus/README.md)). Objects may offer interfaces, of which AppCap needs two or three:

- **Text**: `CharacterCount` and `GetText(start, end)`, which returns the characters from `start` up to but not including `end` ([`Text.xml`](https://github.com/GNOME/at-spi2-core/blob/main/xml/Text.xml)). This reaches text outside the visible area *if the app has put it in the object*.
- **Component**: the object's position and size ([`Component.xml`](https://github.com/GNOME/at-spi2-core/blob/main/xml/Component.xml)). Under Wayland an app does not know where its window is on the screen, so screen coordinates should not be trusted; window-relative coordinates are the safer basis. Behaviour per toolkit was not verified.
- **Document**: attributes of a web or office document, including its address (section 4).

The compositor plays no part, and no consent is involved for an unsandboxed program: any program running as the user can read any app's accessibility tree.

**Rust.** `atspi` 0.30.0, from the Odilia screen reader project ([repository](https://github.com/odilia-app/atspi)). It is asynchronous, built on `zbus`, and provides typed proxies for the Accessible, Text, Component and Document interfaces. It is maintained and widely downloaded, but before 1.0.

**Matching the tree to the target window.** AT-SPI has no window ID shared with X11 or Wayland. AppCap has to match by the owning process ID and the window title, then check the "active" state. Two windows of one app with the same title can be confused.

### What has to be switched on

Several toolkits build no accessibility tree until something tells them a reader is present. The switch is the `IsEnabled` property of `org.a11y.Status` on the session bus. It is writable, and writing it also turns on GNOME's `toolkit-accessibility` setting. From at-spi2-core 2.61.0, it is also treated as on whenever a program has registered accessibility event listeners ([`at-spi-bus-launcher.c`](https://github.com/GNOME/at-spi2-core/blob/main/bus/at-spi-bus-launcher.c)). `atspi` wraps this as `set_session_accessibility()`. Turning it on makes apps across the whole desktop do extra work, so it is a visible side effect of running AppCap.

| Toolkit or app | What it takes | Reacts while running? | Source |
| --- | --- | --- | --- |
| GTK 4 | Connects to the accessibility bus at start-up; no `IsEnabled` check was seen. The `GTK_A11Y` variable can override or disable it | Not needed | [`gtkatspicontext.c`](https://github.com/GNOME/gtk/blob/main/gtk/a11y/gtkatspicontext.c), [running GTK apps](https://docs.gtk.org/gtk4/running.html) |
| GTK 3 | Uses the older ATK bridge; setting `NO_AT_BRIDGE` disables it | Not verified | [at-spi2-core toolkits](https://github.com/GNOME/at-spi2-core/blob/main/devel-docs/toolkits.rst) |
| Qt (Qt 6 source read) | On when `IsEnabled` or `ScreenReaderEnabled` is true, or `QT_LINUX_ACCESSIBILITY_ALWAYS_ON` is set | Yes, it watches the property | [`dbusconnection.cpp`](https://github.com/qt/qtbase/blob/dev/src/gui/accessible/linux/dbusconnection.cpp) |
| Firefox | On when `IsEnabled` is true, or `GNOME_ACCESSIBILITY` is set, or the GNOME setting is on | Yes, it watches the property | [`Platform.cpp`](https://github.com/mozilla-firefox/firefox/blob/main/accessible/atk/Platform.cpp) |
| Chromium, Chrome and other Chromium browsers | The bridge starts if `ACCESSIBILITY_ENABLED`, `GNOME_ACCESSIBILITY` or `QT_ACCESSIBILITY` is `1`, else if `IsEnabled` is true, else if the GNOME setting is on. Web page content has a further internal switch; `--force-renderer-accessibility` forces it | Checked when the bridge initialises; no watcher was found, so a browser already running is expected not to react | [`atk_util_auralinux.cc`](https://github.com/chromium/chromium/blob/main/ui/accessibility/platform/atk_util_auralinux.cc), [`browser_accessibility_state_impl.cc`](https://github.com/chromium/chromium/blob/main/content/browser/accessibility/browser_accessibility_state_impl.cc) |
| Electron apps | Chromium's rules. Electron's own `app.setAccessibilitySupportEnabled` is for macOS and Windows only | As Chromium | [Electron `app` API](https://github.com/electron/electron/blob/main/docs/api/app.md) |

Two points about Chromium need a test before anyone relies on them. First, Chromium on Linux also looks for a running process called `orca` to decide that a screen reader is present ([`browser_accessibility_state_impl_auralinux.cc`](https://github.com/chromium/chromium/blob/main/content/browser/accessibility/browser_accessibility_state_impl_auralinux.cc)). Second, whether merely querying the tree over AT-SPI is enough to make it publish web page content, without that or the command-line switch, was not verified. In the worst case the user must restart their browser or editor with a switch or variable.

### Where off-screen text is and is not available

| Kind of target | Off-screen text | Basis |
| --- | --- | --- |
| Web pages in Chromium browsers | Included: off-screen nodes stay in the tree and are marked as off-screen | [Chromium, off-screen objects](https://github.com/chromium/chromium/blob/main/docs/accessibility/browser/offscreen.md) |
| Web pages in Firefox | Expected to be included; not verified | |
| Long lists and feeds that create rows only as they scroll into view (GTK 4 `ListView`, many web apps) | Only the rows that currently exist | [`GtkListView`](https://github.com/GNOME/gtk/blob/main/gtk/gtklistview.c) creates row widgets for visible items |
| VS Code and editors built on it | A window of lines around the cursor, 500 by default, and only with screen reader support on | [`editorOptions.ts`](https://github.com/microsoft/vscode/blob/main/src/vs/editor/common/config/editorOptions.ts), [VS Code accessibility](https://code.visualstudio.com/docs/configure/accessibility/accessibility) |
| Terminals built on VTE (GNOME Terminal and others) | **None.** Only the visible screen is exposed, not the scrollback | [`vte.cc`, `get_text_displayed_a11y`](https://github.com/GNOME/vte/blob/master/src/vte.cc), used by [both GTK bridges](https://github.com/GNOME/vte/blob/master/src/vteaccess-gtk4.cc) |
| KDE Konsole | **None.** The accessible text covers the lines on display | [`TerminalDisplayAccessible.cpp`](https://github.com/KDE/konsole/blob/master/src/widgets/TerminalDisplayAccessible.cpp) |
| Terminals that draw their own text (Alacritty, kitty and similar) | Likely no window text at all; not verified | |

The terminal rows matter for AppCap: a terminal is a common target window for a developer, and scrollback is exactly the off-screen text they would want.

### Other failure cases

- An app that hangs will hang the D-Bus call, and a large tree means thousands of round trips. AppCap needs its own timeouts and limits. `atspi` has an optional peer-to-peer feature that avoids routing every call through the bus.
- Apps drawn with custom toolkits or games may publish nothing. The capture then says no window text was available.
- A Wayland-native replacement for AT-SPI, called Newton, has been discussed and prototyped by GNOME contributors but is not something apps ship today ([GNOME accessibility blog](https://blogs.gnome.org/a11y/)). AT-SPI is the interface to build on.

## 4. App context

| Item | Source of truth | Limits |
| --- | --- | --- |
| Window title | The same route that identifies the target window (section 1) | On GNOME without an extension, only the AT-SPI window name |
| App name | X11 `WM_CLASS`, or the Wayland app ID, resolved to the app's `.desktop` file, whose `Name` is the human-readable name and whose `StartupWMClass` links class names to it ([desktop entry specification](https://specifications.freedesktop.org/desktop-entry/latest/recognized-keys.html)). Failing that, the executable name from `/proc/<pid>` | Matching class to desktop file is heuristic. Flatpak and Snap apps report process IDs that need care (section 7) |
| Browser or document URL | AT-SPI Document attributes on the web document. The attribute is called `URI` in Chromium ([source](https://github.com/chromium/chromium/blob/main/ui/accessibility/platform/ax_platform_node_auralinux.cc)) and `DocURL` in Firefox ([source](https://github.com/mozilla-firefox/firefox/blob/main/accessible/atk/nsMaiInterfaceDocument.cpp)), so AppCap must ask for both | Needs the browser's accessibility tree (section 3). With several tabs, pick the document that is showing |
| Document file path | No general interface exists. Office documents may publish a URL attribute; editors usually put only a file name in the window title | Treat as not available. Guessing from the process's command line or open files is unreliable and was not investigated |

This part is the same on all four environments once the target window is known.

## 5. Triggers: hotkeys and double-modifier presses

The map leaves the choice of trigger to another ticket. There are two shapes to support: an ordinary shortcut such as Ctrl+Shift+F9, and a "double modifier" press, meaning either both keys of a kind at once (both Alt keys) or one key tapped twice.

### X11

- **Custom shortcut.** A passive key grab (`GrabKey`) on the root window. The request fails with an Access error if another program already holds the combination ([X11 protocol](https://www.x.org/releases/current/doc/xproto/x11protocol.html#requests:GrabKey)). Rust: [`global-hotkey`](https://crates.io/crates/global-hotkey) 0.11.0 (2026-12-03, used by Tauri), which states that its Linux support is X11 only ([README](https://github.com/tauri-apps/global-hotkey)), or `x11rb`.
- **Double modifier.** XInput 2 raw events report every physical key press and release to any client that asks, including while another program has grabbed the keyboard (XInput 2.1 and later), with left and right keys distinct ([XI2 protocol](https://xorg.freedesktop.org/archive/X11R7.7/doc/inputproto/XI2proto.txt)). Rust: `x11rb` feature `xinput`. No consent. This also means AppCap would see every keystroke, which it should say plainly and never store.

### Every Wayland environment: reading the kernel input devices

Programs can read `/dev/input/event*` directly, below the compositor. This sees every key with left and right distinct, on every desktop. It needs permission the user does not normally have: membership of the `input` group or a udev rule installed with root rights, either of which lets the program log all keystrokes. [`handy-keys`](https://crates.io/crates/handy-keys) 0.3.6 (2026-12-04, MIT; first published 2026, so young) does this and supports modifier-only shortcuts; its README documents the permission setup, notes that *blocking* a key also needs `/dev/uinput`, and says it does not work inside Flatpak ([README](https://github.com/handy-computer/handy-keys)). `evdev` is the lower-level option. In the matrix this route is what "works with consent" means for double modifiers where nothing better exists.

### The GlobalShortcuts portal

Version 2 of the portal lets a program register a shortcut and be told when it is pressed and released ([documentation](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.GlobalShortcuts.html)). Rust: `ashpd`.

- The program can only *suggest* a key combination; the desktop, usually with a dialog, decides. The suggestion format allows Ctrl, Alt, Shift, Num and Logo modifiers joined to a key name ([shortcuts specification](https://specifications.freedesktop.org/shortcuts/latest/)). It has no way to express left versus right, a lone modifier or a double tap.
- The portal refuses callers with no app ID ([`global-shortcuts.c`](https://github.com/flatpak/xdg-desktop-portal/blob/main/desktop-portal/global-shortcuts.c)). An unsandboxed program can declare one through the host app registry, matching an installed desktop file ([registry interface](https://github.com/flatpak/xdg-desktop-portal/blob/main/data/org.freedesktop.host.portal.Registry.xml)).
- Backends exist for GNOME (48 and later), KDE and Hyprland. The wlr backend, and therefore Sway, has none ([GNOME backend](https://github.com/GNOME/xdg-desktop-portal-gnome/blob/main/src/globalshortcuts.c), [wlr.portal](https://github.com/emersion/xdg-desktop-portal-wlr/blob/master/wlr.portal), [hyprland.portal](https://github.com/hyprwm/xdg-desktop-portal-hyprland/blob/master/hyprland.portal)).

### GNOME on Wayland

- **Custom shortcut.** The portal (GNOME 48 and later, with consent), or a custom shortcut in Settings that runs a command such as `appcap capture` ([GNOME help](https://help.gnome.org/users/gnome-help/stable/keyboard-shortcuts-set.html)). The command form works on every GNOME version, and AppCap receives it by local IPC.
- **Double modifier.** Kernel devices only. The documented Settings interface is for key combinations. Mutter has a keyboard monitoring interface for accessibility, but only the program that owns the Orca screen reader's bus name may use it ([`meta-a11y-manager.c`](https://github.com/GNOME/mutter/blob/main/src/backends/meta-a11y-manager.c)); AppCap should not impersonate Orca. A Shell extension could bind keys inside the shell; whether it can detect a double modifier reliably was not investigated.

### KDE Plasma on Wayland

- **Custom shortcut.** The portal, or Plasma's global shortcut service (KGlobalAccel) or a command shortcut in System Settings.
- **Modifier-only shortcuts.** KDE's shortcut daemon fires a shortcut made of modifiers alone when they are released with no other key, button or scroll in between ([`globalshortcutsregistry.cpp`](https://github.com/KDE/kglobalacceld/blob/v6.8.4/src/globalshortcutsregistry.cpp)). So a press of, say, Meta+Alt can probably be bound. The modifiers carry no left or right, so "both Alt keys" cannot be expressed, and no double-tap option was found.
- **Modifier state protocol.** `org_kde_kwin_keystate` tells any client, focused or not, when Shift, Control, Alt, Meta or AltGr become pressed, from KWin 6.4 ([`keystate.cpp`](https://github.com/KDE/kwin/blob/v6.8.4/src/wayland/keystate.cpp)). That is enough to detect one modifier tapped twice, but not which side, and it cannot tell whether another key was pressed in between, so ordinary typing could set it off.
- **Keyboard monitor.** KWin 6.8 added the same Orca-only interface as Mutter ([`a11ymanager.cpp`](https://github.com/KDE/kwin/blob/v6.8.4/src/a11ymanager.cpp)). Not usable.
- **Exact both-Alt.** Kernel devices only.

### wlroots compositors

- **Sway.** A `bindsym` line in the user's Sway configuration that runs a command, with `--release` to fire on release ([`sway(5)`](https://github.com/swaywm/sway/blob/1.12/sway/sway.5.scd)). Changing the user's configuration needs their agreement. A binding naming `Alt_L` and `Alt_R` together is plausible from the matching code but was not verified, and a double tap cannot be expressed. There is no portal.
- **Hyprland, choice of three.** A bind in the user's configuration, which can act on a modifier key's release and on long presses ([bind flags](https://github.com/hyprwm/hyprland-wiki/blob/main/content/configuring/core/binds/flags.md)); the GlobalShortcuts portal, where the user writes the bind that triggers it; or, from 0.57, the experimental `xx-hotkey` protocol, where AppCap binds its own trigger with no configuration change. There a modifier key as the trigger counts as a "tap" that fires on release if nothing else was pressed, and it can require another modifier to be held, so "right Alt while Alt is held" expresses both-Alt ([protocol](https://github.com/hyprwm/Hyprland/blob/v0.57.2/protocols/xx-hotkey-v1.xml), [`Hotkey.cpp`](https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/hotkeys/Hotkey.cpp)). Hyprland refuses a trigger that another program or a user bind already holds ([`Manager.cpp`](https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/hotkeys/Manager.cpp)). The protocol is experimental and may change; AppCap would generate its own bindings for it.
- On layouts where the right Alt key is AltGr, it is a different key symbol (`ISO_Level3_Shift`), so a both-Alt trigger must be defined by physical key or cover both symbols.

## 6. Delivery: clipboard, paste keystroke and raising the agent

How a capture should reach the agent is decided in other tickets. This section says what the platform allows.

### Putting an image and text on the clipboard

On Linux the clipboard is not a store. The program that copied keeps the data and hands it over when something pastes, so AppCap must stay running until then, or a clipboard manager must take the data over ([ICCCM, selections](https://www.x.org/releases/current/doc/xorg-docs/icccm/icccm.html#selections)). One offer can list several formats (for example `text/plain` and `image/png`), but each paste asks for one of them, so a single paste does not deliver both.

- **X11.** Own the `CLIPBOARD` selection; large data is sent in pieces (the `INCR` mechanism in the same specification). No consent. Rust: `x11rb` for several formats at once; [`arboard`](https://crates.io/crates/arboard) 3.7.0 (2026-10-15) is simple and very widely used but sets one kind of data at a time (apart from HTML with a plain-text alternative).
- **KDE, Sway, Hyprland.** The data-control protocols let a program with no window set the clipboard ([`ext-data-control-v1` support table](https://wayland.app/protocols/ext-data-control-v1)). No consent. Rust: [`wl-clipboard-rs`](https://crates.io/crates/wl-clipboard-rs) 0.9.5 (2026-10-26), whose `copy_multi` offers several formats, or `arboard` with its `wayland-data-control` feature. From Plasma 6.8, sandboxed clients do not get this protocol ([`wayland_server.cpp`](https://github.com/KDE/kwin/blob/v6.8.4/src/wayland_server.cpp)).
- **GNOME.** Mutter has no data-control protocol, so those two crates' Wayland paths do not work. The ordinary Wayland clipboard expects the program to have a focused window. Two other routes exist:
  - As an X11 program through XWayland: Mutter copies the X11 clipboard owner into the Wayland clipboard, and no focus condition appears in that code ([`meta-x11-selection.c`](https://github.com/GNOME/mutter/blob/main/src/x11/meta-x11-selection.c)). No consent. This is how `arboard` behaves by default, but it was not verified on a running system.
  - The Clipboard portal, which works only inside a RemoteDesktop session and so carries its consent dialog ([documentation](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.Clipboard.html)). GNOME's and KDE's backends implement it.

Clipboard history tools, where installed, can keep what AppCap puts there. That was not researched.

### Synthesising a paste keystroke

| Route | Where it works | Consent | Rust |
| --- | --- | --- | --- |
| XTEST extension ([specification](https://xorg.freedesktop.org/archive/X11R7.7/doc/xextproto/xtest.html)) | X11 (and only XWayland windows on Wayland) | None | `x11rb` (`xtest`), [`enigo`](https://crates.io/crates/enigo) |
| RemoteDesktop portal, keys sent over D-Bus or through libei ([documentation](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.RemoteDesktop.html), [libei](https://libinput.pages.freedesktop.org/libei/)) | GNOME, KDE. Not Hyprland. wlr backend only in unreleased code | Dialog. Can be remembered | `ashpd`, plus [`reis`](https://crates.io/crates/reis) 0.7.1 for libei |
| `virtual-keyboard` protocol ([support table](https://wayland.app/protocols/virtual-keyboard-unstable-v1)) | Sway, Hyprland. Not GNOME or KDE | None | `wayland-protocols-misc`, `enigo` (experimental) |
| KWin `org_kde_kwin_fake_input` | KDE | None: KWin accepts the protocol's authentication request automatically ([`fakeinputbackend.cpp`](https://github.com/KDE/kwin/blob/v6.8.4/src/backends/fakeinput/fakeinputbackend.cpp)). Desktop-file declaration up to 6.7 | `wayland-protocols-plasma` |
| `uinput`, a virtual keyboard in the kernel | Everywhere | Needs permission on `/dev/uinput`, set up with root rights | `evdev` |

- **Remembering portal consent.** With `persist_mode` 2 (version 2 of the interface) the program receives a restore token that lets the next session start without a dialog. Each token works once and is replaced at every start, so AppCap must store the newest one. If restoring fails, the dialog returns ([RemoteDesktop XML](https://github.com/flatpak/xdg-desktop-portal/blob/main/data/org.freedesktop.portal.RemoteDesktop.xml)). KDE shows a notification when a session is restored ([`remotedesktop.cpp`](https://github.com/KDE/xdg-desktop-portal-kde/blob/master/src/remotedesktop.cpp)). The dialog grants control of the keyboard in general, which is a lot to ask for one paste.
- **`enigo` maturity.** 0.6.1 (2025-08-28) uses X11 by default; its Wayland and libei back ends are marked experimental, and its portal support is unreleased ([repository](https://github.com/enigo-rs/enigo)).
- **Failure cases.** Keys still physically held from the trigger combine with the synthetic ones. Terminals and other apps do not all paste with the same shortcut; Claude Code, for one, pastes a clipboard image with Ctrl+V ([Claude Code interactive mode](https://code.claude.com/docs/en/interactive-mode)). Key codes depend on the keyboard layout. No route reports whether the paste arrived.

### Bringing the agent's window to the front

- **X11.** Send an `_NET_ACTIVE_WINDOW` message with the "pager" source indication. The window manager may refuse and only mark the window as wanting attention ([EWMH](https://specifications.freedesktop.org/wm/latest/ar01s03.html)).
- **GNOME.** No third-party route. The `xdg-activation` protocol does not help: the *target* app has to activate its own window with a token, so AppCap cannot activate someone else's ([protocol](https://wayland.app/protocols/xdg-activation-v1)). A Shell extension can activate any window ([`meta_window_activate`](https://github.com/GNOME/mutter/blob/main/src/core/window.c)).
- **KDE.** The window management protocol's set-state request for "active", with the same conditions as section 1.
- **Sway.** The wlr foreign-toplevel `activate` request, or an IPC `focus` command ([`sway(5)`](https://github.com/swaywm/sway/blob/1.12/sway/sway.5.scd)).
- **Hyprland.** The same protocol, or the focus dispatcher with a window selector ([dispatchers](https://github.com/hyprwm/hyprland-wiki/blob/main/content/configuring/core/dispatchers.md)).

Raising a window does not say which part of it takes the input. If the agent is one tab or pane among several in a terminal or editor, none of these routes select it.

## 7. Flatpak and Snap

### AppCap packaged as Flatpak

| Capability | Effect |
| --- | --- |
| Window text | **Very likely lost.** Flatpak puts a filtering proxy in front of the accessibility bus that lets an app register and publish its own tree; its options offer a way to own a name on that bus but none to talk to other apps ([`flatpak-run-dbus.c`](https://github.com/flatpak/flatpak/blob/main/common/flatpak-run-dbus.c), [`flatpak-run` manual](https://github.com/flatpak/flatpak/blob/main/doc/flatpak-run.xml)). Whether a manual override can widen this was not verified |
| Privileged Wayland protocols | Hidden. Flatpak tags the Wayland connection with a sandbox security context ([`flatpak-run-wayland.c`](https://github.com/flatpak/flatpak/blob/main/common/flatpak-run-wayland.c)), and Sway, Hyprland and KWin hide window lists, capture, data control and virtual keyboards from such clients |
| Compositor D-Bus and IPC (GNOME, KWin, Sway, Hyprland) | Blocked unless the package asks for wider access, which app stores may reject (not verified) |
| Kernel input devices | Not available ([handy-keys](https://github.com/handy-computer/handy-keys)) |
| Portals | Work as designed |

Window text is one of the three parts of every capture, so AppCap should be shipped as a native package or plain binary.

### AppCap packaged as Snap

Strict confinement was only partly checked. The `desktop-legacy` interface gives a Snap access to the accessibility bus with rules written for an app publishing its own tree: they allow reading properties but contain no rule for calling the Text interface of other apps ([`desktop_legacy.go`](https://github.com/canonical/snapd/blob/master/interfaces/builtin/desktop_legacy.go)). Expect the same outcome as Flatpak until a test says otherwise. Classic (unconfined) Snaps were not researched.

### Target apps packaged as Flatpak or Snap

- A Flatpak app still publishes its accessibility tree through the proxy, so window text should be readable.
- Process IDs may no longer line up. The accessibility bus may report the proxy's process rather than the app's, and an X11 app in a PID sandbox reports its in-sandbox number in `_NET_WM_PID`. Both are inferences from how the sandboxes work, not verified. AppCap should be able to match on app ID and title as well.
- Snap targets were not researched.

## 8. The matrix

The ratings assume a natively installed, unsandboxed AppCap, installed by a package that can ship a desktop file.

- **Works**: no prompt and no setup by the user.
- **Works with consent**: needs the user to approve a dialog, change a setting, install a desktop extension, or grant a permission with root rights.
- **Not possible**: no route was found.

A rating means an interface exists according to the sources. Nothing was run.

| Capability | X11 | GNOME on Wayland | KDE Plasma on Wayland | wlroots (Sway, Hyprland) |
| --- | --- | --- | --- | --- |
| Identify the target window and its app | Works | Works with consent (a) | Works (b) | Works |
| Follow focus, to know the last-used agent | Works | Works with consent (a) | Works (b) | Works |
| Screenshot of the target window | Works | Works with consent (c) | Works (b) | Works (d) |
| Window text, including off-screen text | Works (e) | Works (e) | Works (e) | Works (e) |
| App name and window title | Works | Works with consent (a) | Works (b) | Works |
| Browser or document URL | Works (e) | Works (e) | Works (e) | Works (e) |
| Document file path | Not possible (f) | Not possible (f) | Not possible (f) | Not possible (f) |
| Custom hotkey | Works | Works with consent | Works with consent | Sway: works with consent. Hyprland: works (g) |
| Double-modifier trigger (both Alt) | Works | Works with consent (h) | Works with consent (h) | Sway: works with consent (h). Hyprland: works (g) |
| Put image and text on the clipboard | Works | Works (i) | Works | Works |
| Synthesise a paste keystroke | Works | Works with consent | Works (j) | Works |
| Bring the agent's window to the front | Works (k) | Works with consent (a) | Works (b) | Works |

Notes:

- (a) Needs a GNOME Shell extension. Without one, AT-SPI can partly identify the focused window, and only for apps that publish accessibility trees; raising a window has no substitute.
- (b) Up to Plasma 6.7 the installed desktop file must declare the privileged interfaces. No prompt.
- (c) Portal with the user picking the window each time, or an extension. A private Mutter interface appears to allow it with no consent (section 2), and is not counted here.
- (d) Sway 1.12 or later. On 1.11, only by cropping a screen capture.
- (e) Only what the app publishes, only once its accessibility support is on, and with no scrollback from terminals.
- (f) No general interface. A title or a document URL sometimes reveals it.
- (g) Through the experimental `xx-hotkey` protocol, Hyprland 0.57 or later. On older versions, a bind in the user's configuration (works with consent).
- (h) Kernel input devices, which needs a permission that also allows logging all keystrokes. KDE can bind some modifier-only combinations without it, but not both Alt keys.
- (i) Through XWayland; not verified. The Clipboard portal is the alternative, with consent.
- (j) Through KWin's own fake input protocol. The supported cross-desktop route, the RemoteDesktop portal, needs consent.
- (k) The window manager may refuse.

### What this means per desktop

| Environment | With no user setup | What the user must do for the full feature |
| --- | --- | --- |
| X11 | Everything, including both-Alt | Nothing |
| Sway 1.12+ | Capture, text, clipboard, paste, raise | Add a keybinding to the Sway configuration |
| Hyprland 0.57+ | Everything, including both-Alt | Nothing, unless permissions are enforced |
| KDE Plasma 6.8 | Capture, text, clipboard, paste, raise | Choose a shortcut; grant input access for both-Alt |
| GNOME 50+ | Text and clipboard only | Install the extension; choose a shortcut; approve the paste dialog; grant input access for both-Alt |

## 9. What could not be verified

Each of these needs a test on a real desktop.

1. Whether Chromium browsers and Electron apps publish web page content when AppCap only sets `IsEnabled` and queries the tree, or need a restart with `--force-renderer-accessibility`.
2. Whether Mutter's XWayland bridge accepts a clipboard set by an AppCap that has no focused window.
3. Whether Mutter's `RecordWindow` without a window ID works for an ordinary program, and whether GNOME shows a sharing indicator.
4. How reliably each toolkit sets the AT-SPI "active" state, and how reliably AT-SPI windows can be matched to compositor windows.
5. Window text from Alacritty, kitty, Ghostty, WezTerm and other terminals that draw their own text; and from apps built with other toolkits (Java, Flutter, Tauri's WebKitGTK views, Zed and similar).
6. Off-screen text in Firefox and LibreOffice.
7. Whether AT-SPI coordinates are usable under Wayland.
8. Whether a Sway `bindsym` can express both Alt keys.
9. Whether a manual Flatpak override or a Snap interface can give AppCap access to other apps' accessibility trees.
10. Process ID matching for Flatpak and Snap target apps.
11. Which component versions current distributions ship, and therefore how many users are below the versions named here (Sway 1.12, Hyprland 0.57, Plasma 6.8, the portal restore-token support).
12. Compositors outside the four environments, such as COSMIC, niri, Cinnamon, Xfce and MATE.

## 10. Questions this raises

1. **Which Linux desktops does v1 promise (issue #15)?** A natural line is: X11, KDE Plasma, Sway and Hyprland fully; GNOME either with an extension or reduced.
2. **Will AppCap ship a GNOME Shell extension?** It is a second codebase in JavaScript that must be updated with GNOME releases. Without it, GNOME users get no target identification for apps without accessibility support, no one-key window screenshot and no raising of the agent. The map says delivery brings the agent to the front; on GNOME that needs the extension.
3. **May AppCap depend on private or internal compositor interfaces** (Mutter's ScreenCast, KWin's fake input)? Each removes a consent step and can break in any release.
4. **May AppCap switch accessibility on for the whole session**, and does it leave it on? Without it some apps give no window text.
5. **Is a capture of a terminal without scrollback acceptable?** The map already allows for apps that expose no off-screen text, but terminals are likely common target windows.
6. **What is the Linux trigger (issue #14)?** Both-Alt is only free of extra permissions on X11 and Hyprland.
7. **How is AppCap packaged on Linux?** Flatpak is ruled out by window text; native packages that install a desktop file are needed for KDE up to 6.7 and for portal app IDs.
8. **A hands-on spike** on GNOME, KDE, Sway and Hyprland to settle items 1 to 4 of section 9 before the Linux design is fixed.
