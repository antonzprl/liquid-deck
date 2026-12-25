// Add-ons: buttons of your own that live in your data folder, so they stay with every version of the app. The few in `ours` (engine/addons) come with it.
//   addons/NAME/addon.json   { "id", "name", "api": 1, "buttons": [{ "id", "name", "icon", "detail", "press", "hold", "words", "face": "own" }], "switch": { "name", "note", "needs", "missing", "do" }, "options": [{ "id", "name", "note" }] }
//   addons/NAME/addon.js     module.exports = (api) => ({ appear(ctx, button), disappear(ctx), press(ctx), hold(ctx), touched(ctx), heard([...]), run(), switch(on), option(id, on), tell() })
// Everything in there is optional. tell() is what the window shows: { on, found, rows: [[name, value]], options: { id: true }, note }. The app reads addon.json by itself (AddOns.swift).
// What an add-on gets is `api` below. It is a promise: only add to it, never change or remove something, or add-ons break with the next version.
const fs = require("fs"), path = require("path");
const API = 1;

/// make(id, folder) is the api for one of them
module.exports = ({ dir, ours, notes, log, make }) => {
  const all = new Map(), mine = new Map();        // id -> { id, run }, ctx -> the add-on whose button it is
  /// details only go into the add-on's own folder: the app's log can end up in a public report, so it doesn't even say what it is called
  const note = (folder, e) => { try { const f = folder.startsWith(ours + path.sep) ? path.join(notes, path.basename(folder) + "-log.txt") : path.join(folder, "log.txt"), old = fs.existsSync(f) && fs.statSync(f).size < 1e5 ? fs.readFileSync(f, "utf8") : ""; fs.writeFileSync(f, old + new Date().toISOString() + " " + (e && e.stack || e) + "\n"); } catch {} };
  function guard(a, f) { try { return f(); } catch (e) { note(a.folder, e); if (!a.failed) { a.failed = true; log(a.no + ": a mistake, see log.txt in its folder"); } } }
  const list = (d) => { try { return fs.readdirSync(d).sort().map((n) => path.join(d, n)); } catch { return []; } };
  let count = 0, given = 0;
  for (const folder of [...list(dir), ...list(ours)]) {          // yours first: one with the same id takes the place of ours
    const file = path.join(folder, "addon.json"), mineToo = folder.startsWith(ours + path.sep); if (!fs.existsSync(file) || (mineToo && all.has(path.basename(folder)))) continue;
    const a = { id: "?", no: mineToo ? "built-in add-on " + ++given : "add-on " + ++count, folder, run: null, stops: new Set() };
    guard(a, () => {
      const m = JSON.parse(fs.readFileSync(file, "utf8")); if (!/^[a-z0-9-]{2,30}$/.test(m.id || "") || all.has(m.id)) throw new Error("its id is missing, taken or has other characters than a-z, 0-9 and -"); a.id = m.id;
      if (!(m.api <= API)) { log(a.no + ": made for a newer version of Liquid Deck"); return; }
      const every = (ms, f) => { const t = setInterval(() => guard(a, f), ms), end = () => { clearInterval(t); a.stops.delete(end); }; a.stops.add(end); return end; };
      a.run = require(path.join(folder, "addon.js"))({ version: API, folder, every, log: (s) => note(folder, s), ...make(a) }); all.set(a.id, a); log(a.no + ": ready");
    });
  }
  const call = (a, what, ...args) => (a && a.run && typeof a.run[what] === "function" ? guard(a, () => a.run[what](...args)) : undefined);
  return {
    has: (ctx) => mine.has(ctx), call: (id, what, ...args) => call(all.get(id), what, ...args), each: (what, ...args) => all.forEach((a) => call(a, what, ...args)), on: (ctx, what, ...args) => call(mine.get(ctx), what, ctx, ...args),
    appear(ctx, action) { const [, id, button] = action.split(":"), a = all.get(id); if (!a) return false; mine.set(ctx, a); call(a, "appear", ctx, button); return true; },
    disappear(ctx) { const a = mine.get(ctx); if (a) { mine.delete(ctx); call(a, "disappear", ctx); } },
    tell: () => Object.fromEntries([...all.values()].map((a) => [a.id, call(a, "tell") || {}])),
  };
};
