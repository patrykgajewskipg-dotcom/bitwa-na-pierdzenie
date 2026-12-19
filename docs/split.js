// Xbox Edge: deliver gamepad to the page (B no longer navigates back)
try { if ("gamepadInputEmulation" in navigator) navigator.gamepadInputEmulation = "gamepad"; } catch (e) {}
// Large engine files are split into parts (hosting limit); stitch them back on fetch.
(function () {
  const SPLIT = {"index.wasm": 2, "index.pck": 3};
  const of = window.fetch.bind(window);
  window.fetch = async function (u, o) {
    const s = (typeof u === "string") ? u : (u && u.url) || "";
    const base = s.split("?")[0];
    const name = base.split("/").pop();
    if (SPLIT[name]) {
      const parts = await Promise.all(Array.from({length: SPLIT[name]}, (_, i) => of(base.replace(/[^/]*$/, "") + name.split(".").pop() + "_part" + i + ".wasm").then(r => { if (!r.ok) throw new Error("part " + i); return r.arrayBuffer(); })));
      const type = name.endsWith(".wasm") ? "application/wasm" : "application/octet-stream";
      const blob = new Blob(parts, {type});
      return new Response(blob, {status: 200, headers: {"Content-Type": type, "Content-Length": String(blob.size)}});
    }
    return of(u, o);
  };
})();
