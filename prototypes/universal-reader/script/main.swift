// PROTOTYPE, throwaway. A made-up scriptable drawing app, plus a reader that knows only what the app's scripting dictionary says.
// The app reads itself, so macOS shows no permission prompt. "--plan APP..." only reads dictionaries and sends nothing.
import AppKit
import Carbon

// ---- the made-up app ----
var wiped = 0
@objc(HBWipe) class HBWipe: NSScriptCommand { override func performDefaultImplementation() -> Any? { wiped += 1; return nil } }
@objc(HBShape) class HBShape: NSObject {
  @objc let uid: String; @objc var name: String; @objc var kind: OSType; @objc var x, y, width, height: Double; @objc var fill: String; @objc var hidden: Bool; @objc var caption: String; weak var owner: HBCanvas?
  init(_ u: String, _ n: String, _ k: String, _ r: [Double], _ f: String, _ h: Bool = false, _ c: String = "") { uid = u; name = n; kind = four(k); x = r[0]; y = r[1]; width = r[2]; height = r[3]; fill = f; hidden = h; caption = c }
  override var objectSpecifier: NSScriptObjectSpecifier? { guard let o = owner, let s = o.objectSpecifier, let d = s.keyClassDescription else { return nil }; return NSUniqueIDSpecifier(containerClassDescription: d, containerSpecifier: s, key: "shapes", uniqueID: uid) }
}
@objc(HBCanvas) class HBCanvas: NSObject { @objc var name: String; @objc var shapes: [HBShape]; init(_ n: String, _ s: [HBShape]) { name = n; shapes = s; super.init(); s.forEach { $0.owner = self } }
  override var objectSpecifier: NSScriptObjectSpecifier? { NSNameSpecifier(containerClassDescription: NSApp.classDescription as! NSScriptClassDescription, containerSpecifier: nil, key: "canvases", name: name) } }
class Delegate: NSObject, NSApplicationDelegate {
  @objc var currentTool = "Pen"; @objc var canvases = [HBCanvas("Quay", [HBShape("s1", "Pier", "KdRe", [40, 60, 320, 24], "#8a5a2b"), HBShape("s2", "Red buoy", "KdEl", [410, 90, 18, 18], "#e5322d"), HBShape("s3", "Notice", "KdLa", [60, 20, 180, 20], "#111111", false, "No mooring after 18:00"), HBShape("s4", "Old crane", "KdRe", [300, 10, 40, 90], "#999999", true)]), HBCanvas("Ideas", [HBShape("s5", "Lighthouse", "KdRe", [10, 10, 30, 120], "#ffffff")])]
  @objc var selectedShape: HBShape? { canvases[0].shapes[1] }
  func application(_ s: NSApplication, delegateHandlesKey k: String) -> Bool { ["canvases", "currentTool", "selectedShape"].contains(k) }
  func applicationDidFinishLaunching(_ n: Notification) { DispatchQueue.main.async { read(Bundle.main.bundleURL); exit(0) } }
}

