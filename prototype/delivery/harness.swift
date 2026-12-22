// PROTOTYPE: throwaway code for issue #10. Not AppCap code.
//
// Question: which delivery path puts a capture (screenshot, window text, app
// context) into Claude Code and Codex CLI on macOS, unsent, and feels instant?
//
// Candidates from the ticket
//   a  screenshot on the clipboard + Ctrl+V, swap, full text + Cmd+V
//   b  screenshot file path + Cmd+V, swap, full text + Cmd+V
//   c  one Cmd+V of one line that names both files
// Side questions
//   d  one Cmd+V of "image path, blank line, full text"
//   e  image AND text on the clipboard, one Ctrl+V
// Added while exploring
//   f  screenshot file path + Cmd+V, swap, one line naming the window text file
//   g  one clipboard with image AND full text: Ctrl+V then Cmd+V, no swap
//   h  one clipboard with image AND that one line: Ctrl+V then Cmd+V, no swap
//   i  both files on the clipboard as file URLs, one Cmd+V
//   j  both files on the clipboard as file URLs, one Ctrl+V
//   k  screenshot + Ctrl+V, swap, full text + Ctrl+V (the agent reads both itself)
//   l  one Cmd+V of one line that @-mentions both files
//   m  screenshot on the clipboard, one Cmd+V
//   n  image path, then that one line, each as a hand-made paste in key events
//   o  image path, then the full text, each as a hand-made paste in key events
//   t  that one line typed as key events, no clipboard (see also "typed")
//
// It posts only Ctrl+V, Cmd+V and Ctrl+C, never Return, and only into Terminal
// windows it opened itself.

import ApplicationServices
import Carbon.HIToolbox
import Cocoa
import CryptoKit

@_silgen_name("_AXUIElementGetWindow")
func _AXUIElementGetWindow(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError

// MARK: - Paths and logging

let runDir = URL(fileURLWithPath: CommandLine.arguments[1])
let cmdFile = runDir.appendingPathComponent("cmd")
let logFile = runDir.appendingPathComponent("results.log")
let stateFile = runDir.appendingPathComponent("windows.json")
let tmp = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("appcap-proto")
let captureDir = tmp.appendingPathComponent("capture")
let spacedDir = tmp.appendingPathComponent("capture with spaces")
let pngFile = captureDir.appendingPathComponent("screenshot.png")
let textFile = captureDir.appendingPathComponent("window-text.txt")

var quiet = false
var lastResult: (ok: Bool, ms: Double, saveMs: Double, note: String) = (false, 0, 0, "")

func log(_ s: String) {
    if quiet { return }
    let line = s + "\n"
    if !FileManager.default.fileExists(atPath: logFile.path) {
        FileManager.default.createFile(atPath: logFile.path, contents: nil)
    }
    if let h = try? FileHandle(forWritingTo: logFile) {
        h.seekToEndOfFile()
        h.write(line.data(using: .utf8)!)
        h.closeFile()
    }
}

func nowMs() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000 }
func sleepMs(_ ms: Int) { if ms > 0 { usleep(useconds_t(ms) * 1000) } }

// MARK: - The made-up capture

let appContext = """
    App: Safari (com.apple.Safari)
    Window title: Build 4182 failed — Acme CI
    URL: https://ci.example.test/acme/mobile/builds/4182
    """

var logLines = 320
func makeWindowText() -> String {
    var lines: [String] = ["Acme CI  |  acme/mobile  |  Build 4182  |  FAILED", "Branch: release/2.9   Commit: 9f2c1ab   Runner: mac-07", ""]
    let steps = ["resolve", "fetch", "compile", "link", "test", "package", "sign", "upload"]
    for i in 1...logLines {
        let step = steps[(i / 41) % steps.count]
        var line = String(format: "[%03d] %02d:%02d.%03d  %@  module-%02d  ok", i, 4 + i / 90, i % 60, (i * 37) % 1000, step, i % 23)
        if i == 212 { line = "[212] 06:32.844  sign  NOTE root cause: clock on runner mac-07 is 9 minutes behind the signing server" }
        if i == 297 { line = "[297] 07:17.102  sign  ERROR E-4417 signing key rejected: token not yet valid" }
        lines.append(line)
    }
    lines.append("")
    lines.append("Last line of the page: retry budget left = 2")
    return lines.joined(separator: "\n")
}

