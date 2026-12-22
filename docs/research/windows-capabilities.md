# What Windows offers AppCap for capture, text, hotkeys and delivery, from Rust

Research for issue #4. Written 2026-12-21; key citations and crate versions rechecked 2026-12-22.

This document answers one question: which Windows APIs and Rust crates would AppCap use for each thing it has to do on Windows 10 and Windows 11, and where are their limits?

It was produced by reading only. Sources are Microsoft's documentation, blog posts by Microsoft engineers, the source code of Chromium and of the Rust crates named, and crate registry data read from crates.io and GitHub on 2026-12-22. No test program was written or run, so nothing here has been observed on a real Windows machine. Every place where a source did not settle a point is marked "not verified", and section 10 collects them.

## Summary

| Capability | System API | Rust route | Consent or privilege | Main limit |
| --- | --- | --- | --- | --- |
| Find the target window and its app | `GetForegroundWindow`, `GetWindowThreadProcessId`, `QueryFullProcessImageNameW` | `windows` crate directly; `x-win` or `xcap` as ready-made wrappers | None | Store apps report a host process (`ApplicationFrameHost`) and need an extra lookup |
| Screenshot of the target window | Windows.Graphics.Capture, created from a window handle | `windows-capture`, or `xcap` with its `wgc` feature | None to capture. Removing the yellow border needs Windows 11 and a documented consent step whose effect on unpackaged apps is not verified | On Windows 10 the yellow border cannot be turned off |
| Window text, including off-screen text | UI Automation, mainly the Text pattern's document range | `uiautomation` crate, or `windows` crate directly | None at the same integrity level | Only what the app exposes (long lists may yield only what is near the screen); elevated apps are unreadable; no built-in limit on a whole walk |
| App context | Window caption, executable path and version resource, UI Automation values | `windows` crate; `x-win` for a browser URL | None | No general API for a document path; browser URL relies on per-browser details |
| Both-Alt trigger | Low-level keyboard hook (`WH_KEYBOARD_LL`) or Raw Input | `windows` crate directly; `handy-keys` reports left and right Alt separately | None | Right Alt is AltGr on many layouts; expected to be blind while an elevated window has focus (not verified) |
| Custom hotkey trigger | `RegisterHotKey` | `global-hotkey` | None | Fails if another app holds the combination; cannot tell left from right modifiers |
| Clipboard write | `OpenClipboard`, `SetClipboardData` | `arboard` for one kind of data, `clipboard-win` for several formats at once | None | A paste takes one format; clipboard history and cloud sync see the data unless excluded |
| Paste keystroke | `SendInput` | `windows` crate directly, or `enigo` | None | Silently blocked toward elevated windows; keys still held from the trigger interfere |
| Bring the agent to the front | `SetForegroundWindow` | `windows` crate directly | Must satisfy the foreground-activation rules | Windows may refuse and flash the taskbar button instead; activation after a both-Alt trigger is not verified |

On switching accessibility on: Chromium-based browsers create their UI Automation provider when a client asks for it, Electron documents no outside switch for Windows, and no source read names an app that AppCap has to force on from outside. None of this was tested (section 3).

## Terms used in this document

**AppCap's own words.** A *capture* is everything one trigger produces: a *screenshot*, the *window text* (including *off-screen text*, the part scrolled out of view) and the *app context* (app name, window title, and document path or URL where available), all for one *target window*. The *agent* is the coding agent that receives the capture. *Delivery* is placing the capture in the agent's input without sending it. These come from `GLOSSARY.md`.

**Foreground window.** This is Windows' name for the window the user is working with. Windows' foreground window at the moment of the trigger is what AppCap calls the target window. This document says "foreground" only when naming the Windows concept or a Windows rule.

**Window handle (HWND).** The number Windows uses to identify one window.

**UI Automation (UIA).** Windows' accessibility API. An app (the *provider*) describes its interface as a tree of *elements*; another program (the *client*) reads that tree. AppCap would be a client.

**Control pattern.** A set of operations a UIA element can support. The *Text pattern* exposes a control's text; the *Value pattern* exposes a single value such as the contents of an address bar.

