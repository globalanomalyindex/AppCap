// PROTOTYPE, throwaway. Runs in the page, after finder.js. The same outline as `tree` in finder.js, in the same order, with two differences.
// 1. Surroundings that many records point at are written once; after that, a record says where they stand ("same as KEY of record NO"). Only what was really written
//    counts, and only if it was written in at least as much detail: no deeper, and with at least as much room (a record holds 90 fields). `share` turns this on; without it the result is exactly that of `tree`.
// 2. Long lists take turns: twenty records of each, then the next twenty, so that one long list does not keep the short ones out.
// It is cut into short steps:
// the page stands still while a step runs, and goes on between two steps. The guard forbids changing anything an earlier call made, so every step returns a new state.
// Notes about objects, carried from step to step. Not a Map: under the guard, copying a Map costs a checked call per entry, and that alone used up whole steps. A Set and an array are copied in one call.
function notes(N) { return { has: N ? new Set(N.has) : new Set(), keys: N ? N.keys.slice() : [], vals: N ? N.vals.slice() : [] }; }
function note(N, v, x) { if (N.has.has(v)) { let i = N.keys.length - 1; while (N.keys[i] !== v) i--; N.vals[i] = x; } else { N.has.add(v); N.keys[N.keys.length] = v; N.vals[N.vals.length] = x; } }
function likeOf(a, b) { let x = 0, y = 0, both = 0; for (const k in a) { x++; if (k in b) both++; } for (const k in b) y++; return both >= .5 * (x > y ? x : y); }
function recOf(H, real) { return v => { if (v === null || typeof v !== "object" || v instanceof Array || v instanceof Map || v instanceof Set || "BYTES_PER_ELEMENT" in v) return false; if (real && !real.has(v)) return false; const c = v.constructor; return !(c !== Object && typeof c === "function" && H[c.name] !== undefined && globalThis[c.name] === c); }; }
function begin(chosen, hosts, real) {
  const rec = recOf(table(hosts), real); let top = members(this, chosen, 20000), up = 0;
  while (up < 12 && rec(top[0])) { const t0 = top[0], d = gpds(t0); let h = null; for (let z = 0; z < 4; z++) { const k = ["parent", "_parent", "owner", "container"][z], v = d[k] && d[k].value; if (h || !rec(v) || !likeOf(v, t0)) continue; const vd = gpds(v), vk = keysOf(vd); for (let q = 0; q < vk.length; q++) { const l = vd[vk[q]].value; if (l instanceof Array) for (let j = 0; j < l.length; j++) if (l[j] === t0) h = v; } } if (!h) break; up++; top = [h]; }
  const stack = []; for (let i = top.length - 1, j = 0; i >= 0; i--) stack[j++] = [0, top[i], "", 0, -1]; return { stack, later: [], at: 0, seen: new Set(), memo: notes(), once: notes(), n: 0, out: [], lists: [], end: false };
}
function step(S, hosts, max, getters, real, ms, share) {
  const until = performance.now() + ms, H = table(hosts), UP = table(UPWARD.split(" ")), BOX = BOXES.split(" "), seen = new Set(S.seen), memo = notes(S.memo), once = notes(S.once), stack = S.stack.slice(), later = S.later.slice(), out = [], lists = [], C = { n: S.n, at: S.at }, rec = recOf(H, real);
  const look = v => {
    if (real && !real.has(v)) return null; let m = v, at = null;
    if (v instanceof Map) { m = [...v.values()]; at = [...v.keys()]; } else if (v instanceof Set) m = [...v];
    else if (!(v instanceof Array)) { const p = v.constructor; if (p !== Object && p !== undefined) return null; const vk = keysOf(v), first = vk[0]; m = []; at = []; let n = 0, bad = 0; for (let z = 0; z < vk.length && z < 20000; z++) { const y = v[vk[z]]; if (y !== null && typeof y === "object" && !(y instanceof Array)) { at[n] = vk[z]; m[n++] = y; } else if (++bad > 2) return null; } if (n === 0 || bad > n) return null; if (!(+first >= 0) && (n < 2 || (n < 4 && !likeOf(m[0], m[n - 1])))) return null; }
    return m.length === 0 || m.length > 20000 || !rec(m[0]) ? null : { m, at };
  };
  const list = v => { if (v === null || typeof v !== "object") return null; if (memo.has.has(v)) { let i = memo.keys.length - 1; while (memo.keys[i] !== v) i--; return memo.vals[i]; } const r = look(v); note(memo, v, r); return r; }; // many records point at the same surroundings: look at each only once
  const wrote = (v, key, f, depth) => { if (!once.has.has(v)) return false; let i = once.keys.length - 1; while (once.keys[i] !== v) i--; const w = once.vals[i]; if (w.depth > depth || w.room < 90 - f.n) return false; f.v[key] = w.where; f.n++; return true; }, mark = (v, key, f, depth, room) => { if (share) note(once, v, { depth, room, where: "same as " + key + " of record " + f.no }); };
  const flat = (o, pre, depth, f, kids) => {
    const ds = gpds(o), dk = keysOf(ds); for (let z = 0; z < dk.length; z++) {
      if (f.n > 89) break; const k = dk[z]; let v = ds[k].value; if (ds[k].get !== undefined) { if (!getters) continue; try { v = o[k]; } catch { continue; } } const t = typeof v, key = pre + k;
      if (t === "string") { f.v[key] = v.length > 400 ? v.slice(0, 400) + "…" : v; f.n++; } else if (t === "number" || t === "boolean") { f.v[key] = v; f.n++; }
      else if (t === "object" && v !== null && UP[k] === undefined && !seen.has(v)) {
        if (v instanceof Array || v instanceof Map || v instanceof Set) { const n = v instanceof Array ? v.length : v.size; if (!n) continue; if (v instanceof Array && n <= 16) { let plain = true; for (let j = 0; plain && j < n; j++) if (v[j] !== null && (typeof v[j] === "object" || typeof v[j] === "function")) plain = false; if (plain) { const c = []; for (let j = 0; j < n; j++) c[j] = v[j]; f.v[key] = c; f.n++; continue; } } if (wrote(v, key, f, 0)) continue; if (list(v)) { kids[kids.length] = [key, v]; if (f.deep < 12) mark(v, key, f, 0, 1e9); } else { f.v[key] = "[" + n + "]"; f.n++; } }
        else if ("BYTES_PER_ELEMENT" in v) { f.v[key] = "[" + v.length + " values]"; f.n++; } else if (rec(v)) { if (wrote(v, key, f, depth + 1)) continue; if (list(v)) { kids[kids.length] = [key, v]; if (f.deep < 12) mark(v, key, f, 0, 1e9); } else if (depth < 2) { const room = 90 - f.n; flat(v, key + ".", depth + 1, f, kids); mark(v, key, f, depth + 1, f.n < 90 ? 1e9 : room); } }
      }
    }
  };
  while (C.n < max && performance.now() < until) {
    if (stack.length === 0) { if (C.at >= later.length || C.at >= 4000) break; const e = later[C.at++], no = e[0], k = e[1], l = e[2], from = e[4] || 0, all = l.m.length < 400 ? l.m.length : 400, to = from + 20 < all ? from + 20 : all; if (from === 0) lists[lists.length] = [no, k, l.m.length]; if (to < all) later[later.length] = [no, k, l, e[3], to]; for (let j = to - 1; j >= from; j--) { const a = l.at === null ? "" : typeof l.at[j]; stack[stack.length] = [0, l.m[j], a === "string" || a === "number" ? k + "[" + l.at[j] + "]" : k, e[3] + 1, no]; } continue; }
    const t = stack[stack.length - 1]; stack.length = stack.length - 1; if (t[0] === 1) { later[later.length] = t[1]; continue; }
    let m = t[1]; const depth = t[3]; if (!rec(m) || seen.has(m)) continue; for (let b = 0; b < BOX.length; b++) if (BOX[b] in m) { const d = gpds(m)[BOX[b]], v = d && d.value; if (rec(v) && !seen.has(v)) { let q = 0; for (const k in v) if (++q > 2) break; if (q > 2) { seen.add(m); m = v; break; } } }
    seen.add(m); const no = C.n++, f = { v: {}, n: 0, no, deep: depth }, kids = [], c = m.constructor; flat(m, "", 0, f, kids); out[out.length] = [no, t[4], typeof c === "function" && typeof c.name === "string" ? c.name : "", t[2], f.v];
    if (depth < 12) for (let i = kids.length - 1; i >= 0; i--) { const l = list(kids[i][1]); if (!l) continue; if (likeOf(m, l.m[0])) { for (let j = l.m.length - 1; j >= 0; j--) stack[stack.length] = [0, l.m[j], "", depth + 1, no]; } else stack[stack.length] = [1, [no, kids[i][0], l, depth]]; }
  }
  return { stack, later, at: C.at, seen, memo, once, n: C.n, out, lists, end: C.n >= max || (stack.length === 0 && (C.at >= later.length || C.at >= 4000)) };
}
function taken() { return { n: this.n, end: this.end, out: this.out, lists: this.lists }; }
function without() { const s = this.stack.slice(0, -1); return { ...this, stack: s, out: [], lists: [], end: s.length === 0 && this.at >= this.later.length }; } // leave out the one record the browser refuses to read
