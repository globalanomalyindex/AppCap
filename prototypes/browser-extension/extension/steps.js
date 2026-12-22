// PROTOTYPE, throwaway. Runs in the page, after finder.js. The same outline as `tree` in finder.js, in the same order, with two differences.
// 1. Surroundings that many records point at are written once; after that, a record says where they stand ("same as KEY of record NO"). Only what was really written
//    counts, and only if it was written in at least as much detail: no deeper, and with at least as much room (a record holds 90 fields). `share` turns this on; without it the result is exactly that of `tree`.
// 2. Long lists take turns: twenty records of each, then the next twenty, so that one long list does not keep the short ones out.
// It is cut into short steps:
// the page stands still while a step runs, and goes on between two steps. The guard forbids changing anything an earlier call made, so every step returns a new state.
// Secure fields. What is in the page's password boxes is compared with the data here, inside the page, so this comparison never hands a value to the extension. (The search before it can, if an app uses the password as the name of a type or of a field. AppCap does not get it then either.)
const LEFT_OUT = "(secure field, value not captured)";
// One look at the password boxes: which there are, and what is in them right now.
function gather(...els) { const values = []; for (let i = 0; i < els.length; i++) values[i] = els[i].value; return { els, values }; }
// Has anything happened to them since? Then the data may hold a version of the password that nobody has looked for.
function changed(before, now) { for (let i = 0; i < before.els.length; i++) if (before.els[i].value !== before.values[i]) return true; for (let i = 0; i < now.els.length; i++) { let known = now.values[i] === ""; for (let j = 0; j < before.els.length; j++) if (before.els[j] === now.els[i]) known = true; if (!known) return true; } return false; }
// The forms in which apps keep or send a text: inside JSON, in a link, in a form body, in base64. Base64 depends on where the text starts, so there are three of those.
// Written out by hand, because web apps replace built-in functions such as trim with their own, and the guard refuses those.
const ASCII = " !\"#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~", HEX = "0123456789ABCDEF", B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
function forms(s) {
  let json = "", link = "", body = ""; const b = [], F = [];
  for (let j = 0; j < s.length; j++) { const ch = s[j]; json += ch === '"' || ch === "\\" ? "\\" + ch : ch; let c = s.charCodeAt(j); if (c > 0xd7ff && c < 0xdc00 && j + 1 < s.length) { json += s[j + 1]; c = 0x10000 + (c - 0xd800 << 10) + (s.charCodeAt(++j) - 0xdc00); }
    if (c < 0x80) b[b.length] = c; else if (c < 0x800) { b[b.length] = 0xc0 | c >> 6; b[b.length] = 0x80 | c & 63; } else if (c < 0x10000) { b[b.length] = 0xe0 | c >> 12; b[b.length] = 0x80 | c >> 6 & 63; b[b.length] = 0x80 | c & 63; } else { b[b.length] = 0xf0 | c >> 18; b[b.length] = 0x80 | c >> 12 & 63; b[b.length] = 0x80 | c >> 6 & 63; b[b.length] = 0x80 | c & 63; } }
  for (let j = 0; j < b.length; j++) { const c = b[j], ch = c < 127 ? ASCII[c - 32] : "", hex = "%" + HEX[c >> 4] + HEX[c & 15], plain = (c > 47 && c < 58) || (c > 64 && c < 91) || (c > 96 && c < 123) || c === 42 || c === 45 || c === 46 || c === 95; link += plain || c === 33 || c === 126 || c === 39 || c === 40 || c === 41 ? ch : hex; body += plain ? ch : c === 32 ? "+" : hex; }
  F[0] = json; F[1] = link; F[2] = body; for (let o = 0; o < 3; o++) { let e = "", bits = 0, have = 0; for (let j = -o; j < b.length; j++) { bits = (bits << 8 | (j < 0 ? 0 : b[j])) & 0xffff; have += 8; while (have > 5) { have -= 6; e += B64[bits >> have & 63]; } } F[3 + o] = e.slice(o === 0 ? 0 : o + 1); } return F;
}
// What to look for. A value of four or more characters is found anywhere in a text, also when up to three letters are still missing at its end, as in a copy that was saved while somebody was typing. A shorter one only when it is the whole text.
function sought(look) {
  const R = { list: [], longest: 0 }, S = []; let boxes = ""; const add = (full, key, whole, own) => { for (let i = 0; i < R.list.length; i++) if (R.list[i].full === full && R.list[i].whole === whole) return; R.list[R.list.length] = { full, key, whole, own }; if (full.length > R.longest) R.longest = full.length; };
  for (let i = 0; i < look.values.length; i++) { const s = look.values[i]; if (typeof s !== "string" || s === "") continue; S[S.length] = s; let a = 0, z = s.length; while (a < z && s[a] === " ") a++; while (z > a && s[z - 1] === " ") z--; if (z > a) S[S.length] = s.slice(a, z); if (s.length === 1) boxes += s; } if (boxes.length > 1) S[S.length] = boxes; // a PIN with one box for each digit
  for (let i = 0; i < S.length; i++) { const s = S[i]; let digits = true; for (let j = 0; j < s.length; j++) if (s[j] < "0" || s[j] > "9") digits = false; if (digits) add("" + +s, "", true, false); if (s.length < 4) { add(s, "", true, true); continue; } // as a number, 0415 is 415
    const short = s.slice(0, s.length > 7 ? s.length - 3 : 4); add(s, short, false, true); const a = forms(s), b = forms(short); for (let q = 0; q < a.length; q++) { let k = 0; while (k < b[q].length && b[q][k] === a[q][k]) k++; if (a[q].length > 3) add(a[q], a[q].slice(0, k > 3 ? k : a[q].length), false, false); } } return R;
}
// The gate: everything that a step found goes through here before it leaves the page, also names, keys and types. All texts are searched as one long text, because under the guard every call is expensive. The guard also refuses f[k] inside "for (k in f)", so the names are collected first.
function gate(out, lists, K) {
  if (K.list.length === 0) return; const E = "\u0000", X = "\u0001", T = [], N = [], P = [], hit = [];
  for (let i = 0; i < out.length; i++) { const r = out[i], f = r[4]; T[T.length] = r[2]; T[T.length] = r[3]; const ks = N[i] = []; for (const k in f) ks[ks.length] = k; for (let z = 0; z < ks.length; z++) { const x = f[ks[z]]; T[T.length] = ks[z]; if (x instanceof Array) { let run = ""; for (let j = 0; j < x.length; j++) { T[T.length] = "" + x[j]; run += typeof x[j] === "number" ? ASCII[x[j] - 32] || "" : x[j]; } T[T.length] = run; } else T[T.length] = "" + x; } } // run: a list of single letters or of their codes, read as one text
  for (let i = 0; i < lists.length; i++) T[T.length] = lists[i][1]; for (let i = 0, p = 1; i < T.length; i++) { P[i] = p; p += T[i].length + 1; hit[i] = T[i].length > 400; }
  const all = E + T.join(E) + E, H = { any: false }, find = (s, from) => { let i = 0; for (let a = all.indexOf(s); a >= 0; a = all.indexOf(s, a + 1)) { const b = a + from; while (i + 1 < P.length && P[i + 1] <= b) i++; hit[i] = true; H.any = true; } };
  for (let q = 0; q < K.list.length; q++) { const w = K.list[q]; if (w.whole) find(E + w.full + E, 1); else { find(w.key, 0); if (w.own) find(E + w.full.slice(0, 3), 1); } }
  for (let i = 0; i < T.length; i++) { if (!hit[i]) continue; const cut = T[i].length > 400 + K.longest, long = T[i].length > 400; let v = T[i];
    for (let q = 0; q < K.list.length; q++) { const w = K.list[q], s = w.full, n = s.length, m = v.length; if (v === s) { v = X; break; } if (w.whole) continue; if (w.own && m > 2 && m < n && s.slice(0, m) === v) { v = X; break; }
      let r = "", from = 0; for (let a = v.indexOf(w.key); a >= 0; a = v.indexOf(w.key, from)) { let b = w.key.length; while (b < n && s[b] === v[a + b]) b++; r += v.slice(from, a) + X; from = a + b; } if (from > 0) v = r + v.slice(from); }
    if (cut) v = v.slice(0, v.length > K.longest ? v.length - K.longest : 0); let w = ""; for (let a = 0; a < v.length; a++) w += v[a] === X ? LEFT_OUT : v[a]; v = w; T[i] = long && (cut || v.length > 400) ? v.slice(0, 400) + "…" : v; } // cut: a text that was cut off may end in half a password, so its end is dropped
  let t = 0; for (let i = 0; i < out.length; i++) { const r = out[i], f = r[4], g = {}; r[2] = T[t++]; r[3] = T[t++]; for (let z = 0; z < N[i].length; z++) { const x = f[N[i][z]]; let name = T[t++], y = x; if (name !== N[i][z]) while (name in g) name += "+"; if (x instanceof Array) { y = []; for (let j = 0; j < x.length; j++) { const w = T[t++]; y[j] = w === "" + x[j] ? x[j] : w; } if (T[t++].indexOf(LEFT_OUT) >= 0) y = LEFT_OUT; } else { const w = T[t++]; if (typeof x === "number" ? w !== "" + x : typeof x === "string") y = w; } g[name] = y; } r[4] = g; }
  for (let i = 0; i < lists.length; i++) lists[i] = [lists[i][0], T[t++], lists[i][2]];
}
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
function step(S, hosts, max, getters, real, ms, share, K) {
  const until = performance.now() + ms, H = table(hosts), UP = table(UPWARD.split(" ")), BOX = BOXES.split(" "), seen = new Set(S.seen), memo = notes(S.memo), once = notes(S.once), stack = S.stack.slice(), later = S.later.slice(), out = [], lists = [], C = { n: S.n, at: S.at }, rec = recOf(H, real);
  const look = v => {
    if (real && !real.has(v)) return null; let m = v, at = null;
    if (v instanceof Map) { m = [...v.values()]; at = [...v.keys()]; } else if (v instanceof Set) m = [...v];
    else if (!(v instanceof Array)) { const p = v.constructor; if (p !== Object && p !== undefined) return null; const vk = keysOf(v), first = vk[0]; m = []; at = []; let n = 0, bad = 0; for (let z = 0; z < vk.length && z < 20000; z++) { const y = v[vk[z]]; if (y !== null && typeof y === "object" && !(y instanceof Array)) { at[n] = vk[z]; m[n++] = y; } else if (++bad > 2) return null; } if (n === 0 || bad > n) return null; if (!(+first >= 0) && (n < 2 || (n < 4 && !likeOf(m[0], m[n - 1])))) return null; }
    return m.length === 0 || m.length > 20000 || !rec(m[0]) ? null : { m, at };
  };
  const list = v => { if (v === null || typeof v !== "object") return null; if (memo.has.has(v)) { let i = memo.keys.length - 1; while (memo.keys[i] !== v) i--; return memo.vals[i]; } const r = look(v); note(memo, v, r); return r; }; // many records point at the same surroundings: look at each only once
  const far = K.longest > 0 ? 401 + K.longest : 0; // with a password on the page, long texts are cut off by the gate, which has to see a little more of them
  const wrote = (v, key, f, depth) => { if (!once.has.has(v)) return false; let i = once.keys.length - 1; while (once.keys[i] !== v) i--; const w = once.vals[i]; if (w.depth > depth || w.room < 90 - f.n) return false; f.v[key] = w.where; f.n++; return true; }, mark = (v, key, f, depth, room) => { if (share) note(once, v, { depth, room, where: "same as " + key + " of record " + f.no }); };
  const flat = (o, pre, depth, f, kids) => {
    const ds = gpds(o), dk = keysOf(ds); for (let z = 0; z < dk.length; z++) {
      if (f.n > 89) break; const k = dk[z]; let v = ds[k].value; if (ds[k].get !== undefined) { if (!getters) continue; try { v = o[k]; } catch { continue; } } const t = typeof v, key = pre + k;
      if (t === "string") { f.v[key] = v.length <= 400 ? v : far > 0 ? v.slice(0, far) : v.slice(0, 400) + "…"; f.n++; } else if (t === "number" || t === "boolean") { f.v[key] = v; f.n++; }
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
  gate(out, lists, K); return { stack, later, at: C.at, seen, memo, once, n: C.n, out, lists, end: C.n >= max || (stack.length === 0 && (C.at >= later.length || C.at >= 4000)) };
}
function taken() { return { n: this.n, end: this.end, out: this.out, lists: this.lists }; }
function without() { const s = this.stack.slice(0, -1); return { stack: s, later: this.later, at: this.at, seen: this.seen, memo: this.memo, once: this.once, n: this.n, out: [], lists: [], end: s.length === 0 && this.at >= this.later.length }; } // leave out the one record the browser refuses to read. Written out, because the guard refuses {...this}