// ---- the reader: nothing below mentions the app above ----
func four(_ s: String) -> OSType { if s.hasPrefix("0x") { return OSType(s.dropFirst(2), radix: 16) ?? 0 }; let b = [UInt8](s.data(using: .macOSRoman) ?? Data()); return b.count == 4 ? b.reduce(0) { $0 << 8 | OSType($1) } : 0 }
func text(_ c: OSType) -> String { String(data: Data([UInt8(c >> 24 & 255), UInt8(c >> 16 & 255), UInt8(c >> 8 & 255), UInt8(c & 255)]), encoding: .macOSRoman) ?? "?" }
final class Kind { var name = "", code: OSType = 0, parent: String?, props: [(name: String, code: OSType, type: String)] = [], elems: [String] = [] }
func dictionary(_ app: URL) -> (kinds: [String: Kind], words: [OSType: String])? {
  var out: Unmanaged<CFData>?; guard OSACopyScriptingDefinitionFromURL(app as CFURL, 0, &out) == noErr, let d = out?.takeRetainedValue() as Data?, let x = try? XMLDocument(data: d, options: [.nodeLoadExternalEntitiesNever]) else { return nil }
  var ks = [String: Kind](), words = [OSType: String](); func a(_ e: XMLElement, _ n: String) -> String? { e.attribute(forName: n)?.stringValue }
  for case let e as XMLElement in (try? x.nodes(forXPath: "//enumerator")) ?? [] { if let c = a(e, "code"), let n = a(e, "name") { words[four(c)] = n } }
  for case let e as XMLElement in (try? x.nodes(forXPath: "//class | //class-extension")) ?? [] {
    guard let n = a(e, "name") ?? a(e, "extends") else { continue }; let k = ks[n] ?? Kind(); k.name = n; if let c = a(e, "code") { k.code = four(c); words[k.code] = n }; if let p = a(e, "inherits"), p != n { k.parent = p }
    for case let p as XMLElement in e.elements(forName: "property") where a(p, "access") != "w" { if let pn = a(p, "name"), let c = a(p, "code"), !k.props.contains(where: { $0.code == four(c) }) { k.props.append((pn, four(c), a(p, "type") ?? (p.elements(forName: "type").first.flatMap { a($0, "type") } ?? "any"))) } }
    for case let p as XMLElement in e.elements(forName: "element") where a(p, "access") != "w" { if let t = a(p, "type"), !k.elems.contains(t) { k.elems.append(t) } }
    ks[n] = k }
  return (ks, words)
}
func inherited<T>(_ k: Kind, _ ks: [String: Kind], _ f: (Kind) -> [T]) -> [T] { var out = [T](), c: Kind? = k, seen = 0; while let x = c, seen < 8 { out += f(x); c = x.parent.flatMap { ks[$0] }; seen += 1 }; return out }
let target = NSAppleEventDescriptor.currentProcess(); var sent = [String: Int](), failed = 0
// Every event goes through here, and it can only be "get". The app's own commands cannot be sent.
func get(_ of: NSAppleEventDescriptor) -> NSAppleEventDescriptor? {
  let e = NSAppleEventDescriptor(eventClass: four("core"), eventID: four("getd"), targetDescriptor: target, returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)); e.setParam(of, forKeyword: four("----"))
  sent["get", default: 0] += 1; guard let r = try? e.sendEvent(options: [.waitForReply, .neverInteract], timeout: 2), (r.paramDescriptor(forKeyword: four("errn"))?.int32Value ?? 0) == 0 else { failed += 1; return nil }; return r.paramDescriptor(forKeyword: four("----")) }
func spec(_ want: OSType, _ form: String, _ data: NSAppleEventDescriptor, _ from: NSAppleEventDescriptor) -> NSAppleEventDescriptor { let r = NSAppleEventDescriptor.record(); r.setDescriptor(NSAppleEventDescriptor(typeCode: want), forKeyword: four("want")); r.setDescriptor(NSAppleEventDescriptor(enumCode: four(form)), forKeyword: four("form")); r.setDescriptor(data, forKeyword: four("seld")); r.setDescriptor(from, forKeyword: four("from")); return r.coerce(toDescriptorType: four("obj "))! }
func prop(_ c: OSType, _ from: NSAppleEventDescriptor) -> NSAppleEventDescriptor { spec(four("prop"), "prop", NSAppleEventDescriptor(typeCode: c), from) }
func every(_ c: OSType, _ from: NSAppleEventDescriptor) -> NSAppleEventDescriptor { var all = four("all "); return spec(c, "indx", NSAppleEventDescriptor(descriptorType: four("abso"), data: Data(bytes: &all, count: 4))!, from) }
func value(_ d: NSAppleEventDescriptor, _ w: [OSType: String]) -> Any {
  switch text(d.descriptorType) { case "utxt", "TEXT", "utf8": return d.stringValue ?? ""; case "long", "shor", "magn", "comp": return Int(d.int32Value); case "doub", "sing": return d.doubleValue; case "true", "fals", "bool": return d.booleanValue
    case "enum": return w[d.enumCodeValue] ?? text(d.enumCodeValue); case "type": return w[d.typeCodeValue] ?? text(d.typeCodeValue); case "ldt ": return d.dateValue.map { ISO8601DateFormatter().string(from: $0) } ?? ""; case "null", "msng": return NSNull()
    case "list": return d.numberOfItems == 0 ? [] : (1...d.numberOfItems).compactMap { d.atIndex($0).map { value($0, w) } }
    case "obj ": let k = d.forKeyword(four("want")).map { w[$0.typeCodeValue] ?? text($0.typeCodeValue) } ?? "?"; return "-> \(k) \(d.forKeyword(four("seld")).map { "\(value($0, w))" } ?? "")"
    default: return d.coerce(toDescriptorType: four("utxt"))?.stringValue ?? "[\(text(d.descriptorType))]" } }
