// Diagnostics: keep the last log lines and show them on screen if the game crashes (instead of a bare alert).
(function () {
  const t0 = Date.now(), lines = [];
  const add = (s) => { lines.push(((Date.now() - t0) / 1000).toFixed(1) + "s  " + String(s).slice(0, 140)); if (lines.length > 14) lines.shift(); };
  for (const k of ["log", "warn", "error"]) { const o = console[k].bind(console); console[k] = function () { try { add(Array.from(arguments).join(" ")); } catch (e) {} o.apply(null, arguments); }; }
  window.addEventListener("error", (e) => add("JS: " + e.message));
  let gpu = "?";
  try {
    const c = document.createElement("canvas"); c.width = c.height = 1;
    const g = c.getContext("webgl2"); const ext = g && g.getExtension("WEBGL_debug_renderer_info");
    gpu = g ? (ext ? g.getParameter(ext.UNMASKED_RENDERER_WEBGL) : g.getParameter(g.RENDERER)) + " | maxTex " + g.getParameter(g.MAX_TEXTURE_SIZE) + " | s3tc " + !!g.getExtension("WEBGL_compressed_texture_s3tc") : "brak WebGL2";
    const l = g && g.getExtension("WEBGL_lose_context"); if (l) l.loseContext();
  } catch (e) { gpu = "err " + e.message; }
  // poziom grafiki: ?gfx= w adresie albo zapamiętany po awarii (0 wysoka, 1 bezpieczna, 2 minimalna)
  let gfx = 1;
  try { const q = new URLSearchParams(location.search).get("gfx"); gfx = q !== null ? (parseInt(q) || 0) : parseInt(sessionStorage.getItem("bnp_gfx") || "1"); } catch (e) {}
  window.alert = function (msg) {
    if (/context lost/i.test(String(msg)) && gfx < 2) {
      try { sessionStorage.setItem("bnp_gfx", String(gfx + 1)); } catch (e) {}
      const w = document.createElement("div");
      w.style.cssText = "position:fixed;inset:0;display:flex;align-items:center;justify-content:center;background:#140b05;color:#ffd84d;font:600 44px/1.3 sans-serif;text-align:center;z-index:99999";
      w.textContent = "Grafika była za ciężka dla tej konsoli.\nUruchamiam lżejszy tryb grafiki…";
      w.style.whiteSpace = "pre-line"; document.body.appendChild(w);
      const u = new URL(location.href); u.searchParams.delete("gfx"); u.searchParams.set("r", Date.now());
      setTimeout(() => location.replace(u.toString()), 1800);
      return;
    }
    const d = document.createElement("pre");
    d.style.cssText = "position:fixed;inset:0;margin:0;padding:40px;background:#200;color:#fff;font:22px/1.35 monospace;z-index:99999;white-space:pre-wrap";
    d.textContent = "BŁĄD: " + msg + "\n(tryb grafiki: " + gfx + ")\n\nZrób zdjęcie tego ekranu i wyślij Claude.\n\nGPU: " + gpu + "\nEkran: " + innerWidth + "x" + innerHeight + " dpr " + (window.devicePixelRatio || 1) + "\nPamięć JS: " + ((performance.memory && Math.round(performance.memory.usedJSHeapSize / 1e6)) || "?") + " MB\n\nOstatnie komunikaty:\n" + lines.join("\n");
    document.body.appendChild(d);
  };
})();
// Xbox Edge: deliver gamepad to the page (B no longer navigates back)
try { if ("gamepadInputEmulation" in navigator) navigator.gamepadInputEmulation = "gamepad"; } catch (e) {}
// Xbox: keep the drawing buffer at most ~1920 px wide (saves GPU memory, avoids "WebGL context lost").
try {
  const pd = Object.getOwnPropertyDescriptor(Window.prototype, "devicePixelRatio") || Object.getOwnPropertyDescriptor(window, "devicePixelRatio");
  const real = () => (pd && pd.get ? pd.get.call(window) : 1) || 1;
  Object.defineProperty(window, "devicePixelRatio", { configurable: true, get: () => Math.min(real(), 1920 / Math.max(1, window.innerWidth)) });
} catch (e) {}
// Large engine files are split into parts (hosting limit); stitch them back on fetch.
(function () {
  const BUILD = "20261219c"; // change on every release so Edge never mixes old and new parts
  const SPLIT = {"index.wasm": 2, "index.pck": 2};
  const of = window.fetch.bind(window);
  window.fetch = async function (u, o) {
    const s = (typeof u === "string") ? u : (u && u.url) || "";
    const base = s.split("?")[0];
    const name = base.split("/").pop();
    if (SPLIT[name]) {
      const parts = await Promise.all(Array.from({length: SPLIT[name]}, (_, i) => of(base.replace(/[^/]*$/, "") + name.split(".").pop() + "_part" + i + ".wasm?b=" + BUILD).then(r => { if (!r.ok) throw new Error("part " + i); return r.arrayBuffer(); })));
      const type = name.endsWith(".wasm") ? "application/wasm" : "application/octet-stream";
      const blob = new Blob(parts, {type});
      return new Response(blob, {status: 200, headers: {"Content-Type": type, "Content-Length": String(blob.size)}});
    }
    return of(u, o);
  };
})();