func makeScreenshot() -> Data {
    let w = 1440, h = 900
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    func box(_ r: NSRect, _ c: NSColor) { c.setFill(); r.fill() }
    func text(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ c: NSColor = .black, mono: Bool = false) {
        let f = mono ? NSFont.monospacedSystemFont(ofSize: size, weight: .regular) : NSFont.systemFont(ofSize: size, weight: .medium)
        (s as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [.font: f, .foregroundColor: c])
    }
    box(NSRect(x: 0, y: 0, width: w, height: h), NSColor(white: 0.97, alpha: 1))
    box(NSRect(x: 0, y: 840, width: w, height: 60), NSColor(white: 0.88, alpha: 1))
    text("Build 4182 failed — Acme CI        ci.example.test/acme/mobile/builds/4182", 90, 858, 20)
    for (i, c) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() { c.setFill(); NSBezierPath(ovalIn: NSRect(x: 18 + i * 22, y: 862, width: 14, height: 14)).fill() }
    text("acme/mobile  ›  Build 4182", 40, 780, 34)
    box(NSRect(x: 40, y: 690, width: 1360, height: 64), NSColor.systemRed)
    text("E-4417: signing key rejected — step “sign” failed on runner mac-07", 60, 708, 24, .white)
    box(NSRect(x: 40, y: 60, width: 1360, height: 600), NSColor(white: 0.12, alpha: 1))
    for i in 0..<22 {
        text(String(format: "[%03d]  sign  module-%02d  ok", 276 + i, (276 + i) % 23), 60, CGFloat(620 - i * 26), 17, NSColor(white: 0.85, alpha: 1), mono: true)
    }
    box(NSRect(x: 1180, y: 772, width: 220, height: 52), NSColor.systemBlue)
    text("Retry build", 1232, 786, 20, .white)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

var pngData = Data()
var windowText = ""

func writeCapture() {
    for dir in [captureDir, spacedDir] { try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }
    pngData = makeScreenshot()
    windowText = makeWindowText()
    try! pngData.write(to: pngFile)
    try! pngData.write(to: spacedDir.appendingPathComponent("screenshot.png"))
    try! fullText("sample", screenshotNote: "screenshot.png in this folder").write(to: textFile, atomically: true, encoding: .utf8)
}

func fullText(_ id: String, screenshotNote: String) -> String {
    "[AppCap capture \(id)]\n\(appContext)\nScreenshot: \(screenshotNote)\nWindow text, including off-screen text:\n---\n\(windowText)\n---\n[end of capture \(id)]\n"
}

// One line, nothing in it taken from the captured window, never starting with
// "!" or "/" (see issue #24). App context is at the top of the text file.
func shortText(_ id: String) -> String {
    "AppCap capture \(id): the screenshot is attached, the window text and app context are in \(textFile.path) "
}
func bothFilesText(_ id: String) -> String {
    "AppCap capture \(id): the screenshot is \(pngFile.path) and the window text and app context are in \(textFile.path) "
}
func mentionText(_ id: String) -> String {
    "AppCap capture \(id): @\(pngFile.path) @\(textFile.path) "
}

// MARK: - Clipboard

let pb = NSPasteboard.general
typealias Snapshot = [[(NSPasteboard.PasteboardType, Data)]]

func snapshot() -> Snapshot {
    (pb.pasteboardItems ?? []).map { item in item.types.compactMap { t in item.data(forType: t).map { (t, $0) } } }
}

func restore(_ s: Snapshot) {
    pb.clearContents()
    let items = s.map { pairs -> NSPasteboardItem in
        let it = NSPasteboardItem()
        for (t, d) in pairs { it.setData(d, forType: t) }
        return it
    }
    if !items.isEmpty { pb.writeObjects(items) }
}

// Sizes and types only. The user's clipboard contents are never logged.
func describe(_ s: Snapshot) -> String {
    if s.isEmpty { return "empty" }
    return "\(s.count) item(s), \(s.reduce(0) { $0 + $1.count }) type(s), \(s.reduce(0) { $0 + $1.reduce(0) { $0 + $1.1.count } }) bytes"
}

func same(_ a: Snapshot, _ b: Snapshot) -> Bool {
    guard a.count == b.count else { return false }
    for (x, y) in zip(a, b) {
        for (t, d) in x where y.first(where: { $0.0 == t })?.1 != d { return false }
    }
    return true
}

func setClipboardImage() { pb.clearContents(); pb.setData(pngData, forType: .png) }
func setClipboardText(_ s: String) { pb.clearContents(); pb.setString(s, forType: .string) }
func setClipboardBoth(_ s: String) {
    pb.clearContents()
    let it = NSPasteboardItem()
    it.setData(pngData, forType: .png)
    it.setString(s, forType: .string)
    pb.writeObjects([it])
}

func setClipboardFiles() {
    pb.clearContents()
    pb.writeObjects([pngFile as NSURL, textFile as NSURL])
}

// MARK: - Terminal windows through the Accessibility API

let terminalID = "com.apple.Terminal"
var agentWindows: [String: CGWindowID] = [:]
var lastAgent: String? = nil

func terminalApp() -> NSRunningApplication? { NSRunningApplication.runningApplications(withBundleIdentifier: terminalID).first }
func appElement(_ pid: pid_t) -> AXUIElement {
    let e = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(e, 1.0)
    return e
}
func attr(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
    var v: CFTypeRef?
    return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
}
func windowID(_ e: AXUIElement) -> CGWindowID { var id: CGWindowID = 0; _ = _AXUIElementGetWindow(e, &id); return id }
func windows() -> [AXUIElement] {
    guard let t = terminalApp() else { return [] }
    return attr(appElement(t.processIdentifier), kAXWindowsAttribute) as? [AXUIElement] ?? []
}
func window(for agent: String) -> AXUIElement? {
    guard let id = agentWindows[agent] else { return nil }
    return windows().first { windowID($0) == id }
}
func textArea(_ e: AXUIElement, depth: Int = 0) -> AXUIElement? {
    if (attr(e, kAXRoleAttribute) as? String) == kAXTextAreaRole { return e }
    if depth > 6 { return nil }
    for c in (attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] {
        if let f = textArea(c, depth: depth + 1) { return f }
    }
    return nil
}

func screenText(_ area: AXUIElement) -> String {
    var s = (attr(area, kAXValueAttribute) as? String) ?? ""
    while let last = s.last, last.isWhitespace || last == "\u{0}" { s.removeLast() }
    return s
}
func tail(_ s: String, _ n: Int) -> String { s.split(separator: "\n", omittingEmptySubsequences: false).suffix(n).joined(separator: "\n") }

func terminalIsFront() -> Bool {
    guard let t = terminalApp() else { return false }
    return (attr(appElement(t.processIdentifier), kAXFrontmostAttribute) as? Bool) ?? false
}
func focusedWindowID() -> CGWindowID? {
    guard let t = terminalApp(), let w = attr(appElement(t.processIdentifier), kAXFocusedWindowAttribute) else { return nil }
    return windowID(w as! AXUIElement)
}
func isTargetFocused(_ agent: String) -> Bool { terminalIsFront() && focusedWindowID() == agentWindows[agent] }

func waitFor(_ timeoutMs: Double, _ cond: () -> Bool) -> Bool {
    let end = nowMs() + timeoutMs
    repeat {
        if cond() { return true }
        sleepMs(10)
    } while nowMs() < end
    return false
}

func bringToFront(_ agent: String) -> String? {
    guard let w = window(for: agent), let t = terminalApp() else { return nil }
    if isTargetFocused(agent) { return "already focused" }
    AXUIElementPerformAction(w, kAXRaiseAction as CFString)
    AXUIElementSetAttributeValue(w, kAXMainAttribute as CFString, kCFBooleanTrue)
    t.activate()
    if waitFor(250, { isTargetFocused(agent) }) { return "NSRunningApplication.activate" }
    AXUIElementSetAttributeValue(appElement(t.processIdentifier), kAXFrontmostAttribute as CFString, kCFBooleanTrue)
    AXUIElementPerformAction(w, kAXRaiseAction as CFString)
    if waitFor(1000, { isTargetFocused(agent) }) { return "AXFrontmost after activate was not enough" }
    return nil
}

// MARK: - Keystrokes

var postToPid = true

struct Abort: Error { let why: String }

func key(_ code: Int, _ flags: CGEventFlags, _ agent: String) throws {
    guard isTargetFocused(agent) else { throw Abort(why: "the \(agent) test window lost focus; no key posted") }
    guard let t = terminalApp() else { throw Abort(why: "Terminal is gone") }
    let src = CGEventSource(stateID: .privateState)
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(code), keyDown: down)!
        e.flags = flags
        if postToPid { e.postToPid(t.processIdentifier) } else { e.post(tap: .cghidEventTap) }
    }
}
func ctrlV(_ a: String) throws { try key(kVK_ANSI_V, .maskControl, a) }
func cmdV(_ a: String) throws { try key(kVK_ANSI_V, .maskCommand, a) }