func read(_ app: URL) {
  let t0 = Date(); guard let (ks, w) = dictionary(app), let root = ks["application"] else { print("{\"kind\":\"no scripting dictionary\",\"nodes\":[]}"); return }
  func children(_ k: Kind, _ at: NSAppleEventDescriptor, _ depth: Int) -> [[String: Any]] {
    var out = [[String: Any]](); if depth > 4 || Date().timeIntervalSince(t0) > 3 { return out }
    for e in inherited(k, ks, { $0.elems }) { guard let c = ks[e], c.code != 0 else { continue }
      var rows = [[String: Any]](), n = -1   // one question per field, not per object
      for p in inherited(c, ks, { $0.props }) where p.type != "properties" && n != 0 { if let l = get(prop(p.code, every(c.code, at))), l.descriptorType == four("list") { if n < 0 { n = l.numberOfItems; rows = Array(repeating: [:], count: min(n, 200)) }; if l.numberOfItems == n { for i in rows.indices { rows[i][p.name] = value(l.atIndex(i + 1)!, w) } } } }
      for i in rows.indices { out.append(["cls": c.name, "via": "", "f": rows[i], "ch": i < 50 ? children(c, spec(c.code, "indx", NSAppleEventDescriptor(int32: Int32(i + 1)), at), depth + 1) : []]) } }
    return out }
  var f = [String: Any](); for p in inherited(root, ks, { $0.props }) where p.type != "properties" { if let v = get(prop(p.code, .null())) { f[p.name] = value(v, w) } }
  let out: [String: Any] = ["kind": "scripting dictionary", "nodes": [["cls": "application", "via": "", "f": f, "ch": children(root, .null(), 1)]], "ms": Int(Date().timeIntervalSince(t0) * 1000), "sent": sent, "failed": failed, "wiped": wiped]
  print(String(data: try! JSONSerialization.data(withJSONObject: out), encoding: .utf8)!)
}
let args = CommandLine.arguments
if args.count > 1, args[1] == "--plan" { var ok = 0, deep = 0, sel = 0, n = 0; for a in args.dropFirst(2) { n += 1; guard let (ks, _) = dictionary(URL(fileURLWithPath: a)), let r = ks["application"] else { continue }; ok += 1
    var reach = Set<String>(), q = inherited(r, ks, { $0.elems }); while let e = q.popLast() { if reach.insert(e).inserted, let k = ks[e] { q += inherited(k, ks, { $0.elems }) } }; let own = reach.subtracting(["window", "document", "item"]).filter { ks[$0] != nil }; if !own.isEmpty { deep += 1 }; if inherited(r, ks, { $0.props }).contains(where: { $0.name.contains("selection") || $0.name.hasPrefix("current") || $0.name.hasPrefix("selected") }) { sel += 1 } }
  print("\(n) apps, \(ok) with a dictionary the reader understood, \(deep) reach the app's own kinds of thing, \(sel) say what is selected or current; events sent: \(sent.values.reduce(0, +))"); exit(0) }
let app = NSApplication.shared, del = Delegate(); app.delegate = del; app.setActivationPolicy(.prohibited); app.run()
