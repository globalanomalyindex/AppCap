// PROTOTYPE, throwaway. Starts a separate Chrome with an empty temporary profile and talks to it over the DevTools protocol.
import { spawn } from "node:child_process"; import { mkdtempSync, readFileSync, rmSync } from "node:fs"; import { tmpdir } from "node:os"; import { join } from "node:path";
export const sleep = ms => new Promise(r => setTimeout(r, ms));
export async function launch() {
  const dir = mkdtempSync(join(process.env.UNI_TMP || tmpdir(), "prof-"));
  const p = spawn("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", ["--headless=new", "--remote-debugging-port=0", `--user-data-dir=${dir}`, "--no-first-run", "--no-default-browser-check", "--disable-sync", "--disable-extensions", "--window-size=1440,900", "--use-mock-keychain", "about:blank"], { stdio: "ignore" });
  let port; for (let i = 0; i < 100 && !port; i++) { await sleep(100); try { port = readFileSync(join(dir, "DevToolsActivePort"), "utf8").split("\n")[0]; } catch {} }
  if (!port) throw new Error("Chrome did not start");
  const close = async () => { p.kill(); await sleep(600); try { rmSync(dir, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 }); } catch {} };
  return { port, close, pid: p.pid };
}
export async function page(port, url) {
  const t = await (await fetch(`http://127.0.0.1:${port}/json/new?${encodeURIComponent("about:blank")}`, { method: "PUT" })).json();
  const ws = new WebSocket(t.webSocketDebuggerUrl); await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
  let n = 0; const wait = new Map(), on = [];
  ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id) { const w = wait.get(m.id); wait.delete(m.id); m.error ? w[1](new Error(m.error.message)) : w[0](m.result); } else on.forEach(f => f(m)); };
  const send = (method, params = {}) => new Promise((r, j) => { const id = ++n; wait.set(id, [r, j]); ws.send(JSON.stringify({ id, method, params })); });
  const go = async u => { let done; const f = m => m.method === "Page.loadEventFired" && done && done(); on.push(f); const w = new Promise(r => done = r); await send("Page.navigate", { url: u }); await Promise.race([w, sleep(25000)]); };
  await send("Page.enable"); await send("Runtime.enable"); if (url) await go(url);
  const run = async (expression, o = {}) => { const r = await send("Runtime.evaluate", { expression, returnByValue: true, awaitPromise: true, ...o }); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text); return r.result.value; };
  const key = async (k, code) => { for (const type of ["keyDown", "keyUp"]) await send("Input.dispatchKeyEvent", { type, key: k, code: code || "Key" + k.toUpperCase(), text: type === "keyDown" && k.length === 1 ? k : undefined, windowsVirtualKeyCode: k.length === 1 ? k.toUpperCase().charCodeAt(0) : { Escape: 27, Enter: 13 }[k] }); };
  const mouse = (type, x, y, more = {}) => send("Input.dispatchMouseEvent", { type, x, y, button: "left", buttons: type === "mouseReleased" ? 0 : 1, clickCount: 1, ...more });
  const drag = async (x1, y1, x2, y2) => { await send("Input.dispatchMouseEvent", { type: "mouseMoved", x: x1, y: y1 }); await mouse("mousePressed", x1, y1); for (let i = 1; i <= 6; i++) { await mouse("mouseMoved", x1 + (x2 - x1) * i / 6, y1 + (y2 - y1) * i / 6); await sleep(15); } await mouse("mouseReleased", x2, y2); };
  const click = async (x, y, n = 1) => { await send("Input.dispatchMouseEvent", { type: "mouseMoved", x, y }); await mouse("mousePressed", x, y, { clickCount: n }); await mouse("mouseReleased", x, y, { clickCount: n }); };
  const shot = async f => { const { writeFileSync } = await import("node:fs"); writeFileSync(f, Buffer.from((await send("Page.captureScreenshot", { format: "png" })).data, "base64")); };
  return { send, run, go, key, drag, click, shot, type: text => send("Input.insertText", { text }), close: () => ws.close() };
}