var pasteViaMenu = false
var pasteItem: AXUIElement? = nil

// Edit > Paste, found by its Cmd+V shortcut so it works in any language.
func menuPaste(_ agent: String) throws {
    guard isTargetFocused(agent), let t = terminalApp() else { throw Abort(why: "the \(agent) test window lost focus; menu not pressed") }
    if pasteItem == nil, let bar = attr(appElement(t.processIdentifier), kAXMenuBarAttribute) {
        search: for menu in (attr(bar as! AXUIElement, kAXChildrenAttribute) as? [AXUIElement]) ?? [] {
            for sub in (attr(menu, kAXChildrenAttribute) as? [AXUIElement]) ?? [] {
                for item in (attr(sub, kAXChildrenAttribute) as? [AXUIElement]) ?? [] {
                    if (attr(item, kAXMenuItemCmdCharAttribute) as? String) == "V", (attr(item, kAXMenuItemCmdModifiersAttribute) as? Int) == 0 { pasteItem = item; break search }
                }
            }
        }
    }
    guard let item = pasteItem else { throw Abort(why: "no Paste menu item found") }
    let r = AXUIElementPerformAction(item, kAXPressAction as CFString)
    if r != .success { throw Abort(why: "Paste menu press failed: \(r.rawValue)") }
}
func paste(_ agent: String) throws { if pasteViaMenu { try menuPaste(agent) } else { try cmdV(agent) } }

// Text as key events, without the clipboard. Terminal writes each event to the
// program at once. Above about 1 KB waiting, it falls back to its slow pacing,
// so events stay small. Never splits a character across two events.
func typeText(_ s: String, chunk: Int, _ agent: String) throws {
    guard let t = terminalApp() else { throw Abort(why: "Terminal is gone") }
    let src = CGEventSource(stateID: .privateState)
    func send(_ part: [UniChar]) throws {
        guard isTargetFocused(agent) else { throw Abort(why: "the \(agent) test window lost focus while typing") }
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: down)!
            e.flags = []
            e.keyboardSetUnicodeString(stringLength: part.count, unicodeString: part)
            e.postToPid(t.processIdentifier)
        }
    }
    var part: [UniChar] = []
    for c in s {
        let u = Array(String(c).utf16)
        if !part.isEmpty, part.count + u.count > chunk { try send(part); part = [] }
        part += u
    }
    if !part.isEmpty { try send(part) }
}

