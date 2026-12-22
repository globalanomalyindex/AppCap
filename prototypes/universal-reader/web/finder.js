// PROTOTYPE, throwaway. Runs inside a page with the browser's side-effect guard on, so it can read but not change anything.
// It knows no app. It describes every list of records in memory; the driver (lib.mjs) decides which ones look like a document.
//
// Speed rule: on a big page the guard makes each function call cost about 14 microseconds, while plain reads, `in`, `typeof`,
// `instanceof`, comparisons and counted loops stay almost free. The hot loops below therefore call nothing.
// Guard rules: an inner function may change objects it can see, but not variables outside itself. A read by key
// inside a `for…in` loop is refused, so every such loop only collects the keys and the reading happens afterwards.

const gpds = Object.getOwnPropertyDescriptors, gpd = Object.getOwnPropertyDescriptor;
function keysOf(o) { const r = []; let n = 0; for (const k in o) r[n++] = k; return r; }
function table(words) { const t = { __proto__: null }; for (let i = 0; i < words.length; i++) t[words[i]] = i + 1; return t; }

// Keep only objects that hold several other objects: lists (L), maps and sets (M), dictionaries (D).
function sift(lo, hi) {
  const L = [], M = [], D = [], stored = { __proto__: null }; let l = 0, m = 0, d = 0;
  for (let i = lo; i < hi; i++) {
    const x = this[i]; try {
    if (x instanceof Array) { if (x.length > 0 && x.length < 200001) { const a = x[0]; if (a !== null && typeof a === "object") L[l++] = x; } }
    else if (x instanceof Map || x instanceof Set) M[m++] = x;
    else if ("next" in x || "toArray" in x) continue; // the browser's own iterators: even their `constructor` is a computed field
    else if (x.constructor === Object) {
      let n = 0, p = "", q = "", r = ""; for (const k in x) { if (n === 0) p = k; else if (n === 1) q = k; else r = k; if (++n > 2) break; }
      if (n < 3) continue; const names = p + "," + q + "," + r; let s = stored[names]; // are the first three fields stored values? Asked once per set of names
      if (s === undefined) s = stored[names] = gpd(x, p).get === undefined && gpd(x, q).get === undefined && gpd(x, r).get === undefined ? 1 : 2;
      if (s === 1) { let v = x[p]; if (v !== null && typeof v === "object") { v = x[q]; if (v !== null && typeof v === "object") { v = x[r]; if (v !== null && typeof v === "object") D[d++] = x; } } }
    } } catch {}
  }
  return { L, M, D };
}
function join(...parts) {
  const L = [], M = [], D = []; let l = 0, m = 0, d = 0;
  for (let p = 0; p < parts.length; p++) { const o = parts[p]; for (let i = 0; i < o.L.length; i++) L[l++] = o.L[i]; for (let i = 0; i < o.M.length; i++) M[m++] = o.M[i]; for (let i = 0; i < o.D.length; i++) D[d++] = o.D[i]; }
  return { L, M, D };
}
function sizes() { return [this.L.length, this.M.length, this.D.length]; }

const VOCABULARY = ["x y z w h width height left top right bottom position pos rotation angle scale size bounds rect bbox points point path matrix transform geometry vertices radius cx cy start end from to origin offset time tick duration row col column", "id uuid guid uid key name title label", "type kind tag shape typename category class role", "color colour fill stroke background foreground opacity alpha visible hidden locked font text content style material border shadow line", "children child parent items layers nodes elements groups group owner index frame"];
const COMMANDS = "icon shortcut shortcuts keybind keybinding hotkey tooltip command action accelerator onclick handler";
const NOT_A_DOCUMENT = "$$typeof _owner stateNode memoizedProps pendingProps listener callback cssText keyTest perform predicate render";
const UPWARD = "parent _parent owner container root stage layer scene parentNode", BOXES = "value_ current _value value storedValue";

