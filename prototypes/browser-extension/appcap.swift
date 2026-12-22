// PROTOTYPE, throwaway. Stands in for AppCap (which will be Rust). One program with two jobs, as the real one would be:
//   the browser starts it (first argument chrome-extension://...): it is the RELAY. It waits on a private socket named after the browser's
//     process, hands one capture request at a time to the extension, and passes the answer back. It listens; AppCap calls. So AppCap need not be running first.
//   appcap capture --pid N [--title T] [--bounds x,y,w,h] [--limit MS] [--out FILE]: it is APPCAP. It asks only the relays of the browser process that owns the target window.
//   appcap front PID...: prints the frontmost window if one of these processes owns it. Never prints anything about other apps.
import Foundation
import Security
import CoreGraphics

setvbuf(stdout, nil, _IONBF, 0); signal(SIGPIPE, SIG_IGN)
let folder: String = { let d = NSTemporaryDirectory() + "appcap-prototype"; mkdir(d, 0o700); chmod(d, 0o700); return d }()
let began = DispatchTime.now().uptimeNanoseconds; func ms() -> Double { Double((DispatchTime.now().uptimeNanoseconds - began) / 10_000) / 100 }
func json(_ o: Any) -> Data { try! JSONSerialization.data(withJSONObject: o, options: [.sortedKeys]) }
func put(_ fd: Int32, _ p: UnsafeRawPointer, _ n: Int) -> Bool { var i = 0; while i < n { let w = write(fd, p + i, n - i); if w <= 0 { return false }; i += w }; return true }
func frame(_ fd: Int32, _ d: Data) -> Bool { var n = UInt32(d.count); return put(fd, &n, 4) && d.withUnsafeBytes { put(fd, $0.baseAddress!, d.count) } }
func take(_ fd: Int32, _ n: Int) -> Data? { var d = Data(count: n), i = 0; while i < n { let r = d.withUnsafeMutableBytes { read(fd, $0.baseAddress! + i, n - i) }; if r <= 0 { return nil }; i += r }; return d }
func head(_ fd: Int32) -> Int? { guard let d = take(fd, 4) else { return nil }; return Int(d.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }) }
func address(_ path: String) -> sockaddr_un { var a = sockaddr_un(); a.sun_family = sa_family_t(AF_UNIX); withUnsafeMutableBytes(of: &a.sun_path) { b in path.utf8CString.withUnsafeBytes { b.copyMemory(from: UnsafeRawBufferPointer(rebasing: $0.prefix(b.count))) } }; return a }
func parent(_ pid: pid_t) -> pid_t { var i = proc_bsdinfo(); return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &i, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0 ? pid_t(i.pbi_ppid) : 0 }

// What makes this program this program, fixed when it starts. Asked later, macOS would describe the file on disk, which an update may have replaced.
let rule: SecRequirement? = { var me: SecCode?, mine: SecStaticCode?, r: SecRequirement?; SecCodeCopySelf([], &me); if let me = me { SecCodeCopyStaticCode(me, [], &mine) }; if let mine = mine { SecCodeCopyDesignatedRequirement(mine, [], &r) }; return r }()
// Is the program at the other end of the socket this same signed program? Asked of the system, so neither side can lie about it.
func other(_ fd: Int32) -> (same: Bool, pid: pid_t) {
  var pid: pid_t = 0, n = socklen_t(4); getsockopt(fd, 0, 2, &pid, &n) // LOCAL_PEERPID
  var t = audit_token_t(); n = socklen_t(MemoryLayout<audit_token_t>.size); guard getsockopt(fd, 0, 6, &t, &n) == 0 else { return (false, pid) } // LOCAL_PEERTOKEN
  var code: SecCode?; guard let rule = rule else { return (false, pid) }
  guard SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributeAudit: Data(bytes: &t, count: Int(n))] as CFDictionary, [], &code) == errSecSuccess else { return (false, pid) }
  return (SecCodeCheckValidity(code!, [], rule) == errSecSuccess, pid)
}