// A paste made by hand: the same bytes Terminal sends for Cmd+V in a program
// that has bracketed paste on. The end marker travels alone so it is not split.
func typePaste(_ s: String, _ agent: String) throws {
    let clean = String(s.unicodeScalars.filter { $0 == "\n" || $0 == "\t" || !CharacterSet.controlCharacters.contains($0) })
    try typeText("\u{1b}[200~" + clean.replacingOccurrences(of: "\n", with: "\r"), chunk: 250, agent)
    try typeText("\u{1b}[201~", chunk: 250, agent)
}

func waitModifiersReleased() {
    let mods: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
    _ = waitFor(3000) { CGEventSource.flagsState(.combinedSessionState).intersection(mods).isEmpty }
}

// MARK: - What the agent shows

struct Marks { var images = 0, imageMax = 0, pastes = 0, pasteMax = 0 }

func count(_ s: String, _ pattern: String) -> (Int, Int) {
    let re = try! NSRegularExpression(pattern: pattern)
    let ns = s as NSString
    let m = re.matches(in: s, range: NSRange(location: 0, length: ns.length))
    let nums = m.compactMap { $0.numberOfRanges > 1 ? Int(ns.substring(with: $0.range(at: 1))) : nil }
    return (m.count, nums.max() ?? 0)
}
func marks(_ s: String) -> Marks {
    let i = count(s, "\\[Image #(\\d+)\\]")
    let p = count(s, "\\[Pasted text #(\\d+)")
    let c = count(s, "\\[Pasted Content (\\d+) chars\\]")
    return Marks(images: i.0, imageMax: i.1, pastes: p.0 + c.0, pasteMax: max(p.1, c.1))
}
func newImage(_ a: Marks, _ b: Marks) -> Bool { b.images > a.images || b.imageMax > a.imageMax }
func newPaste(_ a: Marks, _ b: Marks) -> Bool { b.pastes > a.pastes || b.pasteMax > a.pasteMax }

// MARK: - Delivery

final class Run {
    let t0 = nowMs()
    func step(_ s: String) { log(String(format: "  +%5.0f ms  ", nowMs() - t0) + s) }
}

func ready(_ agent: String) throws -> AXUIElement {
    guard AXIsProcessTrusted() else { throw Abort(why: "no Accessibility permission yet") }
    guard let w = window(for: agent) else { throw Abort(why: "no \(agent) test window; run: open \(agent)") }
    guard let area = textArea(w) else { throw Abort(why: "no text area in the \(agent) window") }
    let end = tail(screenText(area), 30)
    let notReady = ["Do you trust", "Yes, I trust", "trust this folder", "Choose the text style", "Select login method", "Paste code here", "Sign in with", "Enter to confirm", "Press enter to continue", "enter confirm", "Hooks need review"]
    if notReady.contains(where: end.contains) { throw Abort(why: "\(agent) is still in setup or asking to trust the folder; finish that first") }
    return area
}

