# How a secure field is recognised on macOS, Windows and Linux

Research for [issue #25](https://github.com/globalanomalyindex/AppCap/issues/25). Written 2026-12-22.

A **secure field** is a field whose app marks its contents as secret, such as a password box. AppCap has decided never to read a secure field's value, nor the value's length. This document finds out how to recognise such a field before reading it, and where recognition fails.

Everything here comes from reading documentation and source code. **Nothing was run.** A statement marked **(inference)** follows from the code but needs a test on a real system before AppCap relies on it. Source links point at fixed commits or release tags.

## Terms

- An **accessibility API** is the operating system interface through which screen readers, and AppCap, read other apps' user interfaces. macOS has the AX API, Windows has UI Automation (**UIA**), and Linux desktops have **AT-SPI2** (toolkits often reach it through a library called **ATK**).
- That interface presents a window as a tree of **elements**. Each has a **role** (what kind of thing it is) and, often, a **value** (what it holds). macOS also has a **subrole**, a second, narrower role.
- The **marker** is whatever the app sets on an element to say its contents are secret.
- A **bullet** here means any stand-in character shown instead of a real one.
- A **bulk read** is one call that returns the text of many elements at once, such as a whole web page.

## Short answer

Ask only for the identifying properties first. If the element is marked, read **nothing else** from it or from anything under it: no value, no text, no children, no selection, no ranges, no character count. Keep its label only if the label was obtained without touching the field's contents.

| Platform | Treat the element as a secure field when |
|---|---|
| macOS | its subrole is [`AXSecureTextField`](https://developer.apple.com/documentation/applicationservices/kaxsecuretextfieldsubrole) (the role alone is an ordinary text field), or its [`AXContainsProtectedContent`](https://developer.apple.com/documentation/appkit/nsaccessibility-swift.struct/attribute/containsprotectedcontent) attribute is true |
| Windows | UIA [`IsPassword`](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-automation-element-propids) is true, whatever the control type |
| Linux | its AT-SPI role is [`ATSPI_ROLE_PASSWORD_TEXT`](https://github.com/GNOME/at-spi2-core/blob/f13fa91f7f272780f47ca7b2a232026c708ad89c/atspi/atspi-constants.h#L1086), or its object attribute `text-input-type` is `password` ([set by Chromium](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/ui/accessibility/platform/ax_platform_node_base.cc#L1507-L1516) and [by Firefox](https://github.com/mozilla-firefox/firefox/blob/a05ab036b550f8363ea85944026437dd178abae0/accessible/html/HTMLFormControlAccessible.cpp#L309-L317)) |

The check is necessary but not sufficient. Four things limit it.

1. **A field can stay marked while the accessibility API hands out the real password.** This happens with built-in "reveal" controls in Firefox, in GTK 4 and, by inference, in Chromium-based browsers. The rule "read nothing from a marked element" covers the element itself. It does not cover bulk reads through a parent or the whole document, so AppCap should not use those.
2. **Some fields are never marked.** Flutter desktop apps on macOS and Windows do not mark their password fields at all. Several other cases are listed below.
3. **A "show password" toggle that turns the field into ordinary text removes the marker**, and the field then looks like any other text field.
4. **The length usually leaks** to any reader that asks, and it is visible as bullets in the screenshot.

Every accessibility API leaves the marker to the app. On Windows the property [defaults to false](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-automation-element-propids), so a control that does not implement it looks exactly like one that is not secret.

## By platform and app type

"Real" means the password's own characters. "Value" means the ordinary value property. Sources for each row are in the sections that follow.

| Platform and app type | What marks the field | What the value returns | Does the length leak? | After "show password" |
|---|---|---|---|---|
| macOS, AppKit `NSSecureTextField` | Subrole `AXSecureTextField` (the constant exists; what AppKit attaches it to is closed source) | **Not verified** | Not verified | Not verified |
| macOS, SwiftUI `SecureField` | Not verified | Not verified | Not verified | Not verified |
| macOS, Safari and WebKit | Subrole, **but not if the input has any ARIA `role`** | Bullets as drawn | Yes | Page toggle: marker gone, real |
| macOS, Chrome, Edge, Electron | Subrole | Bullets | Yes | Page toggle: marker gone, real. Built-in reveal: marker stays, value bullets, **other text reads real (inference)** |
| macOS, Firefox | Subrole | Text as drawn: bullets | Yes | "Reveal Password": marker stays **(inference)**, value **real** |
| macOS, Qt | Subrole | Bullets | Yes | Marker gone, real |
| macOS, Java Swing | Subrole | Echo characters | Yes | Echo character turned off: still marked, text calls return null characters |
| macOS, Flutter | **Nothing** | Bullets, but **the real text in a field that has been typed into (inference)** | Yes | Real |
| Windows, classic Win32 edit control | `IsPassword` (from the `ES_PASSWORD` style) | An error | No text interface in the reference proxy | Marker gone |
| Windows, WinForms `TextBox` | `IsPassword` | The words "access denied", localised | Yes, through the text interface | Marker gone |
| Windows, WPF `PasswordBox` | `IsPassword` | Empty string | Yes, through the text interface | Not determined |
| Windows, WinUI `PasswordBox` | `IsPassword`, always | Not determined | Not determined | **Stays marked**; what text calls return is not determined |
| Windows, Chrome, Edge, Electron | `IsPassword` | Bullets, not the error the UIA rules require | Yes | As Chromium above |
| Windows, Firefox | `IsPassword` | Text as drawn | Yes | "Reveal Password": marker stays, value **real** |
| Windows, Qt | `IsPassword` | Bullets (but see Qt below) | Yes | Marker gone, real |
| Windows, Flutter | **Nothing** | Bullets | Yes | Real |
| Linux, GTK 3 | Password-text role while the text is hidden | Bullets | Yes | Marker gone, real |
| Linux, GTK 4 password entry | Password-text role | Bullets from `GetText`; **real from `GetCharacterAtOffset`, even while hidden** | Yes | **Stays marked, `GetText` returns real** |
| Linux, GTK 4 entry with only visibility turned off | **Nothing** | Bullets from `GetText`, real from `GetCharacterAtOffset` | Yes | Real |
| Linux, Qt | Password-text role | Bullets (but see Qt below) | Yes | Marker gone, real |
| Linux, Chrome, Edge, Electron | Password-text role and `text-input-type` (an ARIA `combobox` role loses the role) | Bullets | Yes | As Chromium above |
| Linux, Firefox | Password-text role and `text-input-type` | Text as drawn | Yes | "Reveal Password": marker stays, **real** |
| Linux, Flutter | Password-text role | Bullets | Yes | Marker gone, real |

## macOS

The system headers define one secure subrole, `kAXSecureTextFieldSubrole`, and [no secure role](https://developer.apple.com/documentation/applicationservices/axroleconstants_h). AppKit names the same [subrole](https://developer.apple.com/documentation/appkit/nsaccessibility-swift.struct/subrole/securetextfield) and, separately, a [protected-content attribute](https://developer.apple.com/documentation/appkit/nsaccessibility-swift.struct/attribute/containsprotectedcontent). The SDK header `AppKit/NSAccessibility.h` says an app can switch the latter off, in which case it is ignored. None of the Chromium, WebKit or Firefox files searched sets it, so the subrole is the check that matters for browsers. A tool that tests the role alone for "secure" misses every password field ([an earlier survey](https://github.com/globalanomalyindex/AppCap/blob/research/tree-to-text-formats/docs/research/tree-to-text-formats.md) found one that does this).

Apple's pages for [`NSSecureTextField`](https://developer.apple.com/documentation/appkit/nssecuretextfield) and [`SecureField`](https://developer.apple.com/documentation/swiftui/securefield) say the typed text is hidden. Neither says what an accessibility reader receives. `NSSecureTextFieldCell` [draws bullets by default](https://developer.apple.com/documentation/appkit/nssecuretextfieldcell/echosbullets), which says something about the screen, not about `AXValue`.

`NSSecureTextField` also turns on [secure event input](https://developer.apple.com/library/archive/technotes/tn2150/_index.html), and a function reports whether it is on. The note does not offer a way to learn which field or process turned it on, so it cannot serve as the marker.

## Windows

Microsoft requires that a password edit control report [`IsPassword` as true and answer a value query with an error](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-supporteditcontroltype), and that its name never contain the contents. It also says text providers [should not expose protected content](https://learn.microsoft.com/en-us/dotnet/framework/ui-automation/ui-automation-textpattern-overview), and that UIA does not judge whether the reading program can be trusted. In practice implementations differ, so AppCap cannot rely on getting an error.

- **Win32 edit controls.** The `ES_PASSWORD` style [masks the text and disables copying it](https://learn.microsoft.com/en-us/windows/win32/controls/about-edit-controls). The managed reference proxy derives [`IsPassword` from that style](https://github.com/dotnet/wpf/blob/6bdc37ecaa75215588bf41ee80704df115756be8/src/Microsoft.DotNet.Wpf/src/UIAutomation/UIAutomationClientSideProviders/MS/Internal/AutomationProxies/WindowsEditBox.cs#L170-L192), offers no text interface for such a control, and [throws on a value query](https://github.com/dotnet/wpf/blob/6bdc37ecaa75215588bf41ee80704df115756be8/src/Microsoft.DotNet.Wpf/src/UIAutomation/UIAutomationClientSideProviders/MS/Internal/AutomationProxies/WindowsEditBox.cs#L876-L885). The proxy inside Windows itself is closed source. Sending [`EM_SETPASSWORDCHAR` with zero](https://learn.microsoft.com/en-us/windows/win32/controls/em-setpasswordchar), the usual way to reveal, removes the style and so the marker.
- **WinForms.** `IsPassword` follows [the password settings](https://github.com/dotnet/winforms/blob/3776889e5a4e0a15ca499d1b5b856b23f5e21bd3/src/System.Windows.Forms/System/Windows/Forms/Controls/TextBox/TextBoxBase.TextBoxBaseAccessibleObject.cs#L32-L34), the value is a [localised "access denied" string](https://github.com/dotnet/winforms/blob/3776889e5a4e0a15ca499d1b5b856b23f5e21bd3/src/System.Windows.Forms/System/Windows/Forms/Controls/TextBox/TextBoxBase.TextBoxBaseAccessibleObject.cs#L70) rather than an error, and the text interface returns [one password character per real character](https://github.com/dotnet/winforms/blob/3776889e5a4e0a15ca499d1b5b856b23f5e21bd3/src/System.Windows.Forms/System/Windows/Forms/Controls/TextBox/TextBoxBase.TextBoxBaseUiaTextProvider.cs#L268-L280). Clearing the password character [removes the marker](https://github.com/dotnet/winforms/blob/3776889e5a4e0a15ca499d1b5b856b23f5e21bd3/src/System.Windows.Forms/System/Windows/Forms/Controls/TextBox/TextBox.cs#L253).
- **WPF.** [`PasswordBoxAutomationPeer`](https://github.com/dotnet/wpf/blob/6bdc37ecaa75215588bf41ee80704df115756be8/src/Microsoft.DotNet.Wpf/src/PresentationFramework/System/Windows/Automation/Peers/PasswordBoxAutomationPeer.cs) reports `IsPassword`, returns an empty value and supports the text interface, which [fills in one password character per real character](https://github.com/dotnet/wpf/blob/6bdc37ecaa75215588bf41ee80704df115756be8/src/Microsoft.DotNet.Wpf/src/PresentationFramework/System/Windows/Controls/PasswordTextNavigator.cs#L187-L210).
- **WinUI.** `IsPassword` is [hard-coded to true](https://github.com/microsoft/microsoft-ui-xaml/blob/336907e2055bdfe9a68766b99d2bcc0a6f4f8a68/dxaml/xcp/dxaml/lib/PasswordBoxAutomationPeer_Partial.cpp#L76-L82). The control has a [built-in "peek" button, on by default](https://github.com/microsoft/microsoft-ui-xaml/blob/336907e2055bdfe9a68766b99d2bcc0a6f4f8a68/dxaml/xcp/core/native/text/Controls/PasswordBox.cpp#L43), so a revealed WinUI field is still marked.

## Linux

AT-SPI2 marks secrecy with a role, [`ATSPI_ROLE_PASSWORD_TEXT`](https://github.com/GNOME/at-spi2-core/blob/f13fa91f7f272780f47ca7b2a232026c708ad89c/atspi/atspi-constants.h#L1086). Its constants define no "protected" state. Reading goes through separate calls on the [Text interface](https://github.com/GNOME/at-spi2-core/blob/f13fa91f7f272780f47ca7b2a232026c708ad89c/xml/Text.xml#L24-L120), such as `CharacterCount`, `CaretOffset` and `GetText`, so a reader can ask for the role first and then decide whether to make any of them.

**GTK 3.** The role is password text [while the entry's visibility is off](https://github.com/GNOME/gtk/blob/11ba24a1f643447d98c09cf71dfe5be305d94733/gtk/a11y/gtkentryaccessible.c#L464-L468) and [changes back to plain text when the entry is revealed](https://github.com/GNOME/gtk/blob/11ba24a1f643447d98c09cf71dfe5be305d94733/gtk/a11y/gtkentryaccessible.c#L508-L516). Text calls return the [displayed bullets](https://github.com/GNOME/gtk/blob/11ba24a1f643447d98c09cf71dfe5be305d94733/gtk/a11y/gtkentryaccessible.c#L778), and the character count equals the [number of bullets](https://github.com/GNOME/gtk/blob/11ba24a1f643447d98c09cf71dfe5be305d94733/gtk/a11y/gtkentryaccessible.c#L836-L856).

**GTK 4** behaves differently in three ways that matter.

- The role depends on the entry's declared [input purpose (password or PIN)](https://github.com/GNOME/gtk/blob/9fae511e7704325280fa6e5a3ad2d48a6bb5ed52/gtk/gtkaccessible.c#L1488-L1512), not on whether the text is hidden. `GtkPasswordEntry` [sets that purpose](https://github.com/GNOME/gtk/blob/9fae511e7704325280fa6e5a3ad2d48a6bb5ed52/gtk/gtkpasswordentry.c#L207-L208). Its peek toggle [changes only visibility](https://github.com/GNOME/gtk/blob/9fae511e7704325280fa6e5a3ad2d48a6bb5ed52/gtk/gtkpasswordentry.c#L155-L160), so a revealed field stays marked while `GetText` [returns the displayed text](https://github.com/GNOME/gtk/blob/9fae511e7704325280fa6e5a3ad2d48a6bb5ed52/gtk/a11y/gtkatspitext.c#L618-L625), which is [then the real one](https://github.com/GNOME/gtk/blob/9fae511e7704325280fa6e5a3ad2d48a6bb5ed52/gtk/gtktext.c#L2304-L2309).
- An entry that an app hides with `set_visibility(false)` [without declaring a purpose](https://github.com/GNOME/gtk/blob/9fae511e7704325280fa6e5a3ad2d48a6bb5ed52/gtk/gtkentry.c#L2201-L2209) gets an ordinary text box role.
- For `GtkEntry` and `GtkPasswordEntry`, `CharacterCount` is computed from the [real buffer](https://github.com/GNOME/gtk/blob/9fae511e7704325280fa6e5a3ad2d48a6bb5ed52/gtk/a11y/gtkatspitext.c#L939-L947), and **`GetCharacterAtOffset` returns characters from the [real buffer](https://github.com/GNOME/gtk/blob/9fae511e7704325280fa6e5a3ad2d48a6bb5ed52/gtk/a11y/gtkatspitext.c#L675-L687), with no visibility check**. The same code is in the released tags [4.14.0](https://github.com/GNOME/gtk/blob/4.14.0/gtk/a11y/gtkatspitext.c), [4.18.0](https://github.com/GNOME/gtk/blob/4.18.0/gtk/a11y/gtkatspitext.c), [4.20.0](https://github.com/GNOME/gtk/blob/4.20.0/gtk/a11y/gtkatspitext.c) and [4.22.0](https://github.com/GNOME/gtk/blob/4.22.0/gtk/a11y/gtkatspitext.c).

So on GTK 4 the marker is the only protection, and a reader must not call any text method on a marked field.

## Browsers

A browser builds the accessibility tree from the page, so the marker reflects the page's HTML. The engines below mark by input type. So when a page's own "show password" button works by changing the input from `type="password"` to `type="text"`, the field is afterwards unmarked and its value is real. The same applies to a box that merely looks masked (a text input styled with CSS `-webkit-text-security`): it is not a password input, so it is not marked, and Chromium [masks a value only for password inputs](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/third_party/blink/renderer/modules/accessibility/ax_node_object.cc#L5180-L5240).

### Chromium (Chrome, Edge, Electron)

- A password input gets the [protected state](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/third_party/blink/renderer/modules/accessibility/ax_object.cc#L2663) based on [the input's type](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/third_party/blink/renderer/modules/accessibility/ax_object.cc#L3742-L3753). The platforms turn that into [`AXSecureTextField`](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/ui/accessibility/platform/ax_platform_node_cocoa.mm#L2398), [`IsPassword`](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/ui/accessibility/platform/ax_platform_node_win.cc#L5594) and the [password-text role](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/ui/accessibility/platform/ax_platform_node_auralinux.cc#L3050-L3062). On Linux only text fields and search boxes get the role, so a password input given `role="combobox"` is exposed as a combo box. The `text-input-type` attribute still says `password`.
- The value is masked [character for character](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/third_party/blink/renderer/modules/accessibility/ax_node_object.cc#L5180-L5240) according to the input's own style. If the page sets `-webkit-text-security: none` on a password input, the value is real. A [setting that exposes password values to assistive technology](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/third_party/blink/renderer/core/frame/settings.json5#L828-L831) exists and is off by default.
- On Windows a value query [returns the bullets without an error](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/ui/accessibility/platform/ax_platform_node_win.cc#L8394-L8420).
- **Built-in reveal.** Edge shows a [reveal button on password inputs](https://learn.microsoft.com/en-us/microsoft-edge/web-platform/password-reveal). In the upstream code the button [unmasks only the inner editor](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/third_party/blink/renderer/core/html/forms/text_control_inner_elements.cc#L230-L231), leaving the input's own style, which the value uses, unchanged. Platform text for such a field is [built from the descendant text nodes](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/ui/accessibility/ax_computed_node_data.cc#L467-L550), which hold the text as drawn. **So (inference) after a reveal the field is still marked and its value is still bullets, but text interfaces over the field or the page return the real password.** The feature is [off by default in upstream Chromium](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/third_party/blink/renderer/platform/runtime_enabled_features.json5#L5661-L5664). That Edge uses this code is also an inference.
- Electron [renders with Chromium](https://www.electronjs.org/docs/latest/tutorial/accessibility), so the Chromium rows apply. Whether Electron turns the reveal button on was not determined.

### WebKit (Safari, and web views on macOS)

- A field is reported secure when the input is a password or an [obscured autofilled field](https://github.com/WebKit/WebKit/blob/8fff38c560302734651a56c2d6e4dbf88862f207/Source/WebCore/html/HTMLInputElement.h#L149), **unless the element has an ARIA role**, in which case the check [returns false](https://github.com/WebKit/WebKit/blob/8fff38c560302734651a56c2d6e4dbf88862f207/Source/WebCore/accessibility/AccessibilityNodeObject.cpp#L1176-L1182). A password input carrying any recognised `role` attribute is therefore unmarked. What its text then returns is the element's inner text, probably empty, possibly with bulleted children **(inference)**.
- The value is the [text as drawn](https://github.com/WebKit/WebKit/blob/8fff38c560302734651a56c2d6e4dbf88862f207/Source/WebCore/accessibility/AccessibilityRenderObject.cpp#L3319-L3331).
- WebKit goes furthest to protect the other routes: [selected text is empty](https://github.com/WebKit/WebKit/blob/8fff38c560302734651a56c2d6e4dbf88862f207/Source/WebCore/accessibility/AccessibilityRenderObject.cpp#L1501) for secure fields and [text markers are redacted](https://github.com/WebKit/WebKit/blob/8fff38c560302734651a56c2d6e4dbf88862f207/Source/WebCore/accessibility/AXObjectCache.cpp#L5893-L5899). The character count is [still answered](https://github.com/WebKit/WebKit/blob/8fff38c560302734651a56c2d6e4dbf88862f207/Source/WebCore/accessibility/mac/WebAccessibilityObjectWrapperMac.mm#L2402-L2404) although it is not advertised.

### Firefox

- A password input gets the [password role](https://github.com/mozilla-firefox/firefox/blob/a05ab036b550f8363ea85944026437dd178abae0/accessible/html/HTMLFormControlAccessible.cpp#L277-L291) and the [protected state](https://github.com/mozilla-firefox/firefox/blob/a05ab036b550f8363ea85944026437dd178abae0/accessible/html/HTMLFormControlAccessible.cpp#L369-L374). The role maps to [the macOS subrole and the Linux role](https://github.com/mozilla-firefox/firefox/blob/a05ab036b550f8363ea85944026437dd178abae0/accessible/base/RoleMap.inc#L658-L669). The protected state drives [`IsPassword`](https://github.com/mozilla-firefox/firefox/blob/a05ab036b550f8363ea85944026437dd178abae0/accessible/windows/uia/uiaRawElmProvider.cpp#L799-L802). Because the macOS subrole and Linux role follow the accessibility role, a page that overrides the role with ARIA may lose them **(inference)**.
- The value is the [text of the field's contents as drawn](https://github.com/mozilla-firefox/firefox/blob/a05ab036b550f8363ea85944026437dd178abae0/accessible/generic/LocalAccessible.cpp#L1875-L1905), and the Windows value query [applies no password check](https://github.com/mozilla-firefox/firefox/blob/a05ab036b550f8363ea85944026437dd178abae0/accessible/windows/uia/uiaRawElmProvider.cpp#L1159-L1180).
- **Built-in reveal.** The page context menu has a [Reveal Password item](https://github.com/mozilla-firefox/firefox/blob/a05ab036b550f8363ea85944026437dd178abae0/browser/base/content/nsContextMenu.sys.mjs#L1517-L1530). (The reveal *button* is [off by default](https://github.com/mozilla-firefox/firefox/blob/a05ab036b550f8363ea85944026437dd178abae0/modules/libpref/init/StaticPrefList.yaml#L12137-L12141).) Revealing [stops the drawing code masking the text](https://github.com/mozilla-firefox/firefox/blob/a05ab036b550f8363ea85944026437dd178abae0/layout/generic/nsTextFrame.cpp#L109-L122) while the input stays a password input, so **the field keeps its marker and its value is the real password**.

## Toolkits

**Qt widgets.** A line edit whose echo mode is not normal is [reported as a password edit](https://github.com/qt/qtbase/blob/v6.12.1/src/widgets/accessible/simplewidgets.cpp#L727), which becomes the [macOS subrole](https://github.com/qt/qtbase/blob/f08857e177ec37ed8a6729042856521dce1b6d42/src/plugins/platforms/cocoa/qcocoaaccessibility.mm#L217), [`IsPassword`](https://github.com/qt/qtbase/blob/f08857e177ec37ed8a6729042856521dce1b6d42/src/plugins/platforms/windows/uiautomation/qwindowsuiamainprovider.cpp#L694) and the [Linux role](https://github.com/qt/qtbase/blob/f08857e177ec37ed8a6729042856521dce1b6d42/src/gui/accessible/linux/atspiadaptor.cpp#L1774-L1775). What the text calls return depends on the version.

- 6.8.0 returns [asterisks as the value](https://github.com/qt/qtbase/blob/v6.8.0/src/widgets/accessible/simplewidgets.cpp#L675) and [nothing from range reads](https://github.com/qt/qtbase/blob/v6.8.0/src/widgets/accessible/simplewidgets.cpp#L787), though the [character count is real](https://github.com/qt/qtbase/blob/v6.8.0/src/widgets/accessible/simplewidgets.cpp#L854).
- 6.10.0 to 6.12.1 return [whatever is displayed](https://github.com/qt/qtbase/blob/v6.12.1/src/widgets/accessible/simplewidgets.cpp#L687). In the "echo while editing" mode that is [the real password while the user types](https://github.com/qt/qtbase/blob/v6.12.1/src/widgets/widgets/qwidgetlinecontrol.cpp#L80-L82), and in ordinary password mode it can include the [last typed character for a moment](https://github.com/qt/qtbase/blob/v6.12.1/src/widgets/widgets/qwidgetlinecontrol.cpp#L66-L79). The 6.13.0 beta 1 has no fix either.
- A [fix committed on 2026-12-17](https://github.com/qt/qtbase/commit/5fb6a0500e34c7b3d46c4e4ad82c3eea4ccacd7c) masks these for accessibility readers. It is marked for backport and was not in a tagged release when this was written.

**Qt Quick** marks a `TextInput` whose [echo mode is not normal](https://github.com/qt/qtdeclarative/blob/eacc0ea9853e99b32dab6500ceee28a1b9e1d0cb/src/quick/accessible/qaccessiblequickitem.cpp#L461) and returns its [displayed text](https://github.com/qt/qtdeclarative/blob/eacc0ea9853e99b32dab6500ceee28a1b9e1d0cb/src/quick/accessible/qaccessiblequickitem.cpp#L713).

**Flutter.** The framework flags an obscured field and [replaces its semantic value with bullets](https://github.com/flutter/flutter/blob/11c0e2ee1f57ec946d9741debbe210ede30b201b/packages/flutter/lib/src/rendering/editable.dart#L1343-L1369). The desktop engine [passes the flag on](https://github.com/flutter/flutter/blob/11c0e2ee1f57ec946d9741debbe210ede30b201b/engine/src/flutter/shell/platform/embedder/embedder.h#L328), and then:

- **Linux** maps it to the [password-text role](https://github.com/flutter/flutter/blob/11c0e2ee1f57ec946d9741debbe210ede30b201b/engine/src/flutter/shell/platform/linux/fl_accessible_node.cc#L322-L324).
- **macOS and Windows ignore it.** The shared bridge [sets no protected state](https://github.com/flutter/flutter/blob/11c0e2ee1f57ec946d9741debbe210ede30b201b/engine/src/flutter/shell/platform/common/accessibility_bridge.cc#L381-L420), and no other desktop accessibility file searched reads the flag.
- On macOS an editable field is a [plain `NSTextField` subclass](https://github.com/flutter/flutter/blob/11c0e2ee1f57ec946d9741debbe210ede30b201b/engine/src/flutter/shell/platform/darwin/macos/framework/Source/FlutterTextInputSemanticsObject.mm#L65), and when text changes the input plugin [writes its unmasked text model](https://github.com/flutter/flutter/blob/11c0e2ee1f57ec946d9741debbe210ede30b201b/engine/src/flutter/shell/platform/darwin/macos/framework/Source/FlutterTextInputPlugin.mm#L656-L667) into [that field's string value](https://github.com/flutter/flutter/blob/11c0e2ee1f57ec946d9741debbe210ede30b201b/engine/src/flutter/shell/platform/darwin/macos/framework/Source/FlutterTextInputSemanticsObject.mm#L83-L92). **So (inference) a focused or recently edited Flutter password field on macOS is an unmarked text field holding the real password.** This is the most serious gap found and should be tested first.

**Java Swing.** `JPasswordField` has a [password role and returns echo characters](https://github.com/openjdk/jdk/blob/4cf944a9e3c808a53db8c27e52e53b513586b778/src/java.desktop/share/classes/javax/swing/JPasswordField.java#L455-L601), and the macOS bridge maps it to the [secure subrole](https://github.com/openjdk/jdk/blob/4cf944a9e3c808a53db8c27e52e53b513586b778/src/java.desktop/macosx/native/libawt_lwawt/awt/JavaComponentAccessibility.m#L1154-L1155). Java on Windows and Linux uses separate bridges that were not examined.

## Other ways a value can reach window text

Skipping the value of a marked element closes only the obvious route.

| Route | What happens | What AppCap should do |
|---|---|---|
| Bulk document read (UIA text range over a document, macOS text markers) | Chromium's [range code](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/ui/accessibility/ax_range.h) has no password check, and Firefox's [range code](https://github.com/mozilla-firefox/firefox/blob/a05ab036b550f8363ea85944026437dd178abae0/accessible/base/TextLeafRange.cpp) has none either. Normally they see bullets. After a built-in reveal they see the real password **(inference)**. WebKit redacts its markers | Do not use bulk reads. Build window text element by element |
| Child elements of the field | Chromium password inputs [can have children](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/third_party/blink/renderer/modules/accessibility/ax_object.cc#L999), whose text is [the text as drawn](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/third_party/blink/renderer/modules/accessibility/ax_node_object.cc#L5662) | Do not descend into a marked element |
| A parent's or label's name | Chromium builds names from the [masked value](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/third_party/blink/renderer/modules/accessibility/ax_node_object.cc#L8741-L8777), and WebKit [substitutes bullets](https://github.com/WebKit/WebKit/blob/8fff38c560302734651a56c2d6e4dbf88862f207/Source/WebCore/accessibility/AccessibilityNodeObject.cpp#L4718-L4723). Bullets still give the length. Chromium's Linux parent text holds a [placeholder character for child elements](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/ui/accessibility/ax_computed_node_data.cc#L240-L275), not their contents | Skipping the field does not strip these. Accept, or strip runs of bullets from names (which would be guessing) |
| Selection and caret | Chromium on macOS answers [selected text and range](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/ui/accessibility/platform/browser_accessibility_cocoa.mm#L1620-L1645) with no password check, as does [Firefox](https://github.com/mozilla-firefox/firefox/blob/a05ab036b550f8363ea85944026437dd178abae0/accessible/mac/mozTextAccessible.mm#L86-L108) | Never ask a marked element for selection. Do not ask a document for its selected text if the selection may cover a marked field |
| Character counts and ranges | `AXNumberOfCharacters` gives the length in [Chromium](https://github.com/chromium/chromium/blob/128e6427cbd6c7e58ca47755767931ff9deae683/ui/accessibility/platform/browser_accessibility_cocoa.mm#L1248-L1270) and [Firefox](https://github.com/mozilla-firefox/firefox/blob/a05ab036b550f8363ea85944026437dd178abae0/accessible/mac/mozTextAccessible.mm#L82); GTK and Qt report `CharacterCount` as above | Never ask a marked element |
| Per-character calls | GTK 4 returns real characters, as above | Never call them on a marked element |
| Fetching many properties at once | A UIA [cache request](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-cachingforclients) fetches every named property for every element in scope, before the caller can inspect `IsPassword` | Never put a value or text property in a subtree cache request. Fetch the marker first, then values element by element |
| A second value property | Windows also exposes a [legacy value property](https://learn.microsoft.com/en-us/windows/win32/winauto/uiauto-control-pattern-propids), and Firefox's [legacy value query](https://github.com/mozilla-firefox/firefox/blob/a05ab036b550f8363ea85944026437dd178abae0/accessible/windows/msaa/MsaaAccessible.cpp#L708-L734) applies no password check | Apply the same skip to every value property |

## What follows for AppCap

These are proposals, not decisions.

1. Read in two steps: first role, subrole and the marker; only then anything that carries text.
2. Treat a marked element as a leaf. Emit that a secure field is there and that its value was not captured.
3. If asking for the marker fails with an error, treat the element as secure.
4. Never use a document-wide or subtree-wide text read, on any platform.
5. Do not describe secure-field handling as a guarantee. The published limits should say that AppCap skips fields that apps declare secret, and name the known cases where apps do not declare them.

## What could not be verified

- What `AXValue`, `AXNumberOfCharacters` and selection return for AppKit's `NSSecureTextField` and SwiftUI's `SecureField`. The implementation is closed and the documentation is silent.
- Every statement marked **(inference)**, above all the Flutter macOS and built-in-reveal cases.
- Whether Edge's shipping reveal button uses the upstream Chromium code.
- The behaviour of the Win32 edit proxy built into Windows, and of WinUI's text interface on a revealed password.
- WebKitGTK's mapping on Linux, the Java bridges on Windows and Linux, and apps that draw their own controls without any of the toolkits above.
- Terminal password prompts. A terminal has no field to mark; no primary source on what its accessibility text contains during a prompt was examined.
- Whether any of the gaps in GTK 4 or Flutter has already been reported to those projects.
- Whether Electron turns on Chromium's reveal button.

## Questions this raises

1. **Should there be a test fixture on each platform** (dummy passwords only) that confirms what each toolkit and browser returns, before the secure-field code is written? The Flutter macOS, Chromium reveal and AppKit cases need it most.
2. **What should AppCap do for a toolkit known not to mark secure fields**, such as Flutter on macOS and Windows? Withholding all its text field values would follow from knowing the toolkit, not from a declaration about the field, which the rule of holding back only what an app or operating system declares (the basis of [issue #8](https://github.com/globalanomalyindex/AppCap/issues/8)) does not clearly allow.
3. **Does "never reads the value's length" cover the screenshot and labels?** The screenshot shows bullets, and some labels and parent names repeat them.
4. **The earlier statement that revealing a password drops the marker** holds for type-swapping toggles but not for Firefox's "Reveal Password", GTK 4's peek or WinUI's peek. The published limits should be worded to match.
5. **Should the gaps be reported upstream** to GTK and Flutter?