// Which file am I running from, and is it still the same file? After an update it is not.
func me() -> String { var b = [CChar](repeating: 0, count: 4096); proc_pidpath(getpid(), &b, 4096); var s = stat(); return stat(b, &s) == 0 ? "\(s.st_ino) \(s.st_mtimespec.tv_sec) \(s.st_mtimespec.tv_nsec)" : "gone" }
func relay() -> Never {
  let born = me()
  let path = "\(folder)/\(getppid())-\(getpid()).sock", s = socket(AF_UNIX, SOCK_STREAM, 0); var a = address(path); unlink(path)
  let ok = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(s, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }; guard ok == 0 else { exit(1) }; chmod(path, 0o600); listen(s, 8)
  _ = frame(1, json(["hello": true])) // tells the extension that AppCap is installed and running
  let lock = NSLock(); var client: Int32 = -1; let finished = DispatchSemaphore(value: 0)
  Thread { // the extension's answers, streamed on without holding them
    while let n = head(0) { var left = n, first = true; while left > 0 { guard let d = take(0, min(left, 1 << 16)) else { unlink(path); exit(0) }; lock.lock(); let c = client; lock.unlock()
        if c >= 0 { if first { var h = UInt32(n); _ = put(c, &h, 4) }; _ = d.withUnsafeBytes { put(c, $0.baseAddress!, d.count) } }
        if first && n < 1 << 16, let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any], o["done"] != nil { finished.signal() }; first = false; left -= d.count } }
    unlink(path); exit(0) }.start() // the browser closed the connection
  while true { let c = accept(s, nil, nil); if c < 0 { continue }; let who = other(c); guard who.same else { let old = me() != born; _ = frame(c, json(["done": true, "no": old ? "AppCap was updated: ask again" : "refused: not AppCap"])); close(c); if old { unlink(path); exit(0) }; continue } // an old relay makes way, and the extension starts the new one
    guard let n = head(c), n < 1 << 20, let q = take(c, n) else { close(c); continue }; lock.lock(); client = c; lock.unlock(); _ = frame(1, q)
    while finished.wait(timeout: .now() + .milliseconds(20)) == .timedOut { var p = pollfd(fd: c, events: Int16(POLLIN), revents: 0); if client >= 0, poll(&p, 1, 0) > 0 { lock.lock(); client = -1; lock.unlock(); _ = frame(1, json(["stop": true])) } } // AppCap hung up: tell the extension to stop
    lock.lock(); client = -1; lock.unlock(); close(c) }
}

func capture(_ o: [String: String]) {
  let pid = pid_t(o["pid"] ?? "0") ?? 0, limit = Double(o["limit"] ?? "30000")!, names = ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).filter { $0.hasPrefix("\(pid)-") && $0.hasSuffix(".sock") }.sorted()
  var q: [String: Any] = ["type": "capture"]; for k in ["title", "bounds", "max", "echo", "total", "slice", "plain", "repeat", "spy"] { if let v = o[k] { q[k] = v } }
  var answers: [[String: Any]] = [], bytes = 0, saved: [Data] = []
  for name in names { let path = "\(folder)/\(name)", s = socket(AF_UNIX, SOCK_STREAM, 0); var a = address(path); defer { close(s) }
    guard withUnsafePointer(to: &a, { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(s, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }) == 0 else { unlink(path); answers.append(["relay": name, "no": "left over from a browser that is gone"]); continue }
    let who = other(s); guard who.same, parent(who.pid) == pid else { answers.append(["relay": name, "no": "refused: not started by this browser"]); continue }
    var x: [String: Any] = ["relay": name, "asked": ms()], messages = 0; _ = frame(s, json(q))
    while true { let left = limit - ms(); var p = pollfd(fd: s, events: Int16(POLLIN), revents: 0); if left <= 0 || poll(&p, 1, Int32(left)) <= 0 { x["no"] = "stopped at the time limit"; break }
      guard let n = head(s), let d = take(s, n) else { x["no"] = "the connection was closed"; break }; messages += 1; bytes += n; if x["first"] == nil { x["first"] = ms() }
      if n < 1 << 16, let m = try? JSONSerialization.jsonObject(with: d) as? [String: Any], m["place"] == nil, m["echo"] == nil { x.merge(m) { $1 }; if m["done"] != nil { break } } else { saved.append(d) } }
    x["messages"] = messages; x["end"] = ms(); answers.append(x) }
  if let f = o["out"] { var all = Data("[".utf8); for (i, d) in saved.enumerated() { if i > 0 { all.append(44) }; all.append(d) }; all.append(93); try? all.write(to: URL(fileURLWithPath: f)) }
  print(String(decoding: json(["relays": names.count, "answers": answers, "bytes": bytes, "ms": ms()]), as: UTF8.self))
}

let args = CommandLine.arguments
if args.count > 1, args[1].hasPrefix("chrome-extension://") { relay() }
if args.count > 1, args[1] == "capture" { var o: [String: String] = [:]; var i = 2; while i + 1 < args.count { o[String(args[i].dropFirst(2))] = args[i + 1]; i += 2 }; capture(o) }
if args.count > 1, args[1] == "front" { // window owner and position need no permission; the title would
  let mine = Set(args.dropFirst(2).compactMap { Int($0) }), w = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []).first { $0[kCGWindowLayer as String] as? Int == 0 }
  if let w = w, let p = w[kCGWindowOwnerPID as String] as? Int, mine.contains(p), let b = w[kCGWindowBounds as String] as? [String: Double] { print(String(decoding: json(["pid": p, "bounds": [b["X"]!, b["Y"]!, b["Width"]!, b["Height"]!]]), as: UTF8.self)) } else { print("{}") } }
if args.count > 1, args[1] == "idle" { print(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)) }
