# How AppCap's browser extension hands over a web app's data

Researched and tested on 2026-12-22 for [How does AppCap's browser extension hand over a web app's data when a capture is taken?](https://github.com/globalanomalyindex/AppCap/issues/41). It builds on [Can one small local program read any app's data without code for each app?](https://github.com/globalanomalyindex/AppCap/blob/research/universal-reader/docs/research/universal-reader.md). Words are used as `GLOSSARY.md` defines them.

The tests ran on macOS 26.4, nearly all in Chrome 159, in empty profiles with made-up documents and four public web apps. The code is a [throwaway prototype](https://github.com/globalanomalyindex/AppCap/tree/prototype/browser-extension/prototypes/browser-extension), and a small Swift program stands in for AppCap.

## Short answer

- **It works.** The extension keeps a connection to AppCap open and waits. When a capture is taken, AppCap asks, and the page's data comes back.
- **It read the right page or nothing** in all 29 checks, with several windows, tabs, profiles and browsers.
- **AppCap has to take the screenshot first.** Chrome shows a warning bar about 0.03 s after AppCap asks, and the bar stays for 5 seconds.
- **It took 0.1 to 0.7 s in most tests** and about 3 s in the two heaviest web apps. The page never stood still for longer than 0.34 s at a time. Very long pages are slower: one with 40,000 table rows took 8 s.
- **Typed passwords stay out** of the app's own data. None got through in 55 checks. Passwords that are not in a password box at that moment can still be in it.
- **It cannot ask for less permission.** Chrome shows its strongest warning at installation.
- **It is for Chromium browsers only.** Firefox and Safari do not offer what it needs.

## The connection

Only an extension can open a connection to a program on the same computer, and the browser then starts that program itself ([native messaging](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging)). So AppCap cannot call the extension. It works the other way round:

1. When the browser starts, the extension connects. Chrome starts AppCap's own program a second time, as a small **relay**. The open connection also keeps the extension awake ([service worker lifetime](https://developer.chrome.com/docs/extensions/develop/concepts/service-workers/lifecycle)).
2. The relay waits on a private socket, in a folder that only this user can open. The socket is named after the browser's process.
3. When a capture is taken, AppCap knows which process owns the target window and asks the relay of that process. If there is no relay, the extension is not installed in that browser or not connected yet.
4. AppCap and the relay check each other. Each must be the same program, and the relay must have been started by the browser that owns the target window.
5. The extension finds the page, reads it, lets go of it and sends the data back.

AppCap does not have to be running when the browser starts, no second program has to be installed, and nothing goes over a network.

| What was tested | Result |
| --- | --- |
| Left alone for 5.5 minutes, then a capture | Works, 155 ms, same connection |
| The relay dies | The extension opens a new one in 0.4 to 0.6 s |
| AppCap is updated while the browser runs | Refused until the old relay has gone, works again after 0.5 to 0.7 s |
| AppCap is installed while the browser runs | Connects at the next change of tab or window |
| Two captures at the same moment | Both answered |
| AppCap stops waiting | The page runs on, and the next capture works |
| The browser is killed during a capture | AppCap knows within 22 ms, and no relay is left behind |
| Another program asks, poses as the relay, or is a changed copy of AppCap | Refused |
| Another extension tries to use the relay | Refused by Chrome |

While waiting, the relay used 6 MB of memory and the extension about 40 MB.

## The right page

The extension answers only if its last used window has the focus **at that moment**. It then takes that window's active tab. AppCap can also pass on the target window's position and title, and the extension refuses if they do not match. It compares the page before and after the read, and throws the data away if the page was left in between.

- **Tested with real windows:** two windows, one exactly on top of the other, a small pop-up window, tab changes in front and behind, and two profiles.
- **Two browsers at once:** both claimed to have the focus, and the process decided correctly.
- **Private windows:** nothing was read until the user allowed the extension there, with Chrome's own switch. After that they were read like any other. AppCap captures private windows like any other ([decided earlier](https://github.com/globalanomalyindex/AppCap/issues/8)), so this switch only decides whether the app's own data comes along.
- **Pages no extension may read:** Chrome's own pages, the Chrome Web Store and "view source" are refused within about 30 ms. A PDF gives no data.

## What the user sees

Chrome shows a bar that says `"<extension name>" started debugging this browser`.

| Moment | After AppCap asks |
| --- | --- |
| The bar starts to slide in | 0.03 to 0.08 s |
| It is fully there | about 0.16 s |
| It starts to go | about 5.15 s |
| It is gone | about 5.3 s |

- **It appears in every window of that browser**, and makes each page 56 or 57 pixels shorter.
- **The page notices.** Its own code for a changed window size ran 6 to 8 times as the bar came in, and again as it left. Nothing else in the page ran because of the read: a test page that counts every side effect stayed at zero.
- **A second capture within about 5 s shows the bar in its screenshot.** With two captures 2 s apart, the bar stayed until 5.3 s after the second.
- **It cannot be shortened.** The 5 seconds are fixed in [Chromium's source](https://github.com/chromium/chromium/blob/main/chrome/browser/extensions/api/debugger/extension_dev_tools_infobar_delegate.cc). There is no bar only if a company policy installed the extension, or if the browser was started with a special switch ([source](https://chromium.googlesource.com/chromium/src/+/main/chrome/browser/extensions/api/debugger/debugger_api.cc)).

## Secure fields

A page can keep what is typed into a password box in its own data, as ordinary text. On a made-up sign-in page that does this, the typed password was in the result. The maintainer decided on 2026-12-22 that it has to stay out, and the prototype now does that.

**The rule:** whatever is in a secure field when the capture is taken is left out of the app's own data, wherever it occurs there. `(secure field, value not captured)` stands in its place, as in window text. A secure field is what the page itself declares as one, an input of type `password`. Nothing is guessed ([ADR 0002](https://github.com/globalanomalyindex/AppCap/blob/main/docs/adr/0002-hold-back-only-what-is-declared.md)).

### How it works

1. **Before anything else, the browser lists the page's password boxes.** The browser itself does the search, not the page. It also finds boxes that are hidden, sealed inside a component or in a frame of the same website. Their values are read under the same guard against side effects as everything else.
2. **Inside the page, their values are compared with everything that is about to leave it:** values, field names, keys and type names. A value is found on its own, inside a longer text, inside JSON, in a link, in a form body and in base64. It is also found when up to three letters are missing at its end, as in a copy that was saved while somebody was typing.
3. **At the end, the boxes are checked again.** If one has changed in the meantime, the app's own data is left out of this capture, with the reason.

The app's own data is also left out if a filled-in box is in a frame, or if the page interferes with a box. The rest of the capture does not depend on it.

**Who sees the value:** AppCap never gets it. The comparison runs in the page and does not hand it to the extension either. There is one exception: if an app uses the password as the name of a type or of a field, the extension's search comes across it. AppCap does not get it then either.

### What was tried

Where it made sense, a case was run twice, first without the protection, to prove that the password could be read.

| Tried | Checks | Result |
| --- | --- | --- |
| 26 ways to hold the password, such as in JSON, links and base64, as a name or key, as a list of letters, and around the point where long texts are cut off | 28 | None got through |
| Different boxes and values: hidden, in a closed dialog, sealed, in a frame, made by a script, PINs, two letters, words from the replacement text itself | 11 | None got through |
| Changes during the read: typing, emptying, removing, "show password", a new box | 7 | None got through. After typing, emptying or a new filled-in box, the app's data was left out |
| Forms built with React and Vue, typed letter by letter | 2 | None got through |
| Excalidraw with the password in a text box, and a filled-in box in geojson.io, Scratch and Online Gantt | 4 | None got through. Excalidraw's other texts were all there |
| Everything else in the data | 3 | 3,000 records without the password stayed identical |

### What still gets through

- **"Show password" is on.** The box is then an ordinary text field ([ADR 0002](https://github.com/globalanomalyindex/AppCap/blob/main/docs/adr/0002-hold-back-only-what-is-declared.md)).
- **The box is gone or empty, but the app still has the password.** This happened on a made-up page that keeps its form fields as a list. It did not happen in three more typical two-step sign-ups, built with React and Vue, because the reader takes lists of records and not the rest of an app's state.
- **The password was never in a box.** On a made-up page of saved logins that shows only dots, the real password was in the data.
- **The app keeps it in another form,** such as a hash, in other capitals, or as one record for each letter. Facts about it, such as its length, are not removed either.
- **Very short pieces:** one or two letters, or a value of up to three characters inside a longer text.

If the password is an ordinary word that also occurs elsewhere in the data, it is replaced there too, and the gap can give it away.

### What it costs

Checking the boxes twice took 6 to 36 ms. With a filled-in box, a capture took 50 to 70 ms longer on made-up pages and no measurably different time in geojson.io, Scratch and Online Gantt. A page that shows the word `"password"` 3,000 times took about 1 s longer.

## Speed

The page stands still while the reader works in it. The prototype therefore builds the result in short steps, 30 to 60 ms each in the big apps, and lets the page run in between. It stops building after 1.5 s and marks what is incomplete. The longest standstills very likely come from the search before that, which still runs in larger pieces.

Made-up documents, middle of several runs:

| Records in the document | Records asked for | AppCap waits | Longest standstill | Data |
| --- | --- | --- | --- | --- |
| 12 | 800 | 0.12 s | 0.05 s | under 0.01 MB |
| 1,000 | 800 | 0.15 s | 0.05 s | 0.13 MB |
| 10,000 | 800 | 0.17 s | 0.05 s | 0.13 MB |
| 10,000 | 20,000 | 0.53 s | 0.05 s | 1.66 MB |
| 100,000 | 800 | 0.32 s | 0.11 s | 0.13 MB |
| 100,000 | 20,000 | 1.04 s | 0.11 s | 3.36 MB |

Public web apps, one run each on the final code:

| Web app | AppCap waits | Longest standstill | Was the expected data there? |
| --- | --- | --- | --- |
| Excalidraw, empty | 0.3 s | 0.07 s | Nothing to check |
| Online Gantt, empty | 0.7 s | 0.13 s | Nothing to check |
| geojson.io, a point and an area | 3.0 s | 0.26 s | Positions and shapes, see below. Never the names |
| Scratch, its starting project | 2.7 s | 0.34 s | Yes, all four names |

- **Before the short steps** the page stood still for up to 5.1 s in geojson.io and 9.2 s in Scratch.
- **The time limit leaves things out.** In the two big apps the reader could not finish its largest lists. Without the limit it took 10 to 13 s, at up to 800 records for each of the five places the reader picks.
- **geojson.io depends on how the tab was loaded.** If the tab was in front while it loaded, the shapes were there. If it loaded in the background, they were missing, with the earlier reader too. The list that holds them was then not among those five places. The reason is not known.
- **Very long pages are slow, even with little data.** A page with 40,000 table rows took 8.3 s and stood still for up to 1.7 s. Nearly all of that is the browser's list of the words on the page, which the reader needs to recognise the right data. On its own, that list took 0.1 s for 1,000 rows, 1.2 s for 10,000 and 12.7 s for 40,000. AppCap reads the window text anyway, so it could send those words along instead. That is not tested.
- **The connection itself is fast:** 10 MB took 14 ms.

### Why big apps are slow

The browser's guard against side effects checks every function call. One checked call took 1 to 2 µs in an empty page, and about 30 to 60 µs in geojson.io and Scratch. The real reader should therefore make few calls. Three things helped, without losing any text in six comparisons with the earlier reader:

- Surroundings that many records share are written once, and later records refer to them.
- Long lists take turns, so that they do not keep short ones out.
- Notes that are carried from one step to the next are kept in sets and arrays. Copying a `Map` of 285 entries took 21 ms under the guard, so an earlier version spent whole steps on copying and stopped making progress.

## Permission

Chrome shows three warnings at installation: "Access the page debugger backend", "Read and change all your data on all websites" and "Communicate with cooperating native applications".

- **It cannot be asked for later.** `debugger` is one of the permissions that can never be optional ([documentation](https://developer.chrome.com/docs/extensions/reference/api/permissions)). Asking for it at first use failed in the test.
- **The other way is not milder.** An extension that runs scripts in every page instead gets the same "all websites" warning, and it cannot reach data that a page keeps to itself.

## Other browsers

The extension worked in Chromium 134, Chrome for Testing 148 and 159, and Chrome 159. The rest of this section comes from documentation and source code, and **was not tested**.

| Browser | Has what the extension needs? | Source |
| --- | --- | --- |
| Edge | Yes | [Microsoft](https://learn.microsoft.com/en-us/microsoft-edge/extensions/developer-guide/api-support) |
| Opera | Yes | [Opera](https://help.opera.com/en/extensions/apis/) |
| Vivaldi | It is in an older copy of the source | [Mirror](https://github.com/ric2b/Vivaldi-browser/blob/master/chromium/chrome/common/extensions/api/_permission_features.json) |
| Brave | Probably. Brave does not list it among the features it removes | [Brave](https://github.com/brave/brave-browser/wiki/Deviations-from-Chromium-(features-we-disable-or-remove)) |
| Firefox | No | [Mozilla](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/Chrome_incompatibilities) |
| Safari | No | [WebKit](https://github.com/WebKit/WebKit/blob/main/Source/WebKit/WebProcess/Extensions/Interfaces/WebExtensionAPINamespace.idl) |

- **Firefox and Safari** let an extension run code inside the page. Such code reaches only what the page has made public, and the page can notice it and interfere ([Mozilla](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/API/scripting/ExecutionWorld)). That would be a second, weaker reader.
- **Each browser looks for AppCap in its own place.** Edge has its own folder on macOS and Linux and its own registry key on Windows ([Microsoft](https://learn.microsoft.com/en-us/microsoft-edge/extensions/developer-guide/native-messaging)). Brave uses Chrome's folder on macOS ([source](https://github.com/brave/brave-core/blob/master/app/brave_main_delegate.cc)), and Opera documents Chrome's places ([Opera](https://help.opera.com/en/extensions/message-passing/)).
- **Linux packages:** no working support was found for Chromium, Chrome or Brave installed as a Snap or Flatpak ([open Brave issue](https://github.com/brave/brave-browser/issues/17537), [Ubuntu bug](https://bugs.launchpad.net/ubuntu/+source/chromium-browser/+bug/1741074)).
- **Stores:** Chrome's rules name the debugger as an allowed interface ([policies](https://developer.chrome.com/docs/webstore/program-policies/policies)). Each permission needs a written reason ([privacy tab](https://developer.chrome.com/docs/webstore/cws-dashboard-privacy)), and powerful ones make the review take longer ([review](https://developer.chrome.com/docs/webstore/review-process)).

## Recommendations for AppCap

1. Take the screenshot, and only then ask the extension.
2. Use AppCap's own program as the relay, and check the other side on every connection.
3. Build in short steps with a time limit, and say in the capture what is incomplete.
4. Leave out the values of secure fields as described above: look before the search, compare inside the page, and look again at the end.
5. Send the words of the window text along with the request, so that the browser does not have to list them.
6. On macOS, expect trouble when AppCap is installed on an external drive. In the first test run the program was on one, macOS showed a prompt, and the relay did not start. From the internal disk no prompt appeared. The prompt's text was not seen, so the cause is a guess.

## Not tested

- Edge, Brave, Opera and Vivaldi, and any browser on Windows or Linux.
- An extension installed from a store, and a profile that people really use, with other extensions in it.
- Full-screen windows, several displays, and two pages side by side in one window.
- Large documents in real web apps. The two big apps held very small ones.
- Password boxes in frames from another website, and passwords filled in by the browser or a password manager.

One check failed once and never again. In one of 16 runs, the first capture in a newly started browser did not return the expected page. The run did not record what came back instead. Afterwards, 24 first captures and 288 captures right after a change of tab all returned the right page.

## Corrections

The first version of this page, from earlier on the same day, was wrong or silent on three points:

- **Vue:** the prototype returned nothing at all for a small form built with Vue. The browser refused to read one record, and the step that should have skipped it was refused as well. This is fixed.
- **Very long pages:** they had not been tested. See [Speed](#speed).
- **geojson.io:** the table said that the expected data was there. The names of the places never were.