func deliver(_ cand: String, _ agent: String, spaces: String? = nil, trigger: String) {
    let id = String(format: "%06x", Int.random(in: 0..<0xffffff))
    log("\n=== candidate \(cand)\(spaces.map { " path-with-spaces=\($0)" } ?? "") → \(agent)  [capture \(id), \(trigger)]")
    var saved: Snapshot? = nil
    var ok = false
    do {
        let run = Run()
        waitModifiersReleased()
        run.step("hotkey modifiers released")
        let area = try ready(agent)
        let s0 = nowMs()
        saved = snapshot()
        lastResult.saveMs = nowMs() - s0
        run.step("user clipboard saved (\(describe(saved!)))")
        guard let how = bringToFront(agent) else { throw Abort(why: "could not bring the \(agent) window to the front") }
        run.step("agent focused (\(how))")
        let before = marks(screenText(area))
        let first = nowMs()
        func seen(_ what: String, _ cond: (String) -> Bool) throws {
            var reads = 0
            let start = nowMs()
            let found = waitFor(20000) { reads += 1; return cond(screenText(area)) }
            if !found { throw Abort(why: "timed out waiting for \(what)") }
            run.step(String(format: "%@ visible (%.0f ms after the keystroke, %d reads)", what, nowMs() - start, reads))
        }
        let textShown: (String) -> Bool = { s in newPaste(before, marks(s)) || tail(s, 60).contains(id) }

        let imageShown: (String) -> Bool = { newImage(before, marks($0)) }
        let via = pasteViaMenu ? "Edit > Paste pressed" : "Cmd+V posted"
        // The clipboard may be swapped once the agent shows the first part.
        func then(_ text: String, _ label: String) throws {
            setClipboardText(text)
            try paste(agent)
            run.step("\(label) on clipboard, \(via)")
            try seen(label, textShown)
        }
        switch cand {
        case "a":
            setClipboardImage()
            try ctrlV(agent)
            run.step("screenshot on clipboard, Ctrl+V posted")
            try seen("image marker", imageShown)
            try then(fullText(id, screenshotNote: "attached as an image"), "full text")
        case "b", "f":
            var p = "'\(pngFile.path)'"
            let sp = spacedDir.appendingPathComponent("screenshot.png").path
            if spaces == "raw" { p = sp }
            if spaces == "escaped" { p = sp.replacingOccurrences(of: " ", with: "\\ ") }
            if spaces == "quoted" { p = "'\(sp)'" }
            setClipboardText(p)
            try paste(agent)
            run.step("image path on clipboard, \(via)")
            try seen("image marker", imageShown)
            if cand == "b" { try then(fullText(id, screenshotNote: "attached as an image"), "full text") } else { try then(shortText(id), "short text") }
        case "c":
            try then(bothFilesText(id), "one-line text")
        case "d":
            try then(pngFile.path + "\n\n" + fullText(id, screenshotNote: "path above"), "path + full text")
            sleepMs(1000)
        case "e":
            setClipboardBoth("BOTH-TEXT \(id)")
            try ctrlV(agent)
            run.step("image AND text on clipboard, one Ctrl+V posted")
            sleepMs(2000)
        case "g", "h":
            setClipboardBoth(cand == "g" ? fullText(id, screenshotNote: "attached as an image") : shortText(id))
            try ctrlV(agent)
            try paste(agent)
            run.step("image AND text on clipboard, Ctrl+V then \(via), no swap")
            try seen("image marker", imageShown)
            try seen("text", textShown)
        case "i":
            setClipboardFiles()
            try paste(agent)
            run.step("both files on clipboard, one \(via)")
            sleepMs(2000)
        case "j":
            setClipboardFiles()
            try ctrlV(agent)
            run.step("both files on clipboard, one Ctrl+V posted")
            sleepMs(2000)
        case "k":
            setClipboardImage()
            try ctrlV(agent)
            run.step("screenshot on clipboard, Ctrl+V posted")
            try seen("image marker", imageShown)
            setClipboardText(fullText(id, screenshotNote: "attached as an image"))
            try ctrlV(agent)
            run.step("full text on clipboard, Ctrl+V posted")
            try seen("full text", textShown)
        case "l":
            try then(mentionText(id), "mentions")
            sleepMs(1000)
        case "m":
            setClipboardImage()
            try paste(agent)
            run.step("screenshot on clipboard, one \(via)")
            sleepMs(2000)
        case "n", "o":
            try typePaste("'\(pngFile.path)'", agent)
            try typePaste(cand == "n" ? shortText(id) : fullText(id, screenshotNote: "attached as an image"), agent)
            run.step("image path and \(cand == "n" ? "one line" : "full text") typed as two pastes, clipboard untouched")
            try seen("image marker", imageShown)
            try seen("text", textShown)
        case "t":
            // One line only: outside a paste a line break is Return and would send.
            try typeText(shortText(id), chunk: 20, agent)
            run.step("short text typed as key events")
            try seen("typed text", textShown)
        default:
            throw Abort(why: "unknown candidate \(cand)")
        }
        lastResult.ms = nowMs() - first
        restore(saved!)
        let identical = same(saved!, snapshot())
        saved = nil
        run.step("user clipboard restored (\(identical ? "identical" : "DIFFERS"))")
        sleepMs(400)  // only so the report shows the settled screen
        let s = screenText(area)
        let after = marks(s)
        log("  result: image marker \(newImage(before, after) ? "YES" : "no"), paste marker \(newPaste(before, after) ? "YES" : "no"), sent: \(tail(s, 15).contains("esc to interrupt") ? "SENT?!" : "no")")
        log("  screen tail:\n" + tail(s, 14).split(separator: "\n", omittingEmptySubsequences: false).map { "  | " + $0 }.joined(separator: "\n"))
        let sent = tail(s, 15).contains("esc to interrupt")
        lastResult.note = (newImage(before, after) ? "image+" : "NO IMAGE+") + (textShown(s) ? "text" : "NO TEXT") + (identical ? "" : ", CLIPBOARD DIFFERS") + (sent ? ", SENT" : "")
        ok = newImage(before, after) && textShown(s) && identical && !sent
    } catch let e as Abort {
        lastResult.note = "ABORTED: \(e.why)"
        log("  ABORTED: \(e.why)")
        if let area = window(for: agent).flatMap({ textArea($0) }) {
            log("  screen tail:\n" + tail(screenText(area), 14).split(separator: "\n", omittingEmptySubsequences: false).map { "  | " + $0 }.joined(separator: "\n"))
        }
    } catch {
        log("  ABORTED: \(error)")
    }
    if let s = saved { restore(s); log("  user clipboard restored after abort") }
    lastResult.ok = ok
    if !quiet { NSSound(named: lastResult.note.hasPrefix("ABORTED") ? "Basso" : "Glass")?.play() }
}

// The same delivery many times: does it ever fail, and how long does it take?
func repeatRuns(_ cand: String, _ agent: String, _ n: Int) {
    var times: [Double] = [], bad: [String] = []
    quiet = true
    for _ in 0..<n {
        deliver(cand, agent, trigger: "repeat")
        if lastResult.ok { times.append(lastResult.ms) } else { bad.append(lastResult.note) }
        clearInput(agent)
        if lastResult.note.hasPrefix("ABORTED") { break }
    }
    quiet = false
    times.sort()
    let t = times.isEmpty ? "-" : String(format: "median %.0f, slowest %.0f", times[times.count / 2], times.last!)
    log("repeat \(cand) \(agent): \(times.count)/\(n) complete, \(t) ms from first key to all visible\(bad.isEmpty ? "" : "; FAILED: \(bad)")")
}

