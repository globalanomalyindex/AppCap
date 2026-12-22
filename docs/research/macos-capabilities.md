# What macOS offers AppCap for capture, text, hotkeys and delivery, from Rust

Research for issue #3. Written 2026-12-22.

This document answers one question: which macOS APIs, permissions and Rust crates would AppCap use for each thing it has to do, and where are their limits?

It was produced by reading only. Sources are Apple's documentation, release notes and support pages, the headers in the macOS SDK, posts on Apple's developer forums, the source code of the browser engines, the Electron framework and the Rust crates named, and crate registry data from crates.io and GitHub, read on 2026-12-21 and 2026-12-22. No test program was written or run, so nothing here has been observed on a running Mac. Every place where a source did not settle a point is marked "not verified", and section 10 collects them.

**How sources are cited.** Headers are cited by file name. They were read from the macOS 15.2 SDK installed by Apple's Command Line Tools, under `/Library/Developer/CommandLineTools/SDKs/MacOSX15.2.sdk/System/Library/Frameworks/`. Developer forum posts were read through a tool that summarises a page, so what they say is reported here in summary, never quoted.

## Terms used in this document

**AppCap's own words.** A *capture* is everything one trigger produces: a *screenshot*, the *window text* (including *off-screen text*, the part scrolled out of view) and the *app context* (app name, window title, and document path or URL where available), all for one *target window*. The *agent* is the coding agent that receives the capture. *Delivery* is placing the capture in the agent's input without sending it. These come from `GLOSSARY.md`.

**Accessibility API (AX API).** The macOS interface that screen readers use to read and operate other apps. An app exposes a tree of *elements* (windows, buttons, text areas and so on). Each element has *attributes* (a role such as `AXButton`, a value, a list of children). Its functions and types start with `AX`.

**TCC (Transparency, Consent and Control).** The part of macOS that records which program the user has allowed to do which protected thing. Its lists are what the user sees under System Settings, Privacy & Security.

**Event tap.** A hook that lets a program see, and in one mode change, keyboard and mouse events on their way to apps.

**Pasteboard.** macOS's name for the clipboard.

**App bundle.** A folder ending in `.app` that holds a program and a file of settings (`Info.plist`). *Code signature* is the cryptographic seal on a program that lets macOS recognise it.

## Summary

The answer in brief:

- Every capability has a public system API, and there is a Rust route to each. No single crate covers them all; the `objc2` family of generated bindings is the common base.
- **The largest risk is new.** macOS 27.3, released 2026-12-14, adds a setting called "System & App Protection Override" for programs that use the accessibility API but are not assistive technology. There the user chooses which apps the program may control, or grants everything after entering a password. Grants made earlier remain. This cuts across "capture whatever window has focus". See section 7.
- Browsers and Electron apps build their accessibility tree only when something asks for it, so the first capture of such an app can find no text.
- A both-Command-keys trigger needs an event tap and the Input Monitoring permission. No permission is documented for registering an ordinary hotkey.
- One accessibility attribute, `AXURL`, is implemented for the page URL by all three browser engines, so AppleScript should not be needed.
- The permissions are tied to the program's code signature. AppCap needs a stable signing identity from the first prototype, and should be an app bundle.

| Capability | System API | Rust route | Permission | Main limit |
| --- | --- | --- | --- | --- |
| Find the target window and its app | `NSWorkspace.frontmostApplication`, then the AX focused window | `objc2-app-kit`, `objc2-application-services` | Accessibility for the window | No public call links an accessibility window to the window number a screenshot needs |
| Screenshot of the target window | ScreenCaptureKit, `SCScreenshotManager` (macOS 14.0) | `objc2-screen-capture-kit` or `screencapturekit` | Screen Recording | The older `CGWindowListCreateImage`, which the popular `xcap` crate uses, is obsoleted in the SDK |
| Window text, including off-screen text | AX tree walk; text-marker calls for web pages | `objc2-application-services` | Accessibility | Only what the app exposes; several IPC round trips per element |
| App context | `NSRunningApplication`, `AXTitle`, `AXDocument`, `AXURL` | Same as above | Accessibility | Document path and URL only where the app exposes them |
| Both-Command trigger | Event tap on modifier changes | `core-graphics` or `objc2-core-graphics`; `handy-keys` partly | Input Monitoring (listen-only tap) | None of the crates checked offers "both Command keys" with a listen-only tap; secure input blocks taps |
| Custom hotkey trigger | Carbon `RegisterEventHotKey` | `global-hotkey` | None documented | Cannot express modifier-only or left/right combinations |
| Clipboard write | `NSPasteboard` | `clipboard-rs` or `objc2-app-kit` (`arboard` writes one kind at a time) | None to write; reading may prompt | What a given agent takes from a paste is a separate question |
| Paste keystroke | `CGEvent` posting | `enigo`, or `core-graphics` directly | Post events (shown under Accessibility or the Override setting) | Keys still held from the trigger; no confirmation of success |
| Bring the agent to the front | `NSRunningApplication` activation, AX raise | `objc2-app-kit` | Accessibility for the AX route | macOS 14 made activation a request that may be refused |

## 1. Identifying the target window and its app

### System API

Finding the target window takes two steps: which app has focus, and which of its windows.