// For each list: how many records, which shape (set of field names), how alike they are, which values vary, and which on-screen texts they contain.
// getters: false reads stored values only. true also reads fields the app computes, still under the guard.
function features(how, lo, hi, screen, hosts, getters) {
  const pool = this[how], T = table(screen), H = table(hosts), NOT = table(NOT_A_DOCUMENT.split(" ")), UP = table(UPWARD.split(" ")), BOX = table(BOXES.split(" ")), CMD = table(COMMANDS.split(" "));
  const cat = { __proto__: null }, low = { __proto__: null }, words = { __proto__: null }, byKey = { __proto__: null }, shapes = [], mark = [], out = [], needs = [];
  for (let c = 0; c < 5; c++) { const w = VOCABULARY[c].split(" "); for (let i = 0; i < w.length; i++) cat[w[i]] = c; }
  for (let i = 0; i < 26; i++) low["ABCDEFGHIJKLMNOPQRSTUVWXYZ"[i]] = "abcdefghijklmnopqrstuvwxyz"[i];
  const split = k => { const r = []; let w = ""; for (let i = 0; i <= k.length; i++) { const c = i < k.length ? k[i] : "", u = low[c]; if (u !== undefined || !((c >= "a" && c <= "z") || (c >= "0" && c <= "9"))) { if (cat[w] !== undefined) r[r.length] = cat[w]; w = u !== undefined ? u : ""; } else w += c; } return words[k] = r; };
  const study = a => {
    const ds = gpds(a), all = keysOf(a), hit = [0, 0, 0, 0, 0], num = [], str = [], nest = [], names = []; let acc = 0, box = "", command = 0;
    for (let z = 0; z < all.length && z < 120; z++) {
      const k = all[z], d = ds[k]; if (d === undefined || k === "constructor") continue; if (NOT[k] !== undefined) return null;
      names[names.length] = k; if (CMD[k] !== undefined) command = 1; let w = words[k]; if (w === undefined) w = split(k); for (let j = 0; j < w.length; j++) hit[w[j]]++;
      let v = d.value; if (d.get !== undefined) { acc++; if (!getters) continue; try { v = a[k]; } catch { continue; } }
      if (typeof v === "number") num[num.length] = k; else if (typeof v === "string") str[str.length] = k;
      else if (v !== null && typeof v === "object" && UP[k] === undefined) {
        if (v instanceof Array || v instanceof Map || v instanceof Set || "BYTES_PER_ELEMENT" in v) continue;
        const c = v.constructor; if (c !== Object && typeof c === "function" && H[c.name] !== undefined && globalThis[c.name] === c) continue;
        if (box === "" && BOX[k] !== undefined) box = k; if (nest.length > 9) continue;
        const vd = gpds(v), vk = keysOf(v), nn = [], ns = [], nh = []; if (vk.length > 60) continue;
        for (let q = 0; q < vk.length; q++) { const s = vk[q], e = vd[s]; if (e === undefined) continue; let sw = words[s]; if (sw === undefined) sw = split(s); for (let j = 0; j < sw.length; j++) nh[nh.length] = sw[j]; let sv = e.value; if (e.get !== undefined) { if (!getters) continue; try { sv = v[s]; } catch { continue; } } if (typeof sv === "number") nn[nn.length] = s; else if (typeof sv === "string") ns[ns.length] = s; }
        for (let j = 0; j < nh.length; j++) hit[nh[j]] += .5; if (nn.length || ns.length) nest[nest.length] = [k, nn, ns];
      }
    }
    if (names.length < 2 || (str.length > 30 && str.length > names.length * .8)) return null; const c = a.constructor; // dozens of texts and little else: a translation table
    const base = 3 * (hit[0] < 3 ? hit[0] / 3 : 1) + 1.5 * (hit[1] < 1 ? hit[1] : 1) + 1.5 * (hit[2] < 1 ? hit[2] : 1) + 1.5 * (hit[3] < 3 ? hit[3] / 3 : 1) + (hit[4] < 1 ? hit[4] : 1) - 4 * command;
    return { id: -1, base, hit, names, num, str, nest, box, acc, cls: typeof c === "function" && typeof c.name === "string" ? c.name : "" };
  };
  for (let i = lo; i < hi; i++) {
    const x = pool[i]; let ms = x, ks = null, n = 0;
    if (how === "L") n = x.length; else if (how === "M") { try { n = x.size; if (n < 1 || n > 20000) continue; ms = [...x.values()]; } catch { continue; } } else { ks = []; for (const k in x) ks[n++] = k; }
    let a = ks === null ? ms[0] : x[ks[0]], g = null, box = "";
    // Round 1 looks at the record itself. A state library may keep each record in a small box, so round 2 looks inside the box and keeps the better one.
    for (let round = 0; round < 2; round++) {
      let r = a; if (round === 1) { if (g === null || g.box === "" || g.base >= 5) break; r = a[g.box]; }
      if (r === null || typeof r !== "object" || r instanceof Array || r instanceof Map || r instanceof Set || "BYTES_PER_ELEMENT" in r) break;
      const c = r.constructor; if (c !== Object && typeof c === "function" && H[c.name] !== undefined && globalThis[c.name] === c) break;
      let key = "", q = 0; for (const k in r) { if (q === 0 && +k >= 0) break; key += k + ","; if (++q > 80) break; } if (q < 2) break;
      let s = byKey[key]; if (s === undefined) { s = study(r); byKey[key] = s; } if (s === null) break;
      if (round === 0) g = s; else if (s.base > g.base) { box = g.box; a = r; g = s; }
    }
    if (g === null) continue;
    if (!getters && g.acc > 2 && g.acc > g.names.length * .3) { if (g.base > 3) { if (g.id < 0) { g.id = shapes.length; shapes[g.id] = g; } needs[needs.length] = [i, n, g.id]; } continue; }
    // Which texts on the screen are in these records?
    const hits = [], lim = getters ? (n < 60 ? n : 60) : n < 3000 ? n : 3000;
    if (g.str.length || g.nest.length) for (let j = 0; j < lim; j++) {
      let m = ks === null ? ms[j] : x[ks[j]]; if (box !== "" && m !== null && typeof m === "object") m = m[box]; if (m === null || typeof m !== "object") continue;
      for (let z = 0; z < g.str.length; z++) { const v = m[g.str[z]]; if (typeof v === "string" && v.length < 200) { const t = T[v]; if (t !== undefined && mark[t] !== i + 1) { mark[t] = i + 1; hits[hits.length] = t - 1; } } }
      for (let z = 0; z < g.nest.length; z++) { const e = g.nest[z], o = m[e[0]]; if (o !== null && typeof o === "object") for (let y = 0; y < e[2].length; y++) { const v = o[e[2][y]]; if (typeof v === "string" && v.length < 200) { const t = T[v]; if (t !== undefined && mark[t] !== i + 1) { mark[t] = i + 1; hits[hits.length] = t - 1; } } } }
    }
    if (hits.length === 0 && g.base < (n === 1 ? 5 : 1.5)) continue;
    const some = [a], step = n < 6 ? 1 : ((n - 1) / 4) | 0, nl = g.names.length < 24 ? g.names.length : 24; let same = 1, ok = true;
    for (let j = step; j < n && some.length < 5; j += step) { let m = ks === null ? ms[j] : x[ks[j]]; if (box !== "" && m !== null && typeof m === "object") m = m[box]; if (m === null || typeof m !== "object") { ok = false; break; } let c = 0; for (let z = 0; z < nl; z++) if (g.names[z] in m) c++; same += c / nl; some[some.length] = m; }
    if (!ok) continue; same /= some.length; if (same < .5) continue;
    let nums = 0, few = 0, unique = 0; const ns = some.length;
    for (let z = 0; z < g.num.length && z < 16 && nums < 3; z++) { const k = g.num[z], v0 = a[k]; for (let s = 1; s < ns; s++) { const v = some[s][k]; if (typeof v !== "number") break; if (v !== v0) { nums++; break; } } }
    for (let z = 0; z < g.nest.length && nums < 3; z++) { const k = g.nest[z][0], nn = g.nest[z][1], o0 = a[k]; if (o0 === null || typeof o0 !== "object") continue; for (let y = 0; y < nn.length && y < 8 && nums < 3; y++) { const f = nn[y], v0 = o0[f]; for (let s = 1; s < ns; s++) { const o = some[s][k]; if (o === null || typeof o !== "object") break; const v = o[f]; if (typeof v !== "number") break; if (v !== v0) { nums++; break; } } } }
    for (let z = 0; z < g.str.length && z < 8; z++) { const k = g.str[z], v0 = a[k]; let diff = 0, fine = typeof v0 === "string", long = false; for (let s = 1; s < ns && fine; s++) { const v = some[s][k]; if (typeof v !== "string") fine = false; else { if (v !== v0) diff++; if (v.length > 40) long = true; } } if (!fine) continue; if (diff === ns - 1 && ns > 2) unique = 1; else if (!long) few = 1; }
    if (g.id < 0) { g.id = shapes.length; shapes[g.id] = g; } out[out.length] = [i, n, g.id, box, same, nums, few, unique, hits];
  }
  const brief = []; for (let i = 0; i < shapes.length; i++) { const g = shapes[i], k = []; for (let j = 0; j < g.names.length && j < 40; j++) k[j] = g.names[j]; brief[i] = { base: g.base, hit: g.hit, names: k, count: g.names.length, acc: g.acc, cls: g.cls }; }
  return { out, needs, shapes: brief };
}
function members(H, c, max) {
  const x = H[c.how][c.i], r = []; let n = 0;
  if (c.how === "L") for (; n < x.length && n < max; n++) r[n] = x[n]; else if (c.how === "M") { const v = [...x.values()]; for (; n < v.length && n < max; n++) r[n] = v[n]; } else { const k = keysOf(x); for (; n < k.length && n < max; n++) r[n] = x[k[n]]; }
  if (c.box !== "") for (let i = 0; i < n; i++) { const m = r[i]; r[i] = m !== null && typeof m === "object" ? m[c.box] : null; } return r;
}
// Several versions of the same records often sit in memory (undo history, caches). For each list: how new are its records, and in how many lists does each one appear?
function settle(cs, ages) {
  const lists = [], uses = new Map(), out = [];
  for (let q = 0; q < cs.length; q++) { const m = members(this, cs[q], 3000); lists[q] = m; for (let j = 0; j < m.length && j < 8; j++) uses.set(m[j], (uses.get(m[j]) || 0) + 1); }
  for (let q = 0; q < lists.length; q++) {
    const m = lists[q], ks = ages[q]; let fresh = 0, used = 0; if (ks.length) for (let j = 0; j < m.length; j++) { const o = m[j]; if (o === null || typeof o !== "object") continue; for (let i = 0; i < ks.length; i++) { const v = o[ks[i]]; if (typeof v === "number" && v - v === 0) fresh += v; } }
    for (let j = 0; j < m.length && j < 8; j++) used += uses.get(m[j]); out[q] = [fresh, used];
  }
  return out;
}
// Group lists that belong together, so one library cannot fill every place: they share records, their records point at the same things,
// or one holds records of the other's class. The best list leads its group; the rest are named as related.
function group(cs, top) {
  const groups = [];
  for (let q = 0; q < cs.length; q++) {
    const m = members(this, cs[q], 40), things = [], kinds = []; let c = 0, k = 0, home = null;
    for (let i = 0; i < m.length; i++) { const o = m[i]; if (o === null || typeof o !== "object") continue; things[c++] = o; if (i === 0 && o.constructor !== Object) kinds[k++] = o.constructor; if (i > 5) continue;
      const ds = gpds(o), ks = keysOf(ds); for (let j = 0; j < ks.length && j < 60; j++) { let v = ds[ks[j]].value; if (v instanceof Array) v = v[0]; if (v === null || typeof v !== "object" || v === globalThis || v instanceof Array) continue; things[c++] = v; const f = v.constructor; if (typeof f === "function" && f !== Object && f !== Map && f !== Set) kinds[k++] = f; } }
    for (let g = 0; g < groups.length && home === null; g++) { const G = groups[g]; if (kinds.length && G.kinds.has(kinds[0])) home = G; for (let i = 0; i < k && home === null; i++) if (kinds[i] === G.lead) home = G; for (let i = 0; i < c && home === null; i++) if (G.things.has(things[i])) home = G; }
    if (home !== null) { if (home.out.length < 6) home.out[home.out.length] = q; } else { if (groups.length >= top) continue; home = { out: [q], things: new Set(), kinds: new Set(), lead: m[0] && m[0].constructor !== Object ? m[0].constructor : 0 }; groups[groups.length] = home; }
    for (let i = 0; i < c; i++) home.things.add(things[i]); for (let i = 0; i < k; i++) home.kinds.add(kinds[i]);
  }
  const out = []; for (let g = 0; g < groups.length; g++) out[g] = groups[g].out; return out;
}
// Turn the chosen list into a tree. Lists of similar records come first; other nested lists follow while there is room.
// real: a set of the browser's own list of live objects, which never contains wrappers (proxies). Passed only after a refusal, to leave wrappers out.
function tree(chosen, hosts, max, getters, real) {
  const H = table(hosts), UP = table(UPWARD.split(" ")), BOX = BOXES.split(" "), seen = new Set(), out = [], later = [], C = { n: 0 };
  const rec = v => { if (v === null || typeof v !== "object" || v instanceof Array || v instanceof Map || v instanceof Set || "BYTES_PER_ELEMENT" in v) return false; if (real && !real.has(v)) return false; const c = v.constructor; return !(c !== Object && typeof c === "function" && H[c.name] !== undefined && globalThis[c.name] === c); };
  const like = (a, b) => { let x = 0, y = 0, both = 0; for (const k in a) { x++; if (k in b) both++; } for (const k in b) y++; return both >= .5 * (x > y ? x : y); };
  const list = v => {
    if (v === null || typeof v !== "object" || (real && !real.has(v))) return null; let m = v, at = null;
    if (v instanceof Map) { m = [...v.values()]; at = [...v.keys()]; } else if (v instanceof Set) m = [...v];
    else if (!(v instanceof Array)) { const p = v.constructor; if (p !== Object && p !== undefined) return null; const vk = keysOf(v), first = vk[0]; m = []; at = []; let n = 0, bad = 0; for (let z = 0; z < vk.length && z < 20000; z++) { const y = v[vk[z]]; if (y !== null && typeof y === "object" && !(y instanceof Array)) { at[n] = vk[z]; m[n++] = y; } else if (++bad > 2) return null; } if (n === 0 || bad > n) return null; if (!(+first >= 0) && (n < 2 || (n < 4 && !like(m[0], m[n - 1])))) return null; }
    return m.length === 0 || m.length > 20000 || !rec(m[0]) ? null : { m, at };
  };
  let top = members(this, chosen, 20000), up = 0;
  while (up < 12 && rec(top[0])) { const t0 = top[0], d = gpds(t0); let h = null; for (let z = 0; z < 4; z++) { const k = ["parent", "_parent", "owner", "container"][z], v = d[k] && d[k].value; if (h || !rec(v) || !like(v, t0)) continue; const vd = gpds(v), vk = keysOf(vd); for (let q = 0; q < vk.length; q++) { const l = vd[vk[q]].value; if (l instanceof Array) for (let j = 0; j < l.length; j++) if (l[j] === t0) h = v; } } if (!h) break; up++; top = [h]; }
  const flat = (o, pre, depth, f, kids) => {
    const ds = gpds(o), dk = keysOf(ds); for (let z = 0; z < dk.length; z++) {
      if (f.n > 89) break; const k = dk[z]; let v = ds[k].value; if (ds[k].get !== undefined) { if (!getters) continue; try { v = o[k]; } catch { continue; } } const t = typeof v, key = pre + k;
      if (t === "string") { f.v[key] = v.length > 400 ? v.slice(0, 400) + "…" : v; f.n++; } else if (t === "number" || t === "boolean") { f.v[key] = v; f.n++; }
      else if (t === "object" && v !== null && UP[k] === undefined && !seen.has(v)) {
        if (v instanceof Array || v instanceof Map || v instanceof Set) { const n = v instanceof Array ? v.length : v.size; if (!n) continue; if (v instanceof Array && n <= 16) { let plain = true; for (let j = 0; plain && j < n; j++) if (v[j] !== null && (typeof v[j] === "object" || typeof v[j] === "function")) plain = false; if (plain) { const c = []; for (let j = 0; j < n; j++) c[j] = v[j]; f.v[key] = c; f.n++; continue; } } if (list(v)) kids[kids.length] = [key, v]; else { f.v[key] = "[" + n + "]"; f.n++; } }
        else if ("BYTES_PER_ELEMENT" in v) { f.v[key] = "[" + v.length + " values]"; f.n++; } else if (rec(v)) { if (list(v)) kids[kids.length] = [key, v]; else if (depth < 2) flat(v, key + ".", depth + 1, f, kids); }
      }
    }
  };
  const node = (m, via, depth) => {
    if (C.n >= max || !rec(m) || seen.has(m)) return null; for (let b = 0; b < BOX.length; b++) if (BOX[b] in m) { const d = gpds(m)[BOX[b]], v = d && d.value; if (rec(v) && !seen.has(v)) { let q = 0; for (const k in v) if (++q > 2) break; if (q > 2) { seen.add(m); m = v; break; } } }
    seen.add(m); C.n++; const f = { v: {}, n: 0 }, kids = [], c = m.constructor, y = { cls: typeof c === "function" && typeof c.name === "string" ? c.name : "", via, f: f.v, ch: [] }; flat(m, "", 0, f, kids);
    if (depth < 12) for (let i = 0; i < kids.length; i++) { const l = list(kids[i][1]); if (!l) continue; if (like(m, l.m[0])) { for (let j = 0; j < l.m.length; j++) { const z = node(l.m[j], "", depth + 1); if (z) y.ch[y.ch.length] = z; } } else later[later.length] = [y, kids[i][0], l, depth]; } return y;
  };
  for (let i = 0; i < top.length; i++) { const y = node(top[i], "", 0); if (y) out[out.length] = y; }
  for (let i = 0; i < later.length && i < 4000; i++) { const y = later[i][0], k = later[i][1], l = later[i][2], depth = later[i][3]; let put = 0; for (let j = 0; j < l.m.length && j < 400 && C.n < max; j++) { const t = l.at === null ? "" : typeof l.at[j], z = node(l.m[j], t === "string" || t === "number" ? k + "[" + l.at[j] + "]" : k, depth + 1); if (z) { y.ch[y.ch.length] = z; put++; } } if (put < l.m.length) y.f[k] = "[" + l.m.length + "]"; }
  return { nodes: out, count: C.n, more: C.n >= max, climbed: up };
}
function realSet() { return new Set(this); }