// How early may the clipboard be replaced after a paste key?
func race(_ kind: String, _ agent: String, _ delay: Int) {
    let id = String(format: "%06x", Int.random(in: 0..<0xffffff))
    var saved: Snapshot? = nil
    do {
        let area = try ready(agent)
        saved = snapshot()
        guard bringToFront(agent) != nil else { throw Abort(why: "could not focus") }
        let before = marks(screenText(area))
        if kind == "image" {
            setClipboardImage()
            try ctrlV(agent)
            sleepMs(delay)
            setClipboardText("LATE-TEXT \(id)")
            sleepMs(1500)
            let s = screenText(area)
            log("race image→\(agent) delay \(delay) ms: image \(newImage(before, marks(s)) ? "arrived" : "LOST")\(tail(s, 20).contains("LATE-TEXT \(id)") ? ", replacement text pasted instead" : "")")
        } else {
            setClipboardText("DELIVERED \(id)")
            try cmdV(agent)
            sleepMs(delay)
            setClipboardText("USERCLIP \(id)")
            sleepMs(800)
            let t = tail(screenText(area), 20)
            log("race restore→\(agent) delay \(delay) ms: \(t.contains("DELIVERED \(id)") ? "right text" : t.contains("USERCLIP \(id)") ? "WRONG: user clipboard pasted" : "nothing seen")")
        }
    } catch let e as Abort {
        log("race \(kind) → \(agent) ABORTED: \(e.why)")
    } catch {
        log("race ABORTED: \(error)")
    }
    if let s = saved { restore(s) }
}

// How long does the agent take to show a paste of a given size?
func size(_ agent: String, _ lines: Int) {
    var saved: Snapshot? = nil
    do {
        let area = try ready(agent)
        saved = snapshot()
        guard bringToFront(agent) != nil else { throw Abort(why: "could not focus") }
        let text = (1...lines).map { String(format: "line %05d of the size probe, padded to a usual width", $0) }.joined(separator: "\n")
        let before = marks(screenText(area))
        setClipboardText(text)
        let start = nowMs()
        try cmdV(agent)
        let found = waitFor(15000) { newPaste(before, marks(screenText(area))) || (lines < 3 && tail(screenText(area), 8).contains("size probe")) }
        log(String(format: "size \(agent): %d lines, %d bytes: %@ after %.0f ms", lines, text.utf8.count, found ? "shown" : "NOT shown", nowMs() - start))
    } catch let e as Abort {
        log("size \(agent) ABORTED: \(e.why)")
    } catch {
        log("size ABORTED: \(error)")
    }
    if let s = saved { restore(s) }
}

// Raw reader only: a whole bracketed paste sent as key events. In an agent a
// lost marker would turn a line break into Return, so agents never get this.
func typed(_ lines: Int, _ chunk: Int) {
    guard window(for: "raw") != nil, bringToFront("raw") != nil else { log("typed: open the raw reader first"); return }
    let salt = Int.random(in: 1000...9999)
    let text = (1...lines).map { String(format: "line %05d of typed probe \(salt) — ünïcödé, padded to a usual width", $0) }.joined(separator: "\n")
    let start = nowMs()
    do { try typeText("\u{1b}[200~" + text.replacingOccurrences(of: "\n", with: "\r") + "\u{1b}[201~", chunk: chunk, "raw") } catch { log("typed ABORTED: \(error)"); return }
    let posted = nowMs() - start
    let area = window(for: "raw").flatMap { textArea($0) }
    let arrived = waitFor(15000) { area.map { tail(screenText($0), 6).contains(sha(text)) } ?? false }
    log(String(format: "typed raw: %6d bytes, %5d units per event: posted in %4.0f ms, %@ after %.0f ms", text.utf8.count, chunk, posted, arrived ? "intact" : "NOT INTACT", nowMs() - start))
}
func sha(_ s: String) -> String { Insecure.SHA1.hash(data: Data(s.utf8)).prefix(4).map { String(format: "%02x", $0) }.joined() }

// Can text be placed through the Accessibility API, without clipboard or keys?
func axProbe(_ agent: String) {
    guard let w = window(for: agent), let area = textArea(w) else { log("axprobe: no window"); return }
    var names: CFArray?
    AXUIElementCopyAttributeNames(area, &names)
    let settable = ((names as? [String]) ?? []).filter { var b = DarwinBoolean(false); return AXUIElementIsAttributeSettable(area, $0 as CFString, &b) == .success && b.boolValue }
    var actions: CFArray?
    AXUIElementCopyActionNames(area, &actions)
    let r = AXUIElementSetAttributeValue(area, kAXSelectedTextAttribute as CFString, "AX-INSERT" as CFString)
    sleepMs(300)
    log("axprobe \(agent): settable=\(settable) actions=\((actions as? [String]) ?? []) setSelectedText=\(r.rawValue) (0 is success) arrived=\(tail(screenText(area), 20).contains("AX-INSERT"))")
}