**The app.** [`NSWorkspace.frontmostApplication`](https://developer.apple.com/documentation/appkit/nsworkspace/frontmostapplication) (macOS 10.7) returns the app that receives key events. It returns an [`NSRunningApplication`](https://developer.apple.com/documentation/appkit/nsrunningapplication). That page warns that the object's changing properties are only updated when the main thread's run loop turns, so a program that polls without running a run loop reads stale values. AppCap needs a run loop anyway for hotkeys (section 5).

**The window.** The accessibility API answers directly. `AXUIElementCreateApplication(pid)` gives the app's root element, and its `AXFocusedWindow` attribute gives the focused window. There is also a system-wide element whose `AXFocusedApplication` attribute gives the focused app ([AXUIElement.h](https://developer.apple.com/documentation/applicationservices/axuielement_h), [AXAttributeConstants.h](https://developer.apple.com/documentation/applicationservices/axattributeconstants_h)).

**The window list.** [`CGWindowListCopyWindowInfo`](https://developer.apple.com/documentation/coregraphics/cgwindowlistcopywindowinfo(_:_:)) returns the windows on screen ordered front to back, with each window's number, owning process id, layer, bounds, owner name and, "if present", title. Apple notes that building these dictionaries is relatively expensive and that the call returns nothing outside a graphical login session.

**Joining the two.** A screenshot is requested by window number (section 2), while the accessibility API hands out element references. No public header declares a function that converts one to the other. A private function, `_AXUIElementGetWindow`, is listed among the exported symbols in the SDK's `HIServices.tbd`, and the Swift prior art for AppCap looks it up at run time ([AXWindowIDResolver.swift](https://github.com/EYHN/kwwk-computer-use-core/blob/HEAD/Sources/KWWKComputerUseCore/AXWindowIDResolver.swift)). The public-API alternative is to match process id, window bounds and title against the window list, which can be ambiguous when an app has two identical windows stacked.

### Rust route

The direct route is `objc2-app-kit` for `NSWorkspace` and [`objc2-application-services`](https://docs.rs/objc2-application-services) for the accessibility calls. Ready-made wrappers:

| Crate | State on 2026-12-21 | What it does on macOS |
| --- | --- | --- |
| [`active-win-pos-rs`](https://github.com/dimusic/active-win-pos-rs) | 0.11.0 (2026-05-26), MIT or Apache-2.0, about 274,000 downloads | Window list plus `frontmostApplication`; its README says the title is empty without Screen Recording |
| [`x-win`](https://github.com/miniben-90/x-win) | 5.8.1 (2026-12-09), MIT, about 44,000 downloads | Window list; title also needs Screen Recording; reads browser URLs by running `osascript` (see section 4) |
| [`xcap`](https://github.com/nashaofu/xcap) | 0.11.0 (2026-12-22), Apache-2.0 only | Window list; finds the focused app with the deprecated `activeApplication` call |

A source comment in [xcap](https://github.com/nashaofu/xcap/blob/master/src/macos/impl_window.rs) says `frontmostApplication` keeps returning the app that had focus when the process started, which is why it uses the deprecated call. That matches Apple's run loop warning above, but the cause is not verified.

### Permission

The app's name and process id need none. The focused window through the accessibility API needs Accessibility (section 7). Titles of other apps' windows through the window list are withheld without Screen Recording. Apple does not document which keys are withheld: an Apple engineer says in [thread 839069](https://developer.apple.com/forums/thread/839069) that this is undocumented and may change between releases, and recommends checking `CGPreflightScreenCaptureAccess` instead of inferring permission from missing keys.

### Known failure cases

- Stale focus information in a process that does not run a run loop (above).
- With Stage Manager, a window can be off screen and still active ([SCWindow](https://developer.apple.com/documentation/screencapturekit/scwindow)), so "on screen" is not the same as "has focus".
- Menu-bar apps, panels and system dialogs may not report a focused window. Which of them do is not verified.
- The trigger itself must not move focus. A hotkey or event tap does not, but any window AppCap shows would.

## 2. Screenshot of the target window

### System API

[ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit) is Apple's current framework.

1. [`SCShareableContent`](https://developer.apple.com/documentation/screencapturekit/scshareablecontent) (macOS 12.3) lists windows. Each [`SCWindow`](https://developer.apple.com/documentation/screencapturekit/scwindow) carries its window number, frame, title, layer, owning app and on-screen and active flags.
2. [`SCContentFilter(desktopIndependentWindow:)`](https://developer.apple.com/documentation/screencapturekit/sccontentfilter/init(desktopindependentwindow:)) selects one window, independent of what overlaps it.
3. [`SCScreenshotManager`](https://developer.apple.com/documentation/screencapturekit/scscreenshotmanager) (macOS 14.0) takes one frame as a `CGImage`. macOS 26.0 adds a second call with [`SCScreenshotConfiguration`](https://developer.apple.com/documentation/screencapturekit/scscreenshotconfiguration).

Settings on [`SCStreamConfiguration`](https://developer.apple.com/documentation/screencapturekit/scstreamconfiguration) matter for AppCap: leaving out the window shadow and not clipping a window that is partly off screen (both macOS 14.0), and whether child windows are included (14.2). To get full Retina resolution, AppCap should set the output size in pixels from the filter's point size and pixel scale (`SCShareableContentInfo`, 14.0).

The older `CGWindowListCreateImage` family should not be used. The SDK header `CGWindow.h` marks it deprecated in macOS 14.0 and obsoleted in 15.0, and the [macOS 15 release notes](https://developer.apple.com/documentation/macos-release-notes/macos-15-release-notes) say that using it can trigger a system alert warning the user about the app. The symbol still exists, and some programs look it up at run time to get around the header, as the prior art does for a fallback path ([BackgroundWindowCapture.swift](https://github.com/EYHN/kwwk-computer-use-core/blob/HEAD/Sources/KWWKComputerUseCore/BackgroundWindowCapture.swift)). A community report in [thread 849969](https://developer.apple.com/forums/thread/849969) says that on macOS 27 betas it returns grey for the desktop wallpaper windows; other windows were not tested there.

### Rust route

| Crate | State on 2026-12-21 | Notes |
| --- | --- | --- |
| [`objc2-screen-capture-kit`](https://docs.rs/objc2-screen-capture-kit) | 0.3.2 (2025-10-04), Zlib, Apache-2.0 or MIT | Bindings generated from the Xcode 26.0.1 SDK; includes `SCScreenshotManager` and `SCScreenshotConfiguration`. Low level: completion handlers are Objective-C blocks |
| [`screencapturekit`](https://github.com/doom-fish/screencapturekit-rs) | 12.0.2 (2026-12-10), MIT or Apache-2.0, about 4.6 million downloads, 249 stars, needs Rust 1.82 | Safer interface. Compiles a Swift bridge during the build, needs the macOS 13 SDK or later, and on Intel needs `MACOSX_DEPLOYMENT_TARGET=12.3`. Very frequent major versions (59 releases) |
| [`xcap`](https://github.com/nashaofu/xcap) | 0.11.0 (2026-12-22), Apache-2.0 only, about 3.8 million downloads, 1,053 stars | **Window screenshots on macOS still go through `CGWindowListCreateImage`** ([capture.rs](https://github.com/nashaofu/xcap/blob/v0.11.0/src/macos/capture.rs)). It uses ScreenCaptureKit only for HDR display screenshots and video recording |
| [`scap`](https://crates.io/crates/scap) | 0.1.0-beta.1 (2025-08-04), MIT | Beta, aimed at video |

`xcap` is the obvious cross-platform choice and the wrong one for macOS today. Its licence is also Apache-2.0 only, which matters for a project that offers MIT or Apache-2.0.

### Permission

Screen Recording, shown as "Screen & System Audio Recording" ([Apple's guide](https://support.apple.com/guide/mac-help/control-access-screen-system-audio-recording-mchld6aa7d23/mac)). `CGPreflightScreenCaptureAccess()` checks it silently and `CGRequestScreenCaptureAccess()` asks (both macOS 10.15, [reference](https://developer.apple.com/documentation/coregraphics/cgrequestscreencaptureaccess())). ScreenCaptureKit's overview also tells apps to add `NSScreenCaptureUsageDescription` to `Info.plist` ([overview](https://developer.apple.com/documentation/screencapturekit)). Whether a new grant takes effect without restarting the program is not verified.

Apple's overview steers apps toward [`SCContentSharingPicker`](https://developer.apple.com/documentation/screencapturekit/sccontentsharingpicker), where the user picks the window. That does not fit a one-keypress capture.

macOS also reminds users about apps that capture without the picker. Apple confirms that such an alert exists: managed devices can switch it off with [`forceBypassScreenCaptureAlert`](https://developer.apple.com/documentation/devicemanagement/restrictions) (macOS 15.1), and the [15.1 release notes](https://developer.apple.com/documentation/macos-release-notes/macos-15_1-release-notes) say users see fewer dialogs for apps they use regularly and have already accepted. How often it appears is only reported by the press: monthly on macOS 15 according to [TidBITS](https://tidbits.com/2024/08/19/apple-reduces-excessive-sequoia-permission-requests-shifts-to-monthly), seen here only through a search result because the site refused the fetch. Whether it applies to `SCScreenshotManager` on macOS 26 and 27 is not verified. The [persistent content capture entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.persistent-content-capture) is for remote-desktop apps only.

### Known failure cases

- The permission has to be in place before capturing (see the overview above). AppCap should check it first and say why the screenshot is missing.
- The window list reports a sharing state per window (`kCGWindowSharingState` in `CGWindow.h`), and `xcap` skips windows that mark themselves as not shareable ([impl_window.rs](https://github.com/nashaofu/xcap/blob/master/src/macos/impl_window.rs)). How ScreenCaptureKit treats such a window is not verified.
- How protected video content appears is not verified.
- The call is asynchronous; the screenshot and the text walk are two different moments and can disagree if the window changes between them.
- AppCap would require macOS 14.0 or later if it uses `SCScreenshotManager`.

## 3. Window text, including off-screen text

### System API

The AX API is the general way to read another app's text.

- **Walking the tree.** Start at the window element and follow `AXChildren`. For each element read the role, title, value and description. `AXUIElementCopyMultipleAttributeValues` fetches several attributes in one call and reports errors per slot. `AXUIElementGetAttributeValueCount` and `AXUIElementCopyAttributeValues(element, attribute, index, maxValues)` page through very large child lists ([AXUIElement.h](https://developer.apple.com/documentation/applicationservices/axuielement_h)).
- **Text controls.** A text area's `AXValue` is its whole text. `AXVisibleCharacterRange` is the part scrolled into view, and Apple's header requires it on text areas. `AXNumberOfCharacters` and `AXStringForRange` read a large document in pieces ([AXAttributeConstants.h](https://developer.apple.com/documentation/applicationservices/axattributeconstants_h)). This gives AppCap both the off-screen text and a marker of what was in view.
- **Web pages.** WebKit, Chromium and Firefox also support *text markers*, a second system for addressing text in a document. Asking a web area for the marker range of an element, then for the string in that range, returns the text of a whole page in two calls instead of one per element. All three engines implement both calls ([WebKit](https://github.com/WebKit/WebKit/blob/main/Source/WebCore/accessibility/mac/WebAccessibilityObjectWrapperMac.mm), [Chromium](https://github.com/chromium/chromium/blob/main/ui/accessibility/platform/browser_accessibility_cocoa.mm), [Firefox](https://github.com/mozilla-firefox/firefox/blob/main/accessible/mac/MOXTextMarkerDelegate.mm)). The attribute names (`AXTextMarkerRangeForUIElement`, `AXStringForTextMarkerRange`) are not declared in the macOS 15.2 SDK headers, although the [`AXTextMarker` type](https://developer.apple.com/documentation/applicationservices/axtextmarker) is documented from macOS 12.0. The result is flat text without the page's structure, and its exact behaviour must be tested.
- **Passwords.** Secure text fields have the subrole `AXSecureTextField` ([AXRoleConstants.h](https://developer.apple.com/documentation/applicationservices/axroleconstants_h)). AppCap should skip their values explicitly and not rely on apps to hide them.

### What "off-screen" means in practice

There is no general guarantee; each app decides what it puts in the tree.

- Chromium's [documentation](https://github.com/chromium/chromium/blob/main/docs/accessibility/browser/offscreen.md) says content scrolled out of view stays in the tree, marked as off screen. Content hidden with `display: none` or `visibility: hidden` is a different case and is treated as invisible.
- Lists and tables offer both all rows (`AXRows`) and rows in view (`AXVisibleRows`) (AXAttributeConstants.h). The Swift prior art deliberately walks only the visible rows of tables, outlines and lists when it can, and reports "showing N of M" ([AXHelpers.swift](https://github.com/EYHN/kwwk-computer-use-core/blob/HEAD/Sources/KWWKComputerUseCore/AXHelpers.swift)). AppCap's aim is the opposite, so it should not copy that rule.
- Lists that only create the rows near the viewport (common in web apps and editors) cannot expose rows that do not exist yet. Not verified for any particular app.
- What terminal apps expose (Terminal, iTerm2, GPU-drawn terminals) is not verified. It matters because terminal agents run there.

### Which apps need accessibility switched on first

Browsers do not build the web part of their accessibility tree until something asks, because it costs performance.

**Chrome and other Chromium browsers.** Accessibility is off by default and switched on on demand ([overview](https://github.com/chromium/chromium/blob/main/docs/accessibility/overview.md)). Chromium has separate levels: one exposes only the browser's own controls, and web page contents need a further level ([ax_mode.h](https://github.com/chromium/chromium/blob/main/ui/accessibility/ax_mode.h)). On macOS, Chrome switches on more when an assistive client asks the application for its role, or when a client sets the undocumented attribute `AXEnhancedUserInterface` on the application element, in which case it waits two seconds before enabling everything ([chrome_browser_application_mac.mm](https://github.com/chromium/chromium/blob/main/chrome/browser/chrome_browser_application_mac.mm)). As the source stands, asking for the role is enough to switch on web page contents. A newer behaviour, [off by default](https://github.com/chromium/chromium/blob/main/content/public/common/content_features.cc), changes that: the role query then enables only the browser's own controls, and web support waits until a client descends into the web view ([render_widget_host_view_cocoa.mm](https://github.com/chromium/chromium/blob/main/content/app_shim_remote_cocoa/render_widget_host_view_cocoa.mm)). Whether a plain tree walk is enough on a shipping Chrome is not verified, because Google can change such flags remotely. `--force-renderer-accessibility` forces it on at launch.

**Electron apps** (VS Code, Slack, many desktop agents). Electron [documents](https://www.electronjs.org/docs/latest/tutorial/accessibility) a second attribute for tools like AppCap, `AXManualAccessibility`, set on the application element. Its source accepts that one and `AXEnhancedUserInterface`, again with a two-second delay ([electron_application.mm](https://github.com/electron/electron/blob/main/shell/browser/mac/electron_application.mm)). Chrome's source does not mention `AXManualAccessibility`.

**Firefox** switches accessibility on when a client asks for the application's role, or sets `AXEnhancedUserInterface` ([Platform.mm](https://github.com/mozilla-firefox/firefox/blob/main/accessible/mac/Platform.mm)).

**Practical consequences.**

- The first capture of a Chromium or Electron app can return a web area with no children. The [xa11y project](https://github.com/xa11y/xa11y/blob/main/docs/site/src/content/docs/explanation/accessibility-quirks.mdx) reports this, and that the tree can stay empty for a few seconds on a cold start. AppCap needs to detect an empty web area, ask, wait and retry, or switch accessibility on when an app is first focused.
- Setting these attributes changes the other app: building the tree costs it performance, and the same project reports that `AXEnhancedUserInterface` disables window animations and confuses some window managers. Prefer `AXManualAccessibility` where it works.
- The Swift prior art sets both attributes, keeps an accessibility observer registered on the app and then waits half a second ([ChromiumAccessibilityActivation.swift](https://github.com/EYHN/kwwk-computer-use-core/blob/HEAD/Sources/KWWKComputerUseCore/ChromiumAccessibilityActivation.swift)). Whether the observer is needed for a single read is not verified.

### Quirks a tree-to-text step must handle

From the [xa11y notes](https://github.com/xa11y/xa11y/blob/main/docs/site/src/content/docs/explanation/accessibility-quirks.mdx) (a third party's experience, not Apple's): Chromium text leaves have an empty `AXTitle`, so `AXValue` must be read; HTML tables expose each cell twice, once by row and once by column; and invisible text-direction control characters leak into strings. Role names are open-ended strings, so unknown roles must be handled.

### Permission

Accessibility (section 7). The xa11y project also reports that from macOS 26 reading window contents this way additionally needs Screen Recording ([pull request 550](https://github.com/xa11y/xa11y/pull/550)). Apple documents no such rule and it is not verified. AppCap needs both permissions anyway.

### Rust route

| Crate | State on 2026-12-21 | Notes |
| --- | --- | --- |
| [`objc2-application-services`](https://docs.rs/objc2-application-services) | 0.3.2 (2025-10-04), about 617,000 downloads | Generated bindings for the whole AX API, including batch reads, paging, timeouts and text markers. Low level and `unsafe` |
| [`accessibility` and `accessibility-sys`](https://github.com/eiz/accessibility) | 0.2.0 on crates.io (2025-03-22), MIT or Apache-2.0, 93 stars | The `-sys` crate is complete; the README calls the high-level layer spotty. Has a messaging timeout setting; its tree walker is recursive with no limits |
| [`xa11y`](https://github.com/xa11y/xa11y) | 0.17.0 (2026-12-20), MIT, first released 2026-03, about 29,000 downloads, 103 stars, needs Rust 1.88 | One interface over the macOS, Windows and Linux accessibility APIs, with node limits and timeouts. Young and changing fast. Its web-accessibility switch sets only `AXManualAccessibility` |
| [`axuielement`](https://github.com/doom-fish/axuielement-rs) | 0.11.0 (2026-12-10), about 10,000 downloads, 1 star | Uses a Swift bridge |

`objc2-application-services` is the safest base: AppCap needs control over batching, paging, timeouts and text markers. `xa11y` is worth a look when the project decides how much to share across platforms.

The `objc2` project's [changelog](https://github.com/madsmtm/objc2/blob/main/docs/FRAMEWORKS_CHANGELOG.md) lists unreleased breaking changes, including turning `AXError` and `CGError` returns into `Result` values, so a version upgrade will cost some work.

### Known failure cases

- The app does not respond: calls fail with `kAXErrorCannotComplete` after a timeout ([AXError](https://developer.apple.com/documentation/applicationservices/axerror)).
- AppCap is not allowed: `kAXErrorAPIDisabled`.
- The element vanished because the app redrew: `kAXErrorInvalidUIElement`.
- The app exposes nothing useful (games, canvas-drawn web apps, some cross-platform toolkits). The capture then has a screenshot and app context only, and says so.

## 4. App context

| Item | Source | Needs |
| --- | --- | --- |
| App name, bundle identifier, path | [`NSRunningApplication`](https://developer.apple.com/documentation/appkit/nsrunningapplication) (`localizedName` and related); `SCRunningApplication` | Nothing |
| Window title | `AXTitle` of the focused window; or `SCWindow.title` | Accessibility; or Screen Recording |
| Document path | `AXDocument` of the window | Accessibility |
| Browser URL | `AXURL` of the web area | Accessibility, with web accessibility switched on |

**Document path.** `AXAttributeConstants.h` declares `kAXDocumentAttribute` (`AXDocument`) without describing it. Its AppKit counterpart, [`accessibilityDocument`](https://developer.apple.com/documentation/appkit/nsaccessibilityprotocol/accessibilitydocument()), is the URL of the file the element represents. It is only present where the app sets it. Which editors do is not verified.

**Browser URL.** `AXURL` is in Apple's header for elements that represent a disk or network item. All three engines answer it on the element with role `AXWebArea`: [WebKit](https://github.com/WebKit/WebKit/blob/main/Source/WebCore/accessibility/mac/WebAccessibilityObjectWrapperMac.mm), [Chromium](https://github.com/chromium/chromium/blob/main/ui/accessibility/platform/ax_platform_node_cocoa.mm) and [Firefox](https://github.com/mozilla-firefox/firefox/blob/main/accessible/mac/MOXWebAreaAccessible.mm). So one method should cover Safari, Chrome and its relatives, Firefox and Electron apps. It gives the URL of the loaded page, which is not necessarily what the address bar shows. The web area has to be found by searching the tree, and there may be more than one (frames).

**The AppleScript alternative** asks each browser for its current tab. It needs the Automation permission per browser, plus [`NSAppleEventsUsageDescription`](https://developer.apple.com/documentation/bundleresources/information-property-list/nsappleeventsusagedescription) and, under the hardened runtime, the [Apple events entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.automation.apple-events). `x-win` does this by starting `osascript` ([api.rs](https://github.com/miniben-90/x-win/blob/main/x-win-rs/src/macos/api.rs)). AppCap should not need it.

## 5. Triggers

Two different mechanisms are needed, because a both-Command-keys press has no letter key.

### Ordinary custom hotkey: Carbon `RegisterEventHotKey`

This registers one key plus modifiers with the system, which then notifies the program. It is declared in `CarbonEvents.h`. With the option `kEventHotKeyExclusive` (macOS 10.5) registration fails with `eventHotKeyExistsErr` if another program holds the same combination exclusively. No permission is documented as required; Apple publishes no statement either way, so treat that as not verified by Apple.

**Limits.** It needs a key code, so modifiers alone cannot be registered, and `Events.h` says the right-hand modifier bits are not supported on macOS. It belongs to the old Carbon framework. An Apple engineer says in [thread 735223](https://developer.apple.com/forums/thread/735223) that it is pleasant to use but, being legacy, not something Apple can recommend, and suggests event taps with Input Monitoring. macOS 15.0 and 15.1 also refused hotkeys that used only Option, or Option and Shift; this was reversed in 15.2 ([thread 763878](https://developer.apple.com/forums/thread/763878)).

**Rust route.** [`global-hotkey`](https://github.com/tauri-apps/global-hotkey) 0.11.0 (2026-12-03, Apache-2.0 or MIT, about 10 million downloads, from the Tauri project) uses this call, exclusively since 0.10.0 so a taken hotkey is reported ([changelog](https://github.com/tauri-apps/global-hotkey/blob/dev/CHANGELOG.md)). It needs an event loop on the main thread, with the manager created there ([README](https://github.com/tauri-apps/global-hotkey/blob/dev/README.md)). It covers Windows and Linux X11 too.

### Both Command keys: an event tap

**System API.** [`CGEventTapCreate`](https://developer.apple.com/documentation/coregraphics/cgevent/tapcreate(tap:place:options:eventsofinterest:callback:userinfo:)) watching `flagsChanged` events, which fire when a modifier goes down or up. Left and right Command are told apart by the device bits `NX_DEVICELCMDKEYMASK` (0x8) and `NX_DEVICERCMDKEYMASK` (0x10) in `IOLLEvent.h`, or by key code. A tap is either *listen-only* or an active filter that can change events. AppCap only needs listen-only.

**Permission.** A listen-only tap is gated by Input Monitoring: `CGPreflightListenEventAccess()` and `CGRequestListenEventAccess()` (macOS 10.15). An active tap uses a different grant, for posting events, which is shown under Accessibility. An Apple engineer confirms both points in [thread 857997](https://developer.apple.com/forums/thread/857997), and calls the behaviour of modifier-change events a bit odd. A developer's tests reported there found that key presses needed Input Monitoring, and that the request call showed an alert on macOS 26.6.2 but not on 15.8.3 or a 27.3 beta. Exactly what a listen-only tap receives for modifier changes without the permission is not verified. The [Input Monitoring list](https://support.apple.com/guide/mac-help/mchl4cedafb6/mac) is where the user turns it on.

**Other options.** [`NSEvent.addGlobalMonitorForEvents`](https://developer.apple.com/documentation/appkit/nsevent/addglobalmonitorforevents(matching:handler:)) can observe modifier changes, with key events only for accessibility-trusted programs. [`CGEventSource.flagsState`](https://developer.apple.com/documentation/coregraphics/cgeventsource/flagsstate(_:)) reads the current modifiers and could be polled; its permission needs are not verified.

**Rust route.**

- [`core-graphics`](https://github.com/servo/core-foundation-rs) 0.25.0 (2025-05-27) wraps event taps, including listen-only ones for modifier changes. [`objc2-core-graphics`](https://docs.rs/objc2-core-graphics) 0.3.2 binds the raw calls. Either way AppCap writes the small left/right state machine itself.
- [`handy-keys`](https://github.com/handy-computer/handy-keys) 0.3.6 (2026-12-04, MIT, about 192,000 downloads, 40 stars, first released 2026-01) reports left and right Command separately and supports modifier-only hotkeys on all three platforms. Two catches, from its source: on macOS it opens an active tap, so it asks for Accessibility rather than Input Monitoring; and a hotkey declared with both Command bits matches when *either* key is down, so "both at once" has to be checked by AppCap on top of its raw key events.
- `global-hotkey` cannot express modifier-only hotkeys at all. [`rdev`](https://crates.io/crates/rdev) (last release 2023) is stale.

### Known failure cases

- **Secure input.** While any program has secure input switched on (password fields do this, and some programs leave it on), macOS passes no keyboard events to event taps, per Apple's archived note [TN2150](https://developer.apple.com/library/archive/technotes/tn2150/_index.html). `IsSecureEventInputEnabled()` (`CarbonEventsCore.h`) detects it. Whether modifier-change events and registered hotkeys are also blocked is not verified.
- The system disables a tap that responds too slowly and sends `kCGEventTapDisabledByTimeout` (`CGEventTypes.h`); the program must switch it back on.
- Taps at the lowest level need root (`CGEvent.h`); AppCap should tap at the session level.
- Both Command keys can be pressed by accident. Codex uses the same chord for [Appshots](https://learn.chatgpt.com/codex/appshots), and a listen-only tap does not consume the keys, so a user running both tools should expect both to react.

## 6. Clipboard, paste keystroke and bringing the agent forward

These are the raw parts of delivery. Which of them a given agent accepts, and in what form, is the subject of other tickets.

### Clipboard

**System API.** [`NSPasteboard`](https://developer.apple.com/documentation/appkit/nspasteboard): `clearContents`, then `writeObjects`. One [`NSPasteboardItem`](https://developer.apple.com/documentation/appkit/nspasteboarditem) can carry several representations of the same thing (for example PNG data and a string), and the receiving app picks one. Several items can also be written, and the receiving app decides whether it reads more than the first. So "screenshot and window text on the clipboard" does not mean one paste delivers both.

**Rust route.**

- [`arboard`](https://github.com/1Password/arboard) 3.7.0 (2026-10-15, MIT or Apache-2.0, about 86 million downloads, 995 stars): each set call (text, HTML, screenshot) clears the pasteboard first, so it cannot place a screenshot and text together ([osx.rs](https://github.com/1Password/arboard/blob/master/src/platform/osx.rs)).
- [`clipboard-rs`](https://github.com/ChurchTao/clipboard-rs) 0.3.6 (2026-12-06, MIT, about 1.8 million downloads, 184 stars): writes one item with several representations at once, including PNG, text, HTML and arbitrary types ([macos.rs](https://github.com/ChurchTao/clipboard-rs/blob/master/src/platform/macos.rs)).
- `objc2-app-kit` directly, for full control over items and types.

**Privacy and permission.** Writing needs none. Reading is being restricted: macOS 15.4 added [`accessBehavior`](https://developer.apple.com/documentation/appkit/nspasteboard/accessbehavior-swift.enum), and Apple [announced](https://developer.apple.com/documentation/updates/appkit) an alert when a program reads the general pasteboard without a user's paste action. If AppCap saves the user's clipboard and restores it after delivery, it reads the pasteboard and may trigger that alert. Whether the alert is enforced on macOS 26 and 27 is not verified.

**Other failure cases.** Clipboard managers record what AppCap writes, and Universal Clipboard can copy it to the user's other Apple devices. Neither is a network connection by AppCap, but both matter for what must never be retained.

### Synthesised paste keystroke

**System API.** Build key events and [post](https://developer.apple.com/documentation/coregraphics/cgevent/post(tap:)) them, or send them to one process with [`CGEventPostToPid`](https://developer.apple.com/documentation/coregraphics/cgevent/posttopid(_:)) (macOS 10.11).

**Permission.** Posting events: `CGPreflightPostEventAccess()` and `CGRequestPostEventAccess()` (macOS 10.15), shown under Accessibility, and on macOS 27.3 subject to section 7.

**Rust route.** [`enigo`](https://github.com/enigo-rs/enigo) 0.6.1 (2025-08-28, MIT, about 4.8 million downloads, 1,814 stars, 51 open issues) works on all three platforms, can trigger the accessibility prompt, and finds the key code for "v" in the current keyboard layout. `core-graphics` or `objc2-core-graphics` can post the events directly.

**Known failure cases.**

- The Command keys of the trigger may still be held down when the paste is sent, which changes its meaning. Wait for release.
- A fixed key code is wrong on non-QWERTY layouts.
- Posting is asynchronous and gives no confirmation that the target accepted anything. Restoring the clipboard too soon makes the app paste the old content.
- In terminals the paste command and what it accepts vary. This belongs to the delivery tickets.

### Bringing another app forward

**System API.** `NSRunningApplication.activate`. macOS 14 changed the rules: activation is a request that the system may refuse, the old "ignoring other apps" option is deprecated and has no effect, and the reliable case is *cooperative activation*, where the app that currently has focus yields to another ([AppKit release notes for macOS 14](https://developer.apple.com/documentation/macos-release-notes/appkit-release-notes-for-macos-14), [`activate(from:options:)`](https://developer.apple.com/documentation/appkit/nsrunningapplication/activate(from:options:)), [`yieldActivation(to:)`](https://developer.apple.com/documentation/appkit/nsapplication/yieldactivation(to:))). At the moment of a trigger the target app has focus, not AppCap, so AppCap cannot count on the cooperative case.

The accessibility API offers another route: set `AXFrontmost` on the app element and perform `AXRaise` on the window (`AXAttributeConstants.h`, `AXActionConstants.h`). Whether either route works reliably from a background program on macOS 14 and later is not verified and should be prototyped first.

To know which agent was used last, observe [`NSWorkspaceDidActivateApplicationNotification`](https://developer.apple.com/documentation/appkit/nsworkspace/didactivateapplicationnotification). It identifies apps, not tabs or panes inside a terminal; no general system API for those was found.

**Rust route.** `objc2-app-kit` binds both activation calls; the AX calls come from `objc2-application-services`.

## 7. Permissions, prompts and code signing

### Which permission covers what

| Permission (System Settings name) | What AppCap uses it for | Check and request |
| --- | --- | --- |
| Screen & System Audio Recording | Screenshot; window titles from the window list | `CGPreflightScreenCaptureAccess`, `CGRequestScreenCaptureAccess` |
| Accessibility, or System & App Protection Override on 27.3 | Window text, document path, URL, focused window, raising windows | [`AXIsProcessTrustedWithOptions`](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions) |
| Posting events (listed under the row above) | Paste keystroke | `CGPreflightPostEventAccess`, `CGRequestPostEventAccess` |
| Input Monitoring | Both-Command trigger | `CGPreflightListenEventAccess`, `CGRequestListenEventAccess` |
| Automation | Only if AppleScript were used | Prompted per target app |
| None documented | Hotkey registration, app name, writing the clipboard | |

The accessibility prompt is asynchronous: the call returns the current state at once and does not wait for the user. A program should check again later and explain what is missing. The `handy-keys` source also notes that the answer is cached per process, so a revoked grant can still read as trusted until restart; this is not verified.

### macOS 27.0 to 27.3: the permission was renamed and then split

- Before 27.3, macOS 27 called the accessibility list "Device Control and Data Access". The 27.3 release notes name it that way, and a developer in [thread 860616](https://developer.apple.com/forums/thread/860616) dates the rename from "Accessibility" to 27.0.
- [macOS 27.3](https://developer.apple.com/documentation/macos-release-notes/macos-27_3-release-notes), released 2026-12-14 ([Apple's release list](https://support.apple.com/en-us/100100)), splits it into **Accessibility** and **System & App Protection Override** ([announcement](https://developer.apple.com/news/?id=oqng0zjk), 2026-11-16).
- Assistive technologies can request an entitlement to stay under Accessibility. Apple had not published its details. An Apple engineer says in [thread 858570](https://developer.apple.com/forums/thread/858570) that products using the accessibility API for other purposes are not eligible and land in the Override setting. AppCap is such a product on any plain reading.
- Under the Override, the user [chooses which apps](https://support.apple.com/en-us/149699) the program may control, each set to "Ask First" or "At Any Time". The alternative, "Bypass System Protections", grants all apps, requires the user's password and shows warnings that the program can read and change all data and monitor everything.
- macOS shows an indicator while a program controls another app through this setting.
- Grants made before the update stay. Apple says "known apps" are unaffected, without saying how an app becomes known ([thread 862005](https://developer.apple.com/forums/thread/862005) confirms nothing is published).
- Developers reported that on 27.3 pre-releases the request call showed no alert and did not add the program to the list, so the user had to add it by hand ([thread 860570](https://developer.apple.com/forums/thread/860570)). An Apple engineer said the third beta changed this area. The behaviour of the released version is not verified.

**What this means for AppCap.** If reading another app's tree counts as controlling it, a user must either add every app they might capture, one by one, or grant the password-protected blanket override. With "Ask First", a capture would stop for a confirmation. Apple's pages speak of "control" and do not say how plain reading is treated; a [third-party write-up](https://recall.ai/blog/ax-app-access) says there is no read-only level and that each target app is authorised separately. This has to be tested on a macOS 27.3 machine before the design relies on the accessibility tree. It also affects the paste keystroke, which posts events to the agent's app.

### Keeping grants across rebuilds

macOS remembers a grant against the program's *designated requirement*, a rule in the code signature that says which later builds count as the same program ([TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)).

- Signed with an Apple Development or Developer ID certificate, the rule names the identifier and the developer team, so rebuilds keep their grants. The two certificate types do not count as each other.
- Signed *ad hoc* (no certificate), the rule is tied to that exact build, so every rebuild asks again. Rust builds for Apple silicon are commonly ad hoc signed by the linker; this document did not verify that from a primary source.
- Apple engineers advise a stable signing identity even during development ([thread 730043](https://developer.apple.com/forums/thread/730043)).
- A program started from a terminal is usually attributed to the terminal app, so the terminal's grants apply and AppCap appears under its name. A program launched by an app is attributed to that app; launch agents need registration or an associated bundle identifier ([thread 756510](https://developer.apple.com/forums/thread/756510), which calls the search rule undocumented).
- On macOS 26.1 bare command-line executables did not appear in the privacy lists ([thread 806187](https://developer.apple.com/forums/thread/806187), where an Apple engineer calls it a bug and advises an app bundle; [thread 807323](https://developer.apple.com/forums/thread/807323)).
- Apple [lists](https://developer.apple.com/documentation/security/protecting-user-data-with-app-sandbox) the use of accessibility APIs in assistive apps among the things that do not work under the App Sandbox, so AppCap should plan to ship outside the Mac App Store. Notarisation requires the [hardened runtime](https://developer.apple.com/documentation/security/hardened-runtime).

For development this means: build into a `.app` bundle with a fixed bundle identifier, sign every build with the same certificate, and launch it as an app rather than from a shell. An open-source project also has to decide whose certificate signs released builds, and what users who build from source see.

## 8. How long a tree walk takes, and how to bound it

**No primary source gives a number for this.** No published benchmark of elements per second for the macOS AX API was found. It has to be measured in a prototype, on large web pages, long editor documents and large tables.

What the sources do say:

- Each element costs inter-process calls, and there is no call that returns a whole subtree. The xa11y project puts it at two to three round trips per element and reports that an unbounded walk of a complex app is slow enough to look hung ([design notes](https://github.com/xa11y/xa11y/blob/main/design/shell-surfaces/PROPOSAL.md)). This is one project's experience.
- Apple gives no default for the messaging timeout; it can be set for the whole process or per element with `AXUIElementSetMessagingTimeout` (`AXUIElement.h`).

Ways to bound the walk:

1. Run it off the main thread, so hotkeys stay responsive.
2. Set a short messaging timeout, so a hung app cannot stall the capture.
3. Apply an overall deadline and caps on elements, depth and characters. The prior art limits depth to 64 and skips elements already visited ([ComputerUseCore.swift](https://github.com/EYHN/kwwk-computer-use-core/blob/HEAD/Sources/KWWKComputerUseCore/ComputerUseCore.swift)), and shortens each field, to 500 characters for values, when it writes the text ([StateFormatter.swift](https://github.com/EYHN/kwwk-computer-use-core/blob/HEAD/Sources/KWWKComputerUseCore/StateFormatter.swift)). A 500-character cap would cut off document text, so AppCap needs a different budget.
4. Fetch attributes in batches, and page through large child lists.
5. For web areas and large text controls, fetch text in bulk (text markers, `AXStringForRange`) instead of walking every leaf.
6. Skip the menu bar and other windows; start at the target window.
7. When a limit is hit, keep what was read and mark the window text as incomplete.

Request the screenshot first, so that it records what the user saw at the trigger while the text walk continues.

## 9. The crate base

One family, `objc2` ([repository](https://github.com/madsmtm/objc2); `objc2` 0.6.5, framework crates 0.3.2), covers AppKit, Core Graphics, ScreenCaptureKit and Application Services, is maintained together and is permissively licensed. Its cost is low-level, partly `unsafe` code. A sensible starting set for the macOS platform module:

| Job | Crate |
| --- | --- |
| Apps, activation, pasteboard | `objc2-app-kit` |
| Accessibility | `objc2-application-services` |
| Screenshot | `objc2-screen-capture-kit`, or `screencapturekit` for a safer interface |
| Event tap, posting, permission checks | `objc2-core-graphics` or `core-graphics` |
| Custom hotkey | `global-hotkey` |

Bindings to Carbon's hotkey calls were not confirmed in `objc2-carbon`, which is one more reason to use `global-hotkey` for that job.

## 10. Not verified

Nothing here was run. In addition:

1. Whether macOS 27.3 treats reading another app's accessibility tree as "control" that needs per-app approval, and what the request calls do on the released version.
2. How often the screen capture reminder appears for `SCScreenshotManager` on macOS 26 and 27.
3. Whether Apple silicon linker signing behaves as described in section 7.
4. Whether a plain tree walk switches on web accessibility in a current Chrome, Edge or Electron app, and how long it takes to appear.
5. Whether text markers return complete page text, including off-screen text, in all three engines.
6. What Terminal, iTerm2 and GPU-drawn terminals expose as window text.
7. What virtualised lists and editors (for example long chats or code editors) expose beyond the viewport.
8. Whether window contents need Screen Recording as well as Accessibility to be read, on macOS 26 and later.
9. What a listen-only tap receives for modifier changes without Input Monitoring, and whether secure input blocks modifier changes or registered hotkeys.
10. Whether a background program can reliably bring another app forward on macOS 14 and later.
11. Whether pasteboard read alerts are enforced today.
12. Tree walk speed on large windows.
13. That `RegisterEventHotKey` needs no permission. Apple documents none, and says nothing either way.
14. Whether a new Screen Recording grant takes effect without restarting the program.

## 11. Questions this raises

1. **Can AppCap still capture any app in one keypress on macOS 27.3 and later?** A prototype on such a machine should test what a new, non-assistive program must be granted to read an arbitrary app's text and to post a paste to the agent, whether "Ask First" interrupts, whether the request call adds the program to the list, and whether the screenshot-only path is unaffected.
2. **How is AppCap packaged and signed on macOS?** It needs an app bundle and a stable certificate from the first prototype, for developers and for people who build from source.
3. **What is the minimum macOS version?** `SCScreenshotManager` needs 14.0; `screencapturekit` and the SDK needs add build constraints.
4. **Should the default trigger be both Command keys,** given that it needs one more permission than an ordinary hotkey and is the same chord Codex uses?
5. **What happens on the first capture of a browser or Electron app** whose text is not there yet: wait and retry, switch accessibility on when the app gets focus, or deliver without text?
6. **What are the text budget and the time budget** for a capture, and how is incomplete window text marked?
7. **Does AppCap restore the user's clipboard** after delivery, given that reading it may raise an alert?
