// Axolotl, an add-on for Liquid Deck: a small axolotl that shows what Claude Code is doing, and leaves its key now and then.
// Liquid Deck loads this file from its data folder (addons/axolotl) and hands over `api`, see engine/src/addons.js there.
const path = require("path"), Pet = require("./pet"), guy = require("./character"), { events, known, text } = require("./hooks");

module.exports = (api) => {
  const hook = { events, text, file: path.join(api.data, "claude", "axolotl.sh"), more: { timeout: 5 } }, on = () => api.claude.hooked(events.filter((e) => !e[2]), hook.file);          // the newer events don't count, or an update of Claude Code would look like switched off
  let hears = on(); if (hears) api.claude.rehook(hook);           // a new version of him may want to hear more
  const mac = () => { const n = api.now(); return n.dictating ? "listening" : n.focus ? "focus" : n.music ? "tunes" : ""; };
  let pet = null; const trips = require("./trips")({ api, guy, canvas: Pet.canvas, wear: () => pet.outfit(), log: api.log });
  pet = Pet({ file: path.join(__dirname, "character.js"), data: api.data, conf: api.conf, log: api.log, show: api.draw, nudge: api.nudge, used: () => api.now().used, seen: () => api.now().front, mac, trips });
  pet.tell(api.changed);
  return {
    appear: (ctx) => pet.add(ctx), disappear: (ctx) => pet.remove(ctx), run: () => pet.run(), hold: (ctx) => pet.hold(ctx),
    touched(ctx) { if (trips.out) return trips.touched(ctx); const all = api.keys(), k = all.find((n) => n.ctx === ctx), h = all.find((n) => pet.keys.has(n.ctx)); if (k && h && !pet.keys.has(ctx)) pet.noticed(k, h); },
    press(ctx) {               // opens what he works for: the Claude app, your terminal or your editor
      const app = pet.app(); if (!pet.press(ctx)) return; api.looked();
      const claude = () => api.openClaude((ok) => { if (!ok) api.error(ctx); }); if (app) api.open(app, (ok) => { if (!ok) claude(); }); else claude();
    },
    heard: ([ev, id, kind, app, agent]) => (ev === "leave" ? pet.leave(id) : hears && pet.heard(ev, id, kind, app, agent)),       // leave: only in tests, `hear axolotl leave push`
    option(name, on) { if (name === "stay") { if (on && trips.out) trips.back(); pet.stay(on); } },
    switch(want) {               // a Claude Code that runs already may still call the script after it is switched off
      api.claude.hook(want ? { ...hook, events: known(api.claude.version()) } : hook, !!want);
      hears = on(); if (!hears) pet.forget();
    },
    tell() {                     // settings.json can be repaired or put back while we run
      const n = pet.count(), o = on(); if (o && !hears) { hears = true; api.claude.rehook(hook); }
      return { on: o, found: api.claude.found(), options: { stay: pet.stays() }, rows: [...(o ? [["Finished Today", String(n.tasks)]] : []), ["Surprises Seen", `${n.seen} of ${n.of}`], ["Tricks With Other Buttons", `${n.tricks} of ${Object.keys(trips.TRICKS).length}`]] };
    },
  };
};