// Candidate b without waiting for the image marker between the two pastes.
func noWait(_ agent: String, _ delay: Int) {
    let id = String(format: "%06x", Int.random(in: 0..<0xffffff))
    var saved: Snapshot? = nil
    do {
        let area = try ready(agent)
        saved = snapshot()
        guard bringToFront(agent) != nil else { throw Abort(why: "could not focus") }
        let before = marks(screenText(area))
        setClipboardText("'\(pngFile.path)'")
        let start = nowMs()
        try cmdV(agent)
        sleepMs(delay)
        setClipboardText(fullText(id, screenshotNote: "attached as an image"))
        try cmdV(agent)
        _ = waitFor(6000) { newPaste(before, marks(screenText(area))) }
        let shownAt = nowMs() - start
        sleepMs(600)
        let s = screenText(area)
        log(String(format: "nowait \(agent): %d ms between pastes: image %@, text %@, after %.0f ms", delay, newImage(before, marks(s)) ? "YES" : "no", newPaste(before, marks(s)) ? "YES" : "no", shownAt))
        log("nowait input: " + (tail(s, 12).split(separator: "\n").first(where: { $0.hasPrefix("❯") || $0.hasPrefix("›") }).map(String.init) ?? "?"))
    } catch let e as Abort {
        log("nowait \(agent) ABORTED: \(e.why)")
    } catch {
        log("nowait ABORTED: \(error)")
    }
    if let s = saved { restore(s) }
}

// Ctrl+C once, and only when the input visibly holds something from us.
func clearInput(_ agent: String) {
    do {
        let area = try ready(agent)
        let end = tail(screenText(area), 12)
        guard ["[Image #", "[Pasted", "AppCap capture", "[end of capture", "BOTH-TEXT", "LATE-TEXT", "DELIVERED", "size probe", "AX-INSERT", "window-text.txt", "USERCLIP", "screenshot.png"].contains(where: end.contains) else {
            log("clear \(agent): input already looks empty"); return
        }
        guard bringToFront(agent) != nil else { throw Abort(why: "could not focus") }
        try key(kVK_ANSI_C, .maskControl, agent)
        sleepMs(350)
        log("clear \(agent): Ctrl+C posted once")
    } catch let e as Abort {
        log("clear \(agent) ABORTED: \(e.why)")
    } catch {
        log("clear ABORTED: \(error)")
    }
}

// MARK: - Opening the test windows

// Long paths wrap, so compare with whitespace and box borders removed. First-run
// screens show no folder, so the script that started the window also counts.
func isOurs(_ w: AXUIElement, _ agent: String) -> Bool {
    guard let a = textArea(w) else { return false }
    let s = screenText(a).filter { !$0.isWhitespace && $0 != "│" }
    return s.contains("appcap-sandbox-\(agent)") || s.contains("appcap-proto/\(agent)-test.command")
}

func saveWindows() {
    let d = agentWindows.mapValues { Int($0) }
    try? JSONSerialization.data(withJSONObject: d).write(to: stateFile)
}
func loadWindows() {
    if let data = try? Data(contentsOf: stateFile), let d = try? JSONSerialization.jsonObject(with: data) as? [String: Int] {
        agentWindows = d.mapValues { CGWindowID($0) }
    }
}

func openAgent(_ agent: String, _ binary: String) {
    guard AXIsProcessTrusted() else { log("open \(agent): no Accessibility permission yet"); return }
    let sandbox = tmp.appendingPathComponent("appcap-sandbox-\(agent)")
    try? FileManager.default.createDirectory(at: sandbox, withIntermediateDirectories: true)
    let script = tmp.appendingPathComponent("\(agent)-test.command")
    try! "#!/bin/zsh -l\nunset -m 'CLAUDE*' 'ANTHROPIC*'\ncd '\(sandbox.path)'\nclear\nexec '\(binary)'\n".write(to: script, atomically: true, encoding: .utf8)
    try! FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
    let before = Set(windows().map { windowID($0) })
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    p.arguments = ["-b", terminalID, script.path]
    try! p.run()
    p.waitUntilExit()
    var new: CGWindowID = 0
    let found = waitFor(20000) {
        for w in windows() where !before.contains(windowID(w)) && isOurs(w, agent) { new = windowID(w); return true }
        return false
    }
    if found { agentWindows[agent] = new; lastAgent = agent; saveWindows(); log("open \(agent): window \(new)") }
    else { log("open \(agent): could not identify the new window") }
}

// MARK: - Commands, hotkeys, loop