**Integrity level.** A label Windows puts on every process. Standard processes run at *medium*; processes started with "Run as administrator" run at *high* ([Mandatory Integrity Control](https://learn.microsoft.com/en-us/windows/win32/secauthz/mandatory-integrity-control)). An app running at high is called *elevated* here.

**User Interface Privilege Isolation (UIPI).** The Windows rule set that stops a lower-integrity process from driving the windows of a higher-integrity one ([New UAC Technologies for Windows Vista](https://learn.microsoft.com/en-us/previous-versions/bb756960(v=msdn.10))).

**UIAccess.** A manifest flag that lets a signed, securely installed accessibility tool cross that boundary ([Security Considerations for Assistive Technologies](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-securityoverview)).

**Windows.Graphics.Capture (WGC).** The Windows API that hands an app the frames of one window or one display.

**Unpackaged app.** A normal `.exe` that is not installed as an MSIX package and so has no package manifest. A Rust binary is unpackaged unless someone packages it.

## 0. The binding layer: the `windows` crate

Every capability below is reachable from Rust through Microsoft's own `windows` crate, which provides typed bindings for C-style, COM and WinRT APIs ([windows-rs README](https://github.com/microsoft/windows-rs)). Its sibling `windows-sys` covers only C-style functions, so it cannot reach UI Automation (COM) or Windows.Graphics.Capture (WinRT).

- Current version is 0.101.0, released 2026-11-30; the previous release was 0.62.2 on 2025-10-06. It is licensed MIT OR Apache-2.0, needs Rust 1.85, and has about 480 million downloads ([crates.io](https://crates.io/crates/windows)).
- The jump from 0.62 to 0.101 was deliberate: the release notes say all crates in the project now share one version number ([release 101](https://github.com/microsoft/windows-rs/releases/tag/101)).
- APIs are switched on by Cargo features named after Windows namespaces. The features AppCap needs are all present in 0.101.0: `Win32_UI_Accessibility`, `Graphics_Capture`, `Win32_System_WinRT_Graphics_Capture`, `Win32_UI_Input_KeyboardAndMouse`, `Win32_UI_WindowsAndMessaging`, `Win32_System_DataExchange`, `Win32_Graphics_Dwm` and `Win32_System_Threading` ([Cargo.toml](https://github.com/microsoft/windows-rs/blob/HEAD/crates/libs/windows/Cargo.toml)).
- Maturity: maintained by Microsoft and very widely used, but still version 0.x, and releases regularly change the API. The release 101 notes list several behaviour changes.
- The API reference lives at [microsoft.github.io/windows-docs-rs](https://microsoft.github.io/windows-docs-rs/doc/windows/Win32/UI/Accessibility/struct.IUIAutomation.html), not on docs.rs. On 2026-12-21 that site still showed version 0.62.2, so it lags the published crate.

**Version skew matters for the workspace.** The published releases of the higher-level crates ask for different `windows` versions: [`xcap` 0.11.0](https://crates.io/crates/xcap/0.11.0/dependencies), [`uiautomation` 0.26.0](https://crates.io/crates/uiautomation/0.26.0/dependencies) and [`x-win` 5.8.1](https://crates.io/crates/x-win/5.8.1/dependencies) use 0.101.0; [`windows-capture` 2.0.1](https://crates.io/crates/windows-capture/2.0.1/dependencies) uses 0.62.2; [`enigo` 0.6.1](https://crates.io/crates/enigo/0.6.1/dependencies) uses 0.61; [`handy-keys` 0.3.6](https://crates.io/crates/handy-keys/0.3.6/dependencies) uses 0.58; [`active-win-pos-rs` 0.11.0](https://crates.io/crates/active-win-pos-rs/0.11.0/dependencies) uses 0.48. A repository's latest source can differ from its latest release, and `xcap` itself was on 0.62 until the 0.11.0 release of 2026-12-22 ([0.10.2 dependencies](https://crates.io/crates/xcap/0.10.2/dependencies)). Cargo compiles semver-incompatible versions separately, and types from one version cannot be passed to another. This is an argument for calling the `windows` crate directly wherever the code is small.

**Consent in general.** None of the Microsoft pages read for window lookup, hooks, hotkeys, UI Automation, the clipboard or synthetic input describes a consent prompt for an ordinary desktop process. The only consent mechanism found is the one for removing the capture border (section 2). The limits on Windows come from integrity levels (section 7), not from per-app permissions.

## 1. Identifying the target window and its owning app

**System API.**

- [`GetForegroundWindow`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getforegroundwindow) returns the handle of the foreground window. It can return nothing "in certain circumstances, such as when a window is losing activation", so AppCap must handle an empty result.
- [`GetWindowThreadProcessId`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getwindowthreadprocessid) gives the identifier of the process that created the window.
- [`QueryFullProcessImageNameW`](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-queryfullprocessimagenamew) gives that process's executable path. It needs a process handle opened with `PROCESS_QUERY_LIMITED_INFORMATION`, the weakest query right, which is the only query right still allowed against protected processes ([Process Security and Access Rights](https://learn.microsoft.com/en-us/windows/win32/procthread/process-security-and-access-rights)).
- [`DwmGetWindowAttribute`](https://learn.microsoft.com/en-us/windows/win32/api/dwmapi/ne-dwmapi-dwmwindowattribute) with `DWMWA_EXTENDED_FRAME_BOUNDS` gives the window's visible rectangle in screen space, and `DWMWA_CLOAKED` tells whether a window is hidden by the system.

**Rust route.** These are a handful of plain function calls, all in the `windows` crate. Ready-made wrappers exist:

- [`x-win`](https://crates.io/crates/x-win) 5.8.1 (2026-12-09, MIT, about 44 thousand downloads) returns the window title, process id, executable path and name. Its source uses `PROCESS_QUERY_LIMITED_INFORMATION` and has a special path for Store apps ([win32/api.rs](https://github.com/miniben-90/x-win/blob/HEAD/x-win-rs/src/win32/api.rs)).
- [`xcap`](https://crates.io/crates/xcap) 0.11.0 exposes title, process id, app name and an `is_focused` check on its `Window` type ([impl_window.rs](https://github.com/nashaofu/xcap/blob/HEAD/src/windows/impl_window.rs)).
- [`windows-capture`](https://crates.io/crates/windows-capture) has `Window::foreground()`, which wraps `GetForegroundWindow` ([window.rs](https://github.com/NiiightmareXD/windows-capture/blob/HEAD/src/window.rs)).
- [`active-win-pos-rs`](https://crates.io/crates/active-win-pos-rs) 0.11.0 (2026-05-26) does the same job but still depends on `windows` 0.48.

**Consent or privilege.** None found.

**Failure cases.**

- **Store apps.** Windows hosts Store (UWP) apps inside a shared process named `ApplicationFrameHost`, so the process that owns the top-level window is the host, not the app. `x-win` handles this with a deeper search when the process name is `applicationframehost` ([win32/api.rs](https://github.com/miniben-90/x-win/blob/HEAD/x-win-rs/src/win32/api.rs)). This comes from crate source; no Microsoft page describing it was read.
- **No foreground window.** The return value can be empty, as above.
- **Elevated target.** See section 7. Whether a non-elevated AppCap can open an elevated process even for the limited query right was not verified.
- **The trigger must not change focus.** The prior-art project windows-appshots notes that it has no capture button in its tray menu because opening the notification area changes the foreground window ([README](https://github.com/brianmulder/windows-appshots/blob/HEAD/README.md)). AppCap should read the foreground window first thing in the trigger handler, before showing any interface of its own.

## 2. Taking a screenshot of the target window

### The recommended API: Windows.Graphics.Capture

**System API.** [Windows.Graphics.Capture](https://learn.microsoft.com/en-us/windows/apps/develop/media-authoring-processing/screen-capture) delivers frames of one window or one display as Direct3D textures. The steps are: make a capture item for the window, make a frame pool, start a session, take the first frame, close the session.

- The namespace arrived in Windows 10 version 1803, build 17134 ([GraphicsCaptureSession](https://learn.microsoft.com/en-us/uwp/api/windows.graphics.capture.graphicscapturesession)).
- A desktop program can make a capture item straight from a window handle, with no picker dialog, using [`IGraphicsCaptureItemInterop::CreateForWindow`](https://learn.microsoft.com/en-us/windows/win32/api/windows.graphics.capture.interop/nf-windows-graphics-capture-interop-igraphicscaptureiteminterop-createforwindow). This needs Windows 10 version 1903, build 18362. Microsoft's announcement describes it as the route for Win32 apps ([New Ways to do Screen Capture](https://blogs.windows.com/windowsdeveloper/2019/09/16/new-ways-to-do-screen-capture/)).
- Cursor capture can be switched off from Windows 10 version 2004, build 19041 ([GraphicsCaptureSession version history](https://learn.microsoft.com/en-us/uwp/api/windows.graphics.capture.graphicscapturesession)).
- `GraphicsCaptureSession.IsSupported()` reports whether the device can capture at all; Microsoft says hardware requirements are one reason it might not ([Screen capture](https://learn.microsoft.com/en-us/windows/apps/develop/media-authoring-processing/screen-capture)).

### The yellow capture border

Windows draws a yellow border around whatever is being captured, for as long as a capture session is active ([Screen capture](https://learn.microsoft.com/en-us/windows/apps/develop/media-authoring-processing/screen-capture)). This is the only on-screen capture indicator found in the sources. Whether it can be removed depends on the Windows version:

- The switch is the [`IsBorderRequired`](https://learn.microsoft.com/en-us/uwp/api/windows.graphics.capture.graphicscapturesession.isborderrequired) property. It was introduced in build 20348.
- No Windows 10 desktop release reaches that build. The newest is 22H2, build 19045, and the long-term servicing editions are older (builds 19044, 17763 and earlier) ([Windows 10 release information](https://learn.microsoft.com/en-us/windows/release-health/release-information)). The same page records that Windows 10 reached end of support on 2025-10-14. So **on Windows 10 the border cannot be turned off**, and it will flash around the target window for the length of the capture session. The `xcap` source says the same in a comment: the call needs Windows 11 and may fail on older builds ([wgc.rs](https://github.com/nashaofu/xcap/blob/HEAD/src/windows/wgc.rs)).
- On Windows 11, Microsoft documents that the app must first get the user's consent by calling [`GraphicsCaptureAccess.RequestAccessAsync`](https://learn.microsoft.com/en-us/uwp/api/windows.graphics.capture.graphicscaptureaccess.requestaccessasync) with the `Borderless` kind, "which displays a prompt to the user", and that the app must declare the `graphicsCaptureWithoutBorder` capability in its package manifest. If the user says no, setting the property still succeeds but is ignored. If any other app capturing the same window requires the border, the border is shown ([IsBorderRequired remarks](https://learn.microsoft.com/en-us/uwp/api/windows.graphics.capture.graphicscapturesession.isborderrequired)).
- The capability requirement is written for packaged apps. Microsoft's capability reference says most capability scenarios apply only to apps with package identity ([App capability declarations](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/app-capability-declarations)). What an unpackaged program experiences is **not documented**. Two unpackaged programs show the pattern in practice: a sample by the Microsoft engineer who wrote the 2019 announcement calls `RequestAccessAsync(Borderless)` and then sets the property, with a comment that user or system policy may deny it ([Win32CaptureSample App.cpp](https://github.com/robmikh/Win32CaptureSample/blob/HEAD/Win32CaptureSample/App.cpp)), and OBS Studio does the same ([winrt-capture.cpp](https://github.com/obsproject/obs-studio/blob/HEAD/libobs-winrt/winrt-capture.cpp)). Whether a prompt appears for an unpackaged app, and what it looks like, was not verified.
- Whether the border's pixels can end up inside the captured frame was not stated in any source read.

### Rust route

- [`windows-capture`](https://crates.io/crates/windows-capture) 2.0.1 (2026-08-08, MIT, 62 releases since 2023, about 4.2 million downloads, repository active in December 2026). It wraps Windows.Graphics.Capture, including the Direct3D setup, and can save a frame or return its raw pixels ([README](https://github.com/NiiightmareXD/windows-capture/blob/c7d106448eb9d9b251345c39047711e1cd408ae2/README.md)). Its settings include border, cursor, secondary windows and update interval; it checks whether the running Windows supports each and returns a named error such as `BorderConfigUnsupported` if not ([graphics_capture_api.rs](https://github.com/NiiightmareXD/windows-capture/blob/c7d106448eb9d9b251345c39047711e1cd408ae2/src/graphics_capture_api.rs)). It sets `IsBorderRequired` but does **not** call `RequestAccessAsync`; the source of the 2.0.1 release never mentions `GraphicsCaptureAccess`. If the consent call turns out to matter for unpackaged apps, AppCap would have to make it itself. The crate is built around a session with a callback per frame, which is more machinery than one screenshot needs. The release depends on `windows` 0.62.2; the repository switched to bindings of its own in December 2026, not yet released.
- [`xcap`](https://crates.io/crates/xcap) 0.11.0 (2026-12-22, Apache-2.0 only, 54 releases since 2024, about 3.8 million downloads, several of them in December 2026). It is cross-platform, which fits AppCap's three-system goal. On Windows its window screenshot uses the older GDI route by default and Windows.Graphics.Capture only when the `wgc` Cargo feature is on ([capture.rs](https://github.com/nashaofu/xcap/blob/v0.11.0/src/windows/capture.rs)). Its WGC path asks for no border and no cursor on a best-effort basis, without requesting consent, and gives up after three seconds ([wgc.rs](https://github.com/nashaofu/xcap/blob/v0.11.0/src/windows/wgc.rs)).
- The `windows` crate directly. Possible, but it means writing the Direct3D 11 device, frame pool and texture read-back by hand.
- Not recommended: [`scap`](https://crates.io/crates/scap) has had no stable release since 0.0.8 in December 2024 and no repository activity since August 2025; [`screenshots`](https://crates.io/crates/screenshots) had its last release in March 2024.

### Older alternatives

- [`PrintWindow`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-printwindow) asks the target app to paint itself into a bitmap. Microsoft documents that it is synchronous, that the owning app does the rendering, and only one flag, `PW_CLIENTONLY`. Both `xcap` ([gdi.rs](https://github.com/nashaofu/xcap/blob/v0.11.0/src/windows/gdi.rs)) and windows-appshots ([AppshotCapture.cs](https://github.com/brianmulder/windows-appshots/blob/HEAD/native/AppshotCapture.cs)) pass an undocumented flag value of 2, which windows-appshots names `PW_RENDERFULLCONTENT`. When it fails they differ: `xcap` tries flag values 0 and 4 and then copies from the window's own device context, while windows-appshots copies pixels off the screen. The windows-appshots README lists the consequences: the screen-copy fallback can include overlapping windows or notifications, and GPU-composited apps may give incomplete pixels ([README](https://github.com/brianmulder/windows-appshots/blob/HEAD/README.md)). The capture border is a Windows.Graphics.Capture feature; the `PrintWindow` page mentions none, so this route is a candidate for a border-free screenshot on Windows 10, at the cost of those gaps.
- The [Desktop Duplication API](https://learn.microsoft.com/en-us/windows/win32/direct3ddxgi/desktop-dup-api) gives the image of the whole desktop, not one window, so a window would have to be cropped out and anything overlapping it would be included.

### Consent or privilege

None to capture. Border removal needs consent as described above.

### Failure cases

- **Protected windows.** An app can exclude its own windows from capture with [`SetWindowDisplayAffinity`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setwindowdisplayaffinity). With `WDA_MONITOR` the window appears with no content; with `WDA_EXCLUDEFROMCAPTURE` (Windows 10 version 2004 onward) it does not appear at all. AppCap will get a blank or missing screenshot for such windows, by design of the target app.
- **High dynamic range displays.** Microsoft warns that with HD colour enabled, capturing into the usual 8-bit pixel format can look washed out, and a 16-bit float format plus tone mapping may be needed ([Screen capture](https://learn.microsoft.com/en-us/windows/apps/develop/media-authoring-processing/screen-capture)).
- **Frame size.** The texture is the size the frame pool was created with; if the window is smaller, the rest of the texture is undefined, so the frame's reported content size must be used to crop ([Screen capture](https://learn.microsoft.com/en-us/windows/apps/develop/media-authoring-processing/screen-capture)).
- **Old Windows 10 builds.** The window-handle route needs build 18362. Windows 10 Enterprise LTSC 2019 is build 17763, so AppCap would need another route there or would not support it.
- **Elevated target, secure desktop.** Not verified for Windows.Graphics.Capture; see section 7.
- **Licence.** `xcap` is Apache-2.0 only, while AppCap is dual MIT / Apache-2.0. This is noted as a fact for whoever decides on dependencies; no legal conclusion is drawn here.

## 3. Reading window text through UI Automation

### System API

- Start from the target window's handle with [`IUIAutomation::ElementFromHandle`](https://learn.microsoft.com/en-us/windows/win32/api/uiautomationclient/nf-uiautomationclient-iuiautomation-elementfromhandle), then visit the elements beneath it, either with a tree walker or with `FindAll` over a subtree ([Obtaining UI Automation Elements](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-obtainingelements)).
- The tree comes in three views: raw (everything), control (interactive elements) and content (elements that carry information) ([Obtaining UI Automation Elements](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-obtainingelements)).
- Text lives in three places: an element's Name property, an element's Value pattern, and the Text pattern. Microsoft requires the Edit and Document control types to support the Text pattern ([About the Text and TextRange Control Patterns](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-about-text-and-textrange-patterns)).
- All UIA calls should be made from a dedicated thread that owns no windows and has initialised COM as multithreaded; Microsoft warns that calling from an interface thread can be very slow or hang ([Understanding Threading Issues](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-threading)).

### Off-screen text

- The Text pattern's [`DocumentRange`](https://learn.microsoft.com/en-us/windows/win32/api/uiautomationclient/nf-uiautomationclient-iuiautomationtextpattern-get_documentrange) covers the main text of the whole document, and [`GetText`](https://learn.microsoft.com/en-us/windows/win32/api/uiautomationclient/nf-uiautomationclient-iuiautomationtextrange-gettext) returns it, with an optional maximum length. Microsoft's guidance to app authors is that a provider should, whenever possible, expose the entire text of a document including text outside the viewport ([About the Text and TextRange Control Patterns](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-about-text-and-textrange-patterns)). So off-screen text in a text control or document is available **when the app follows that guidance**. Headers, footnotes and annotations may be left out.
- [`GetVisibleRanges`](https://learn.microsoft.com/en-us/windows/win32/api/uiautomationclient/nf-uiautomationclient-iuiautomationtextpattern-getvisibleranges) returns only the spans currently in view. Comparing it with the document range is the documented way to tell on-screen text from off-screen text.
- For elements that are not text controls, the [`IsOffscreen`](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-automation-element-propids) property says whether an element is scrolled or collapsed out of view. Such elements stay in the tree.
- **Virtualised lists are the exception.** Controls with many items often keep only the visible items in memory. Microsoft states that virtualised items do not exist in the UIA tree, so their information is not available until the client asks the control to realise each one ([Working with Virtualized Items](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-workingwithvirtualizeditems)). Realising items can scroll the target app, which AppCap is not supposed to do (controlling the captured app is out of scope). As an inference, expect long lists, grids and chat histories to yield only what is on screen or near it. Text documents can fare better: Microsoft's Text pattern guidance says that where a document is virtualised but its whole text stream is still available, `DocumentRange` covers the entire document, and only the embedded objects need realising ([About the Text and TextRange Control Patterns](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-about-text-and-textrange-patterns)).

### Which apps need accessibility switched on

**Chromium-based browsers (Chrome, Edge and others).**

- Chromium's accessibility is off by default and turns on automatically on demand ([Chromium accessibility overview](https://chromium.googlesource.com/chromium/src/+/main/docs/accessibility/overview.md)).
- The trigger on Windows is the request itself. Chromium's window code answers the system message that UIA sends to find a provider; when a UIA client asks and the native provider is enabled, Chromium creates and returns its UIA root ([legacy_render_widget_host_win.cc](https://chromium.googlesource.com/chromium/src/+/main/content/browser/renderer_host/legacy_render_widget_host_win.cc)). So AppCap does not have to set a special attribute first, unlike on macOS.
- Since Chrome 138, Chromium-based browsers on Windows ship a native UIA provider enabled by default. Before that, UIA clients reached Chromium through a Windows-run layer that translated its older accessibility data, which Google describes as slower and less reliable. An enterprise policy, `UiAutomationProviderEnabled`, could revert to the old mode through Chrome 146 ([Native UI Automation for Windows in Chromium](https://developer.chrome.com/blog/windows-uia-support-update)).
- Chromium implements the Text pattern, as shown by its provider source files ([ui/accessibility/platform](https://chromium.googlesource.com/chromium/src/+/main/ui/accessibility/platform/)).
- The command-line flag `--force-renderer-accessibility` forces accessibility on from launch ([Chromium accessibility overview](https://chromium.googlesource.com/chromium/src/+/main/docs/accessibility/overview.md)). AppCap cannot add a flag to a browser that is already running, so this is a troubleshooting aid for users, not a mechanism.
- Not verified: whether the very first read after accessibility switches on returns the complete page. Chromium builds the web page's tree in a separate renderer process, so a first read may be partial. This needs a prototype.

**Electron apps (VS Code, Slack, Discord and many others).** Electron embeds Chromium, so the same mechanism applies, with these documented differences:

- Electron says its apps enable accessibility automatically when assistive technology is detected, and refers to Chrome's documentation for how ([Electron accessibility tutorial](https://www.electronjs.org/docs/latest/tutorial/accessibility)).
- The manual switch, `app.setAccessibilitySupportEnabled`, is called from inside the app, is off by default, and comes with a warning that building the tree can significantly affect performance ([Electron app API](https://www.electronjs.org/docs/latest/api/app)). AppCap cannot call it.
- Electron documents a way for outside tools to switch accessibility on only for macOS. It documents none for Windows ([Electron accessibility tutorial](https://www.electronjs.org/docs/latest/tutorial/accessibility)), and `--force-renderer-accessibility` is not in Electron's list of supported switches ([command-line switches](https://www.electronjs.org/docs/latest/api/command-line-switches)).
- Each Electron app ships its own Chromium, so whether it has the native UIA provider depends on the Chromium version inside that app. This was not checked per app.
- Not verified: that a plain UIA request from AppCap is enough to make every Electron app expose its window text.

**Firefox.** Mozilla announced on 2025-08-26 its intent to turn native UIA on by default in Firefox 143, controlled by the preference `accessibility.uia.enable` ([Intent to ship: Windows UI Automation](https://groups.google.com/a/mozilla.org/g/dev-platform/c/qljNUMTNtyA)). Whether it shipped as planned was not checked against Firefox release notes.

**Other apps.** UIA only returns what the app's provider exposes. Microsoft's own frameworks expose their controls through UIA, and Windows bridges older accessibility data from classic Win32 controls ([UI Automation Overview](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-uiautomationoverview)). Apps that draw their own interface without implementing a provider, such as games, expose little or nothing. Java and Qt apps were not researched.

### Rust route

- [`uiautomation`](https://crates.io/crates/uiautomation) 0.26.0 (2026-12-12, Apache-2.0 only, 125 releases since 2022, about 1.3 million downloads, one maintainer, no open issues). It wraps elements, tree walkers, cache requests, `find_all_build_cache`, and the Text pattern including `get_document_range`, `get_visible_ranges` and `get_text(max_length)` ([core.rs](https://github.com/leexgone/uiautomation-rs/blob/HEAD/crates/uiautomation/src/core.rs), [patterns.rs](https://github.com/leexgone/uiautomation-rs/blob/HEAD/crates/uiautomation/src/patterns.rs)). One gap matters: it creates the older automation object and exposes no setter for UIA's timeouts (section 8), although it can wrap an automation object that the caller has created and configured. Its default features include keyboard input and control wrappers that AppCap does not need.
- The `windows` crate directly, with the `Win32_UI_Accessibility` feature. More verbose, but gives the timeouts and avoids a second dependency.
- Not applicable: [AccessKit](https://github.com/AccessKit/accesskit) is for UI toolkits that want to *expose* their own interface to accessibility APIs. It is the provider side, not a client for reading other apps.

### Consent or privilege

None when the target runs at the same integrity level. A client without UIAccess "cannot access elevated process UI" ([Security Considerations for Assistive Technologies](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-securityoverview)); see section 7.

### Failure cases

- App exposes no text, or only on-screen items (virtualisation), as above.
- Elevated target: no access.
- Password fields: the `IsPassword` property marks protected content, and reading the Value of such a field may raise an error ([property identifiers](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-automation-element-propids)). AppCap should skip them. windows-appshots suppresses Value and Text for these controls ([README](https://github.com/brianmulder/windows-appshots/blob/HEAD/README.md)).
- Slow or hung providers: section 8.

## 4. Reading app context

| Part of app context | How | Source |
| --- | --- | --- |
| Window title | `GetWindowTextW`; for a window in another process it returns the caption without sending the app a message, so it does not hang on a busy app | [GetWindowTextW](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getwindowtextw) |
| Executable path | `QueryFullProcessImageNameW`, as in section 1 | [QueryFullProcessImageNameW](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-queryfullprocessimagenamew) |
| App name | The `FileDescription` string in the executable's version resource, falling back to the file name. Both `xcap` and `x-win` do this | [xcap impl_window.rs](https://github.com/nashaofu/xcap/blob/HEAD/src/windows/impl_window.rs), [x-win api.rs](https://github.com/miniben-90/x-win/blob/HEAD/x-win-rs/src/win32/api.rs) |
| Browser URL | UI Automation; two approaches below | see below |
| Document path | No general API found | see below |

**Browser URL.** Two approaches were found, both through UI Automation and both dependent on browser internals:

1. *Read the page's document element.* Chromium's Windows accessibility code returns the page URL as the value of a document node ([ax_platform_node_win.cc](https://chromium.googlesource.com/chromium/src/+/main/ui/accessibility/platform/ax_platform_node_win.cc), function `GetValueAttributeAsBstr`). This covers Chromium-based browsers and, in principle, Electron apps. It was read in source only; whether the Value pattern is reported as available on that element was not verified.
2. *Read the address bar.* `x-win` finds the address bar by browser-specific identifiers: the element with automation id `urlbar-input` in Firefox, `view_1022` or `view_1020` in Edge, and for other Chromium browsers a control-type search with a fallback to the edit box whose access key is Ctrl+L ([x-win api.rs](https://github.com/miniben-90/x-win/blob/HEAD/x-win-rs/src/win32/api.rs)). These identifiers are not a published contract and can change with any browser release. An address bar also shows whatever the user is typing, which may not be the page's URL.

Both approaches need the browser's accessibility tree, so they cost the same switch-on as reading window text.

**Document path.** No Windows API was found that gives "the file this window is showing" for an arbitrary app. Microsoft's list of UIA element properties contains no document-path or URL property ([property identifiers](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-automation-element-propids)). On Windows the document path will usually be unavailable, apart from what an app puts in its window title. App-specific routes (File Explorer's and Office's own automation interfaces) exist but were not researched.

**Rust route.** `windows` crate for title, path and version resource. `x-win` if its browser heuristics are wanted, either as a dependency or as a reference.

**Consent or privilege.** None found.

**Failure cases.** A window with no caption gives an empty title. The URL routes can break with any browser release, and an address bar may hold half-typed text. The UI Automation routes do not work on elevated targets (section 7). The document path will normally be missing.

## 5. The trigger: both Alt keys, and a custom hotkey

The parity target, Appshots, is triggered on Windows by pressing both Alt keys, with a custom hotkey configurable in settings ([Appshots documentation](https://learn.chatgpt.com/codex/appshots)).

### A custom hotkey: `RegisterHotKey`

**System API.** [`RegisterHotKey`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-registerhotkey) registers a system-wide combination of modifiers plus one key. When the user presses it, Windows posts a [`WM_HOTKEY`](https://learn.microsoft.com/en-us/windows/win32/inputdev/wm-hotkey) message to the registering thread, which must run a message loop.

**Limits.**

- The modifier flags mean "either Alt", "either Ctrl" and so on. Left and right cannot be told apart, so `RegisterHotKey` cannot express "both Alt keys". Whether registering a modifier key itself as the main key works is not documented and was not verified.
- Registration typically fails if another program already holds the combination. AppCap must report this to the user.
- Combinations with the Windows key are reserved for the system, and F12 is reserved for the debugger.
- **Benefit for delivery:** a Microsoft engineer's blog states that a program whose registered hotkey was just pressed is given permission to change the foreground window, and that calling `SetForegroundWindow` from the hotkey handler works ([Pressing a registered hotkey gives you the foreground activation love](https://devblogs.microsoft.com/oldnewthing/20090226-00/?p=19013)). See section 6.

**Rust route.** [`global-hotkey`](https://crates.io/crates/global-hotkey) 0.11.0 (2026-12-03, Apache-2.0 OR MIT, about 10 million downloads, maintained by the Tauri project, 24 open issues). On Windows it calls `RegisterHotKey` with the no-repeat flag and maps a failed registration to an `AlreadyRegistered` error ([platform_impl/windows/mod.rs](https://github.com/tauri-apps/global-hotkey/blob/HEAD/src/platform_impl/windows/mod.rs)). A hotkey must have a main key; modifier-only hotkeys are not possible ([hotkey.rs](https://github.com/tauri-apps/global-hotkey/blob/HEAD/src/hotkey.rs)). It needs a Win32 message loop on the thread that created the manager ([README](https://github.com/tauri-apps/global-hotkey/blob/HEAD/README.md)). It also covers macOS and Linux (X11 only).

### Both Alt keys: a low-level keyboard hook

**System API.** A low-level keyboard hook, installed with [`SetWindowsHookExW`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setwindowshookexw) and `WH_KEYBOARD_LL`, receives every key press and release system-wide. Each event carries a virtual-key code, and left Alt (`VK_LMENU`) and right Alt (`VK_RMENU`) have different codes ([Virtual-Key Codes](https://learn.microsoft.com/en-us/windows/win32/inputdev/virtual-key-codes)). AppCap would track both and fire when both are down.

- The callback runs in AppCap's own process, on the thread that installed the hook, and that thread must run a message loop. Nothing is injected into other processes ([LowLevelKeyboardProc](https://learn.microsoft.com/en-us/windows/win32/winmsg/lowlevelkeyboardproc)).
- The callback must return quickly. If it exceeds a timeout, which is at most one second on Windows 10 version 1709 and later, Windows **silently removes the hook** and the program is not told ([LowLevelKeyboardProc](https://learn.microsoft.com/en-us/windows/win32/winmsg/lowlevelkeyboardproc)). Capture work must therefore be handed to another thread, never done in the callback.
- Each event also says whether it was injected by software ([KBDLLHOOKSTRUCT](https://learn.microsoft.com/en-us/windows/win32/api/winuser/ns-winuser-kbdllhookstruct)), so AppCap can ignore its own synthetic keystrokes.

**Alternative: Raw Input.** Microsoft's hook documentation says that in most cases a program should monitor raw input instead of using low-level hooks ([LowLevelKeyboardProc](https://learn.microsoft.com/en-us/windows/win32/winmsg/lowlevelkeyboardproc)). Registering a keyboard with the `RIDEV_INPUTSINK` flag delivers key events even when the program is not in the foreground ([RAWINPUTDEVICE](https://learn.microsoft.com/en-us/windows/win32/api/winuser/ns-winuser-rawinputdevice)). Raw Input can observe keys but cannot swallow them, which is fine for AppCap if the Alt presses may pass through to the target app.

**Rust route.**

- The `windows` crate directly. The hook is one install call, one callback and a message loop.
- [`handy-keys`](https://crates.io/crates/handy-keys) 0.3.6 (2026-12-04, MIT, first published January 2026, about 190 thousand downloads, 40 GitHub stars). It uses low-level hooks on Windows, supports modifier-only hotkeys, and tracks left and right modifiers as separate flags ([README](https://github.com/handy-computer/handy-keys/blob/HEAD/README.md), [modifiers.rs](https://github.com/handy-computer/handy-keys/blob/HEAD/src/types/modifiers.rs)). One catch: in its hotkey matcher, a hotkey with both the left-Alt and right-Alt flags means "either Alt", not "both at once" ([modifiers.rs](https://github.com/handy-computer/handy-keys/blob/HEAD/src/types/modifiers.rs)). AppCap would have to use its lower-level key listener and do the both-held check itself. The crate is young and depends on `windows` 0.58. Its Windows source is valuable as a catalogue of real-world problems, listed below.
- Not recommended: [`rdev`](https://crates.io/crates/rdev) had its last release in June 2023 and is built on the old `winapi` bindings ([Cargo.toml](https://github.com/Narsil/rdev/blob/HEAD/Cargo.toml)). `win-hotkeys` and `livesplit-hotkey` exist but were not examined.

**Consent or privilege.** None. `handy-keys` states that on Windows no special permissions are required ([README](https://github.com/handy-computer/handy-keys/blob/HEAD/README.md)).

**Failure cases.**

- **AltGr keyboard layouts.** Most international layouts turn the right Alt key into AltGr, an extra shift key used to type characters ([Why Ctrl+Alt shouldn't be used as a shortcut modifier](https://devblogs.microsoft.com/oldnewthing/20040329-00/?p=40003)). On those layouts pressing it produces a left-Ctrl press together with a right-Alt press, and the right-Alt event is not treated as a normal Alt key ([Hot Keys and altGr](https://learn.microsoft.com/en-us/archive/blogs/murrays/hot-keys-and-altgr)). `handy-keys` filters out this extra Ctrl explicitly ([keycode.rs](https://github.com/handy-computer/handy-keys/blob/HEAD/src/platform/windows/keycode.rs)). For AppCap this means: on German, French, Spanish and many other layouts, "both Alt keys" is really "Alt plus AltGr", it arrives with a phantom Ctrl, and users of those layouts press AltGr constantly while typing. The both-Alt trigger needs explicit design and testing on such a layout.
- **Alt activates menus.** Pressing and releasing Alt with no other key makes Windows or the app focus the menu bar. `handy-keys` documents this and works around it by injecting an inert key ([listener.rs](https://github.com/handy-computer/handy-keys/blob/HEAD/src/platform/windows/listener.rs)). A both-Alt press may leave the target window with its menu bar activated unless AppCap deals with it.
- **Elevated window in focus.** Microsoft's PowerToys documentation says that when an elevated app has focus, a non-elevated PowerToys cannot intercept certain keystrokes ([PowerToys administrator mode](https://learn.microsoft.com/en-us/windows/powertoys/administrator)). `GetAsyncKeyState` likewise fails when UIPI blocks access to the foreground thread ([GetAsyncKeyState](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getasynckeystate)). So expect the both-Alt trigger not to fire while an elevated window has focus. Neither the hook documentation nor any other source read states this for low-level keyboard hooks specifically, so it is not verified.
- **Lock screen and sleep.** `handy-keys` reinstalls its hooks after unlock, reconnect and resume "in case Windows silently removed them", and re-reads modifier state because key releases on the lock screen never reach the hook ([listener.rs](https://github.com/handy-computer/handy-keys/blob/HEAD/src/platform/windows/listener.rs)). A hand-written hook needs the same care.
- **Foreground permission.** No source says that receiving a key event through a hook gives the program permission to change the foreground window, as a registered hotkey does. See section 6.

## 6. Delivery mechanics: clipboard, paste keystroke, bringing the agent to the front

This section gives the Windows facts only. How AppCap shapes a capture for delivery is for the delivery ticket.

### Putting a screenshot and text on the clipboard

**System API.** [`OpenClipboard`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-openclipboard), `EmptyClipboard`, `SetClipboardData`, `CloseClipboard`. The relevant [standard formats](https://learn.microsoft.com/en-us/windows/win32/dataxchg/standard-clipboard-formats) are `CF_UNICODETEXT` for text, `CF_DIB` and `CF_DIBV5` for bitmaps, and `CF_HDROP` for a list of files. Apps can also register named formats such as `PNG` and `HTML Format` ([Clipboard Formats](https://learn.microsoft.com/en-us/windows/win32/dataxchg/clipboard-formats)).

**The central limit.** The clipboard can hold several formats at once, but Windows defines them as *the same information in different formats*, and a window that pastes typically takes the first format it recognises ([Clipboard Formats](https://learn.microsoft.com/en-us/windows/win32/dataxchg/clipboard-formats)). So AppCap can put a bitmap and text on the clipboard together, but **one paste keystroke gives the agent one of them, chosen by the agent**. A terminal will take text; an app that accepts pictures may take the bitmap and ignore the text. Delivering a three-part capture as one unit therefore needs either a single representation that carries everything (for example text that refers to files, or a file list), or more than one paste. Windows Terminal binds both Ctrl+V and Ctrl+Shift+V to its paste action ([Windows Terminal actions](https://learn.microsoft.com/en-us/windows/terminal/customize-settings/actions)); what each agent does with a pasted bitmap or file list was not researched here.

**Rust route.**

- [`arboard`](https://crates.io/crates/arboard) 3.7.0 (2026-10-15, MIT OR Apache-2.0, about 86 million downloads, maintained by 1Password staff). It sets text, HTML, a bitmap or a file list. For a bitmap it writes PNG first and `CF_DIBV5` second, because some programs take the first format they find. **Every set call empties the clipboard first**, so arboard cannot put a bitmap and text on the clipboard together. It retries opening the clipboard with five-millisecond pauses because another program often holds it briefly ([platform/windows.rs](https://github.com/1Password/arboard/blob/HEAD/src/platform/windows.rs)). It is cross-platform.
- [`clipboard-win`](https://crates.io/crates/clipboard-win) 5.5.0 (2026-12-05, BSL-1.0 licence, about 95 million downloads, 72 releases since 2015). Windows-only, lower level, and the one that can write several formats in a single open clipboard: `raw::set_without_clear`, `raw::set_string_with`, `raw::set_bitmap_with`, `raw::set_file_list_with` and `register_format` ([raw.rs](https://github.com/DoumanAsh/clipboard-win/blob/HEAD/src/raw.rs)). arboard is built on it.

**Consent or privilege.** None. The clipboard is one of the few things shared between processes at different integrity levels ([New UAC Technologies for Windows Vista](https://learn.microsoft.com/en-us/previous-versions/bb756960(v=msdn.10))), so a capture placed there is readable by an elevated agent even when AppCap cannot send it a keystroke.

**Failure cases.**

- `OpenClipboard` fails while another window has the clipboard open; retry is required ([OpenClipboard](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-openclipboard)).
- **Clipboard history and cloud sync.** Windows can keep a history of clipboard items and synchronise them to the user's other devices. Both are features the user turns on; history holds text, HTML and bitmaps up to 4 MB ([Using the clipboard](https://support.microsoft.com/en-us/windows/using-the-clipboard-30375039-ce71-9fe4-5b30-21b7aab6b13f)). If a user has sync on, a capture that AppCap puts on the clipboard can leave the machine through Windows, without AppCap making any connection. An app can opt its data out by also placing specially named formats: `ExcludeClipboardContentFromMonitorProcessing` (no history, no sync), `CanIncludeInClipboardHistory` set to zero, or `CanUploadToCloudClipboard` set to zero ([Clipboard Formats](https://learn.microsoft.com/en-us/windows/win32/dataxchg/clipboard-formats)). arboard exposes these as `exclude_from_monitoring`, `exclude_from_cloud` and `exclude_from_history` ([platform/windows.rs](https://github.com/1Password/arboard/blob/HEAD/src/platform/windows.rs)).
- Writing to the clipboard destroys what the user had there. Restoring it afterwards was not researched.

### Synthesising a paste keystroke

**System API.** [`SendInput`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-sendinput) inserts key events into the system's input stream; they go to whichever window has keyboard focus.

**Rust route.** The `windows` crate directly (four key events for Ctrl down, V down, V up, Ctrl up). Or [`enigo`](https://crates.io/crates/enigo) 0.6.1 (MIT, about 4.8 million downloads, cross-platform, depends on `windows` 0.62). Its last release was 2025-08-28, though its repository was active in December 2026.

**Consent or privilege.** None, but subject to UIPI.

**Failure cases.**

- **Silent failure toward elevated windows.** A program may inject input only into programs at an equal or lower integrity level, and when UIPI blocks the call neither the return value nor the error code says so ([SendInput](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-sendinput)). AppCap cannot detect this failure from the call.
- **Keys still held from the trigger.** `SendInput` does not reset the keyboard's state; keys already down interfere with the synthetic ones ([SendInput](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-sendinput)). With a both-Alt trigger the user's Alt keys are probably still down when AppCap acts, so a synthetic Ctrl+V would arrive as Ctrl+Alt+V. AppCap must wait for the trigger keys to be released, or account for them.
- **Timing.** The keystroke goes to whatever has focus at that instant. It must be sent only after the agent's window is confirmed to be in the foreground.

### Bringing the agent's window to the front

**System API.** [`SetForegroundWindow`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setforegroundwindow), preceded by [`ShowWindow`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-showwindow) with `SW_RESTORE` if the window is minimised.

**The foreground-activation rules.** Windows restricts which process may change the foreground window. The calling process must be a desktop app, the current foreground process must not have locked foreground changes, no menu may be active, and at least one of these must hold: the caller is the foreground process, the caller was started by the foreground process, there is no foreground window, the caller received the last input event, the foreground lock timeout has expired, or a debugger is attached. Even then Microsoft says a process can still be denied. When the call is refused, Windows flashes the window's taskbar button instead, and the function returns zero ([SetForegroundWindow](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setforegroundwindow)).

What this means for each trigger:

- **Custom hotkey through `RegisterHotKey`.** Pressing the hotkey gives AppCap the permission, and calling `SetForegroundWindow` from the handler works ([blog post](https://devblogs.microsoft.com/oldnewthing/20090226-00/?p=19013)). How long that permission lasts is not documented for this case. The nearest rule found is for a permission passed on with `AllowSetForegroundWindow`, which ends the next time the user generates input that is not directed at the receiving process ([SetForegroundWindow](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setforegroundwindow)). A capture takes time between trigger and activation, and the user may type or click in that gap, so whether activation still succeeds then needs a prototype.
- **Both Alt keys through a hook.** No source read says a hook callback counts as "received the last input event". Activation after a both-Alt trigger is **not verified** and is the largest open risk in delivery.
- A process that holds the permission can pass it to one other process with [`AllowSetForegroundWindow`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-allowsetforegroundwindow), which is of no use for an agent that does not ask for the foreground itself.
- [`AttachThreadInput`](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-attachthreadinput) lets one thread share input state, including the focus window, with another. It is widely used as a workaround for the activation rules, but Microsoft's page does not present it as one, and it was not verified.

**Rust route.** The `windows` crate directly.

**Failure cases.** Refusal with only a taskbar flash; an active menu (which the both-Alt trigger can itself cause, see section 5); an elevated agent (section 7).

## 7. When the target window or the agent runs elevated and AppCap does not

Windows blocks a lower-integrity process from doing the following to a higher-integrity one: validating its window handles, sending or posting it window messages (the calls report success but the message is dropped), hooking its threads, monitoring it with journal hooks, and injecting code. The desktop, the clipboard and painting on screen stay shared ([New UAC Technologies for Windows Vista](https://learn.microsoft.com/en-us/previous-versions/bb756960(v=msdn.10))).

Step by step, for a non-elevated AppCap:

| Step | Elevated target window | Elevated agent | Source |
| --- | --- | --- | --- |
| Both-Alt trigger (hook) | Expected not to fire while the elevated window has focus (not verified) | Not affected at trigger time | [PowerToys administrator mode](https://learn.microsoft.com/en-us/windows/powertoys/administrator) |
| Custom hotkey (`RegisterHotKey`) | Not verified | Not affected at trigger time | No source found |
| Identify window, title, process | Not verified | n/a | No source found |
| Screenshot | Not verified for Windows.Graphics.Capture. `PrintWindow` relies on the target app handling a message, and UIPI drops messages sent upward; whether that applies to this call is not verified | n/a | [PrintWindow](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-printwindow), UIPI list above |
| Window text (UI Automation) | **Blocked.** A client without UIAccess cannot access elevated process UI | n/a | [Security Considerations](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-securityoverview) |
| Clipboard write | Works | Works; the clipboard is shared | UIPI list above |
| Bring agent to front | n/a | Not verified | No source found |
| Paste keystroke | n/a | **Blocked, silently** | [SendInput](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-sendinput) |

The prior-art project states the same boundary from experience: secure desktop and elevated windows are not bypassed ([windows-appshots README](https://github.com/brianmulder/windows-appshots/blob/HEAD/README.md)).

**The practical consequence.** With an elevated target window AppCap can at best produce a capture with no window text, and with the both-Alt trigger it will probably not even notice the key press. With an elevated agent (for example a terminal started with "Run as administrator") AppCap can put the capture on the clipboard but cannot press paste; the user would have to.

**Ways across the boundary, and their cost.**

- *Run AppCap elevated.* It could then drive both elevated and normal apps, since injection is allowed toward equal or lower levels ([SendInput](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-sendinput)). Microsoft's own advice for PowerToys is that always running as administrator is not recommended ([PowerToys administrator mode](https://learn.microsoft.com/en-us/windows/powertoys/administrator)).
- *UIAccess.* The executable must be signed with an Authenticode certificate, installed in a location that needs an administrator prompt to write to, such as Program Files, and built with the `uiAccess` flag in its manifest. Even then, started by a user who is not an administrator it still cannot reach high-integrity windows. Microsoft says UIAccess should not be used by programs that are not assistive technologies ([Security Considerations](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-securityoverview)).
- *Accept the limit* and report it to the user as a failure case.

The secure desktop (the screen that shows administrator consent prompts and the sign-in screen) runs at a level that neither an ordinary nor a UIAccess process reaches. Microsoft says only a process launched on that desktop as SYSTEM can reach it ([Security Considerations](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-securityoverview)).

## 8. How long a full UI Automation walk takes, and how to bound it

**No figures exist in the sources.** Microsoft publishes no timings, and none were measured here. What the sources give is the cost model and the tools for limiting it.

**Why walks are slow.**

- Every property read on an element is a call into the target app's process. Microsoft calls reading properties one at a time "slow and inefficient" for this reason ([Caching UI Automation Properties and Control Patterns](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-cachingforclients)).
- Walking the tree is "resource-intensive", and a search of descendants "may iterate through hundreds or thousands of elements" ([Obtaining UI Automation Elements](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-obtainingelements)).
- The time depends on the target app answering. Microsoft's default timeouts show the scale it considers normal: 2 seconds to get an element from a provider ([ConnectionTimeout](https://learn.microsoft.com/en-us/windows/win32/api/uiautomationclient/nf-uiautomationclient-iuiautomation2-get_connectiontimeout)) and **20 seconds** for a provider to answer a request for information, because "some operations require the provider to process hundreds of elements" ([TransactionTimeout](https://learn.microsoft.com/en-us/windows/win32/api/uiautomationclient/nf-uiautomationclient-iuiautomation2-get_transactiontimeout)). Left at the defaults, one stuck app can hold a capture for 20 seconds per call.
- For Chromium and Electron targets, the first read also pays for switching accessibility on (section 3). Not measured.

**How to bound it.**

1. **Ask for the text, not the tree, where possible.** On an element that supports the Text pattern, one `GetText` call on the document range returns everything in one cross-process call, and its maximum-length argument caps the size. Microsoft notes that with no maximum the call can have high latency on large documents, and that the Text pattern cannot be cached ([About the Text and TextRange Control Patterns](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-about-text-and-textrange-patterns)).
2. **Fetch in bulk with a cache request.** A cache request names the properties wanted and a scope (the element, its children, or the whole subtree); one call then returns all of them for all elements in scope ([Caching](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-cachingforclients)). Using the control or content view rather than the raw view shrinks the tree.
3. **Shorten the timeouts.** The connection and transaction timeouts are settable through the [`IUIAutomation2`](https://learn.microsoft.com/en-us/windows/win32/api/uiautomationclient/nn-uiautomationclient-iuiautomation2) interface, which the newer `CUIAutomation8` object implements ([CUIAutomation8](https://learn.microsoft.com/en-us/previous-versions/windows/desktop/legacy/hh448746(v=vs.85))). The `uiautomation` crate creates the older object and has no setter for either timeout, so AppCap would create `CUIAutomation8` and set the timeouts with the `windows` crate. The `uiautomation` crate can then wrap that object through `From<IUIAutomation>` ([core.rs](https://github.com/leexgone/uiautomation-rs/blob/HEAD/crates/uiautomation/src/core.rs)). Microsoft notes that the newer object's stand-in providers for some older controls might behave differently ([CUIAutomation8](https://learn.microsoft.com/en-us/previous-versions/windows/desktop/legacy/hh448746(v=vs.85))).
4. **Set budgets and record truncation.** windows-appshots walks with four limits, defaulting to 5,000 elements, 200,000 characters of text, depth 40 and 15 seconds, and marks the result as truncated when one is hit ([AppshotCapture.cs](https://github.com/brianmulder/windows-appshots/blob/HEAD/native/AppshotCapture.cs)). These numbers are one project's choices, not measurements.
5. **Be able to abandon the walk.** No source read offers a way to cancel a UIA call that is already waiting on a stuck app. windows-appshots runs the walk in a separate worker process and kills it two seconds after the time budget; its README warns that a provider can delay a capture until that happens ([README](https://github.com/brianmulder/windows-appshots/blob/HEAD/README.md), [AppshotCapture.cs](https://github.com/brianmulder/windows-appshots/blob/HEAD/native/AppshotCapture.cs)). At minimum the walk belongs on its own thread, as Microsoft's threading guidance already requires ([Understanding Threading Issues](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-threading)), so the rest of the capture can be delivered if the text does not arrive in time.

Because the screenshot and app context do not depend on the walk, a time-boxed walk fits the standing rule that a capture without window text still carries the screenshot and app context and says that no window text was available.

## 9. Crate maturity at a glance

Registry data from crates.io and GitHub on 2026-12-22. The last-but-one column shows what the published release depends on, which can differ from the repository's latest source.

| Crate | Version, date | Licence | Downloads | Uses `windows` | Assessment |
| --- | --- | --- | --- | --- | --- |
| [`windows`](https://crates.io/crates/windows) | 0.101.0, 2026-11-30 | MIT OR Apache-2.0 | 480 M | n/a | Microsoft-maintained; 0.x with regular breaking releases |
| [`windows-capture`](https://crates.io/crates/windows-capture) | 2.0.1, 2026-08-08 | MIT | 4.2 M | 0.62.2 | Active, focused on WGC; session-oriented; no consent call |
| [`xcap`](https://crates.io/crates/xcap) | 0.11.0, 2026-12-22 | Apache-2.0 | 3.8 M | 0.101.0 | Very active, cross-platform; WGC behind a feature flag |
| [`uiautomation`](https://crates.io/crates/uiautomation) | 0.26.0, 2026-12-12 | Apache-2.0 | 1.3 M | 0.101.0 | Active, broad coverage, one maintainer; no timeout setter |
| [`global-hotkey`](https://crates.io/crates/global-hotkey) | 0.11.0, 2026-12-03 | Apache-2.0 OR MIT | 10 M | `windows-sys` | Active, Tauri-maintained; key-plus-modifier hotkeys only |
| [`handy-keys`](https://crates.io/crates/handy-keys) | 0.3.6, 2026-12-04 | MIT | 0.19 M | 0.58 | Under a year old; the maintained hotkey crate examined that separates left and right Alt |
| [`arboard`](https://crates.io/crates/arboard) | 3.7.0, 2026-10-15 | MIT OR Apache-2.0 | 86 M | `windows-sys` | Mature; one kind of data per write; has history and cloud exclusion |
| [`clipboard-win`](https://crates.io/crates/clipboard-win) | 5.5.0, 2026-12-05 | BSL-1.0 | 95 M | `windows-win` | Mature, Windows-only; several formats per write |
| [`enigo`](https://crates.io/crates/enigo) | 0.6.1, 2025-08-28 | MIT | 4.8 M | 0.61 | Established; last release 16 months ago |
| [`x-win`](https://crates.io/crates/x-win) | 5.8.1, 2026-12-09 | MIT | 0.04 M | 0.101.0 | Small user base; has the Store-app and browser-URL logic |
| [`active-win-pos-rs`](https://crates.io/crates/active-win-pos-rs) | 0.11.0, 2026-05-26 | MIT OR Apache-2.0 | 0.27 M | 0.48 | Works, but on an old `windows` version |
| [`rdev`](https://crates.io/crates/rdev) | 0.5.3, 2023-06-26 | MIT | 0.97 M | `winapi` 0.3 | Stale; not recommended |
| [`scap`](https://crates.io/crates/scap) | 0.0.8 stable, 2024-12-10 | MIT | 0.1 M | not checked | Stale; not recommended |

Dependency details for `global-hotkey`, `arboard` and `clipboard-win` can be checked on their crates.io pages or in their manifests ([global-hotkey](https://github.com/tauri-apps/global-hotkey/blob/HEAD/Cargo.toml), [arboard](https://github.com/1Password/arboard/blob/HEAD/Cargo.toml), [clipboard-win](https://github.com/DoumanAsh/clipboard-win/blob/HEAD/Cargo.toml)).

## 10. What could not be verified

Nothing in this document was tested on Windows. Beyond that general caveat, these specific points were not settled by any source read:

1. Whether an unpackaged program gets a consent prompt, or any effect at all, from `RequestAccessAsync(Borderless)` on Windows 11, and whether setting `IsBorderRequired` to false without that call is honoured.
2. Whether the yellow border's pixels can appear inside a captured frame, and whether a Windows.Graphics.Capture frame of a window excludes other windows that overlap it.
3. Whether Windows.Graphics.Capture can capture an elevated window from a non-elevated process.
4. Whether `GetForegroundWindow`, `GetWindowTextW` and a limited-rights `OpenProcess` work against an elevated target from a non-elevated process.
5. Whether a `RegisterHotKey` hotkey fires while an elevated window has focus.
6. Whether a non-elevated process can bring an elevated window to the front.
7. Whether a process that detected its trigger through a low-level keyboard hook or Raw Input is allowed to call `SetForegroundWindow` successfully, on Windows 10 and on Windows 11.
8. Whether the first UI Automation read of a Chromium or Electron window, immediately after the request switches accessibility on, returns a complete tree, and how long it takes.
9. Whether every Electron app exposes its window text to a plain UI Automation request, and which Chromium versions individual Electron apps ship.
10. Whether Chromium reports the Value pattern as available on its document element, so that the page URL can be read the way its source suggests.
11. Whether Firefox 143 shipped native UI Automation on by default as announced.
12. Whether the Text pattern is available for apps that reach UI Automation only through Windows' bridge from older accessibility data.
13. How Java, Qt and other non-Microsoft toolkits expose text to UI Automation.
14. Any timing for a UI Automation walk.
15. Whether registering a modifier key as the main key of a `RegisterHotKey` hotkey works.
16. The default state of clipboard history and cloud sync on a fresh Windows 11 install (Microsoft's support page describes both as things the user turns on).
17. What each agent does when a bitmap, a file list or text is pasted into it. That belongs to the delivery research.
18. Whether a low-level keyboard hook in a non-elevated process receives keys while an elevated window has focus.
19. How long the foreground permission given by a hotkey press lasts, and whether it survives the time a capture takes and any input made in that time.

## 11. Questions this research raises

These are stated precisely so they can become tickets if the map's owner agrees.

1. **Elevation.** Does AppCap on Windows run as an ordinary process and treat elevated target windows and elevated agents as a documented failure case, or does it take on signing, a protected install location and UIAccess (or elevation) to reach them?
2. **Windows 10 screenshot.** Given that the yellow capture border cannot be turned off on Windows 10, does AppCap accept the border there, use the older `PrintWindow` route on Windows 10 with its known gaps, or limit Windows support to Windows 11 (Windows 10 reached end of support on 2025-10-14)?
3. **Both-Alt trigger on AltGr layouts.** What exactly counts as the both-Alt trigger on keyboard layouts where right Alt is AltGr, and how does AppCap keep it from firing during normal typing and from leaving the target window's menu bar activated?
4. **Activation after a hook trigger (prototype).** After a both-Alt press detected through a low-level hook, can a non-elevated process reliably bring another app's window to the front and paste into it, on Windows 10 and Windows 11? The same prototype should measure whether the permission from a `RegisterHotKey` press still holds after a capture has taken several seconds.
5. **Chromium and Electron first read (prototype).** How long does the first UI Automation read of a Chromium or Electron window take, and is it complete?
6. **Clipboard hygiene.** Should AppCap mark what it writes as excluded from clipboard history and cloud sync, and should it restore the user's previous clipboard afterwards?
