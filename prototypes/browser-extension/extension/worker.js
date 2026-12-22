// PROTOTYPE, throwaway. Waits for AppCap, reads the page in front, answers, lets go. It makes no network connections and keeps nothing.
import { load, find, tree, done, guarded } from "./lib.js";
const HOST = "com.appcap.prototype"; let port = null, job = null, pause = 200;

// Only the extension can open the connection, so it does so at once and keeps it. An open connection also keeps this worker awake.
function connect() {
  if (port) return; let ran = 0; const p = port = chrome.runtime.connectNative(HOST);
  p.onMessage.addListener(m => { if (m.hello) ran = Date.now(); else if (m.stop) job?.stop(); else capture(m, p); });
  p.onDisconnect.addListener(() => { void chrome.runtime.lastError; port = null; job?.stop(); if (!ran) return; pause = Date.now() - ran > 10000 ? 200 : Math.min(pause * 2, 20000); setTimeout(connect, pause); }); // it ran and died: start it again, more slowly each time if it keeps dying. It never ran: AppCap is not installed, so wait for the events below.
}
for (const e of [chrome.runtime.onStartup, chrome.runtime.onInstalled, chrome.tabs.onActivated, chrome.windows.onFocusChanged]) e.addListener(connect);
connect();

// The page in front, or the reason there is none. This extension sees only the windows of its own profile, and no private windows unless allowed,
// so "the last window I know of" can be the wrong one. Only a window that has the focus right now counts.
async function front(m) {
  const w = await chrome.windows.getLastFocused({ populate: true }).catch(() => null); if (!w) return { no: "no window here" }; if (!w.focused) return { no: "another window is in front" };
  if (m.bounds) { const b = m.bounds.split(",").map(Number); if ([w.left, w.top, w.width, w.height].some((v, i) => Math.abs(v - b[i]) > 2)) return { no: `another window is in front (mine is at ${[w.left, w.top, w.width, w.height]})` }; }
  const tab = w.tabs.find(t => t.active), info = (await chrome.debugger.getTargets()).find(t => t.tabId === tab?.id); if (!info) return { no: "no page in this window" };
  return m.title && info.title && !m.title.includes(info.title) ? { no: "the page in front has changed" } : { tab: tab.id };
}
// The page's password boxes. The browser itself searches for them, without running any of the page's code: also in hidden parts, in sealed components and in frames.
async function secureFields(p, H) {
  await p.send("DOM.enable"); try { await p.send("DOM.getDocument", { depth: 0 }); const { searchId, resultCount } = await p.send("DOM.performSearch", { query: '"password"' }), { nodeIds } = resultCount ? await p.send("DOM.getSearchResults", { searchId, fromIndex: 0, toIndex: resultCount }) : { nodeIds: [] }, here = [];
    await Promise.all(nodeIds.map(async nodeId => { const { object } = await p.send("DOM.resolveNode", { nodeId, objectGroup: "find" }), r = await p.send("Runtime.callFunctionOn", { objectId: object.objectId, returnByValue: true, throwOnSideEffect: true, functionDeclaration: "function(){ return this.localName !== 'input' || this.type !== 'password' ? 'other' : this.ownerDocument.defaultView === window.top ? 'here' : this.value === '' ? 'empty' : 'frame'; }" });
      if (r.exceptionDetails) throw new Error(UNSURE); if (r.result.value === "frame") throw new Error("left out: a password field in a frame is filled in"); if (r.result.value === "here") here.push({ objectId: object.objectId }); }));
    return { objectId: await guarded(p, H, "gather", here, true, false) }; } catch (e) { throw e.refused ? new Error(UNSURE) : e; } finally { await p.send("DOM.disable"); }
}
const UNSURE = "left out: a password field could not be checked";
// Builds the outlines of all places side by side, one short step each in turn, until they are complete or the time is up.
async function outlines(p, r, K, { max, slice, total, share }) {
  const t0 = performance.now(), v = value => ({ value }), ref = objectId => ({ objectId }), jobs = []; let real = null;
  const call = async (j, name, args, byValue = false) => { for (;;) try { return await guarded(p, j.S || r.H, name, args(), true, byValue); } catch (e) { if (!e.refused || j.mode > 1) throw e; j.mode++; real ??= await guarded(p, r.all, "realSet", [], true, false); } }; // refused: first leave wrappers out, then also computed fields
  for (const c of r.top) { const j = { c, mode: 0, nodes: [], lists: [], steps: 0, skipped: 0, end: false }; try { j.S = await call(j, "begin", () => [v({ how: c.how, i: c.i, box: c.box }), v(r.hosts), j.mode ? ref(real) : v(null)]); } catch (e) { if (!e.refused) throw e; j.end = true; j.error = e.message; } jobs.push(j); }
  while (jobs.some(j => !j.end) && performance.now() - t0 < total) for (const j of jobs) { if (j.end || performance.now() - t0 >= total) continue; const from = j.S;
    try { j.S = await call(j, "step", () => [ref(from), v(r.hosts), v(max), v(!!j.c.getters && j.mode < 2), j.mode ? ref(real) : v(null), v(slice), v(share), K]); } catch (e) { if (!e.refused) throw e; j.S = await guarded(p, from, "without", [], true, false); j.skipped++; }
    const x = await guarded(p, j.S, "taken", []); j.steps++; j.end = x.end; for (const [no, up, cls, via, f] of x.out) { const n = { no, cls, via, f, ch: [] }; j.nodes[no] = n; if (up >= 0) j.nodes[up].ch.push(n); else (j.top ||= []).push(n); } j.lists.push(...x.lists); }
  return jobs.map(j => { for (const [no, k, len] of j.lists) if (j.nodes[no].ch.filter(n => n.via === k || n.via.startsWith(k + "[")).length < len) j.nodes[no].f[k] = `[${len}]`; return { score: j.c.score, n: j.c.n, count: j.nodes.length, more: !j.end || j.nodes.length >= max, steps: j.steps, skipped: j.skipped, ...(j.error ? { error: j.error } : {}), nodes: j.top || [] }; });
}
async function capture(m, p) {
  const t0 = performance.now(), at = {}, say = o => { try { p.postMessage(o); } catch {} }, lap = k => { at[k] = +(performance.now() - t0).toFixed(1); };
  if (m.echo) { const s = "x".repeat(1e6); for (let i = 0; i < +m.echo; i++) say({ echo: s }); return say({ done: true }); } // how fast is the connection itself?
  const f = await front(m); lap("found the page"); if (f.no) return say({ done: true, no: f.no, at });
  const target = { tabId: f.tab }; let stopped = false, reason = "stopped"; const gone = (s, why) => { if (s.tabId === f.tab) { stopped = true; reason = why; } };
  job = { stop() { stopped = true; chrome.debugger.detach(target).catch(() => {}); } }; chrome.debugger.onDetach.addListener(gone);
  const send = (method, params = {}) => { if (stopped) throw new Error(reason); const r = chrome.debugger.sendCommand(target, method, params); if (m.spy) r.then(x => spy.push(JSON.stringify(x) || ""), () => {}); return r; }, spy = []; // spy: for the tests only, everything the page ever told the extension
  let out; try {
    await chrome.debugger.attach(target, "1.3"); lap("attached"); const page = async () => (await send("Page.getFrameTree")).frameTree.frame.loaderId, before = await page();
    await load(); let any, first; if (!m.plain) { any = (await send("Runtime.evaluate", { expression: "Object.prototype", objectGroup: "find" })).result.objectId; first = await secureFields({ send }, any); lap("password fields"); } // before anything else, because the search can take a second and the field may be empty by then
    const r = await find({ send }, { top: 5 }); lap("searched"); let places = [];
    if (!m.plain) { const K = { objectId: await guarded({ send }, any, "sought", [first], true, false) }; places = await outlines({ send }, r, K, { max: +m.max || 800, slice: +m.slice || 30, total: +m.total || 1500, share: !m.repeat }); lap("read");
      if (await guarded({ send }, any, "changed", [first, await secureFields({ send }, any)])) throw new Error("left out: a password field changed during the read"); } else for (const c of r.top) { try { const t = await tree({ send }, r, c, +m.max || 800); places.push({ score: c.score, n: c.n, count: t.count, more: t.more, ms: t.ms, nodes: t.nodes }); } catch (e) { if (stopped) throw e; places.push({ score: c.score, n: c.n, error: String(e.message).split("\n")[0], nodes: [] }); } } lap("built");
    await done({ send }); if (await page() !== before) throw new Error("the page was left during the read"); // otherwise the data could belong to another page than the picture
    await chrome.debugger.detach(target); lap("let go"); places.forEach((x, i) => say({ place: i + 1, ...x })); if (m.spy) say({ place: 0, spy: spy.join("\n") }); lap("sent"); out = { found: places.length, objects: r.total, calls: r.calls, late: r.late };
  } catch (e) { out = { no: String(e.message || e).split("\n")[0] }; await chrome.debugger.detach(target).catch(() => {}); }
  chrome.debugger.onDetach.removeListener(gone); job = null; say({ done: true, ...out, at });
}