func handle(_ line: String) {
    let a = line.split(separator: " ", maxSplits: 3).map(String.init)
    guard let verb = a.first else { return }
    switch verb {
    case "env":
        // Read by key: the installed SDK predates NSPasteboard.accessBehavior.
        var behaviour = "n/a"
        if pb.responds(to: NSSelectorFromString("accessBehavior")) { behaviour = "\(pb.value(forKey: "accessBehavior") ?? "?") (0 default, 1 ask, 2 always allow, 3 always deny)" }
        log("env: AXTrusted=\(AXIsProcessTrusted()) postEvents=\(CGPreflightPostEventAccess()) pasteboardAccessBehavior=\(behaviour) terminal=\(terminalApp() != nil) windows=\(agentWindows) postToPid=\(postToPid) png=\(pngData.count)B text=\(windowText.utf8.count)B/\(windowText.split(separator: "\n", omittingEmptySubsequences: false).count) lines")
    case "open" where a.count >= 3: openAgent(a[1], a[2])
    case "bind" where a.count >= 2:
        if let w = windows().first(where: { isOurs($0, a[1]) }) { agentWindows[a[1]] = windowID(w); lastAgent = a[1]; saveWindows(); log("bind \(a[1]): window \(windowID(w))") }
        else { log("bind \(a[1]): no window of ours found") }
    case "bindid" where a.count >= 3:
        if let w = windows().first(where: { Int(windowID($0)) == Int(a[2]) }), isOurs(w, a[1]) { agentWindows[a[1]] = windowID(w); lastAgent = a[1]; saveWindows(); log("bindid \(a[1]): window \(a[2])") }
        else { log("bindid \(a[1]): window \(a[2]) is not one of ours") }
    case "press" where a.count >= 2:
        // Checks that the hotkeys fire: posts Ctrl+Option+digit as a real key press.
        let code = ["1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4, "0": kVK_ANSI_0][a[1]] ?? kVK_ANSI_0
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: down)!
            e.flags = [.maskControl, .maskAlternate]
            e.post(tap: .cghidEventTap)
        }
        log("press: Ctrl+Option+\(a[1]) posted")
    case "closeold":
        // Only windows that show one of our test folders and are not in use.
        for w in windows() where !agentWindows.values.contains(windowID(w)) && ["raw", "claude", "codex"].contains(where: { isOurs(w, $0) }) {
            if let b = attr(w, kAXCloseButtonAttribute) { let r = AXUIElementPerformAction(b as! AXUIElement, kAXPressAction as CFString); log("closeold: window \(windowID(w)) result \(r.rawValue)") }
        }
    case "forget" where a.count >= 2: agentWindows[a[1]] = nil; saveWindows(); log("forget \(a[1])")
    case "windows":
        // Text is shown only for windows that are ours, never the user's own.
        log("windows: \(windows().count)")
        for w in windows() {
            let s = textArea(w).map { screenText($0) }
            let ours = s?.contains("appcap") ?? false
            log("  id=\(windowID(w)) textArea=\(s != nil) chars=\(s?.count ?? 0) ours=\(ours)" + (ours ? "\n" + tail(s!, 30) : ""))
        }
    case "deliver" where a.count >= 3: deliver(a[1], a[2], spaces: a.count > 3 ? a[3] : nil, trigger: "command")
    case "race" where a.count >= 4: race(a[1], a[2], Int(a[3]) ?? 0)
    case "size" where a.count >= 3: size(a[1], Int(a[2]) ?? 1)
    case "nowait" where a.count >= 3: noWait(a[1], Int(a[2]) ?? 0)
    case "clear" where a.count >= 2: clearInput(a[1])
    case "repeat" where a.count >= 4: repeatRuns(a[1], a[2], Int(a[3]) ?? 5)
    case "lines" where a.count >= 2: logLines = Int(a[1]) ?? 320; writeCapture(); log("lines: window text is now \(windowText.count) characters")
    case "typed" where a.count >= 3: typed(Int(a[1]) ?? 1, Int(a[2]) ?? 20)
    case "axprobe" where a.count >= 2: axProbe(a[1])
    case "paste" where a.count >= 2: pasteViaMenu = a[1] == "menu"; log("paste: \(pasteViaMenu ? "Edit > Paste through accessibility" : "Cmd+V key event")")
    case "post" where a.count >= 2: postToPid = a[1] == "pid"; log("post: \(postToPid ? "to Terminal's pid" : "to the HID tap")")
    case "state" where a.count >= 2:
        if let w = window(for: a[1]), let area = textArea(w) { log("state \(a[1]):\n" + tail(screenText(area), 40)) }
        else { log("state \(a[1]): no window") }
    case "quit": log("quit"); exit(0)
    default: log("unknown command: \(line)")
    }
}

func hotkey(_ n: UInt32) {
    let agent = lastAgent ?? "claude"
    switch n {
    case 1: deliver("a", agent, trigger: "hotkey 1")
    case 2: deliver("o", agent, trigger: "hotkey 2")
    case 3: deliver("h", agent, trigger: "hotkey 3")
    case 4: deliver("c", agent, trigger: "hotkey 4")
    default: clearInput(agent)
    }
}

var hotKeyRefs: [EventHotKeyRef?] = []

func registerHotkeys() {
    var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
        var hk = EventHotKeyID()
        GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
        DispatchQueue.main.async { hotkey(hk.id) }
        return noErr
    }, 1, &spec, nil, nil)
    // Ctrl+Option+1 to 4 deliver, Ctrl+Option+0 clears the input.
    for (n, code) in [(1, kVK_ANSI_1), (2, kVK_ANSI_2), (3, kVK_ANSI_3), (4, kVK_ANSI_4), (5, kVK_ANSI_0)] {
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(code), UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x41504350, id: UInt32(n)), GetApplicationEventTarget(), 0, &ref)
        if status != noErr { log("hotkey \(n) not registered: \(status)") }
        hotKeyRefs.append(ref)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
writeCapture()
loadWindows()
_ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
registerHotkeys()
log("\nharness started pid=\(getpid()) AXTrusted=\(AXIsProcessTrusted())")

Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { _ in
    // "The agent the user last used": the last test window that had focus.
    if AXIsProcessTrusted(), terminalIsFront(), let f = focusedWindowID(), let a = agentWindows.first(where: { $0.value == f })?.key { lastAgent = a }
    guard let commands = try? String(contentsOf: cmdFile, encoding: .utf8) else { return }
    try? FileManager.default.removeItem(at: cmdFile)
    for line in commands.split(separator: "\n") { handle(String(line)) }
}
app.run()
