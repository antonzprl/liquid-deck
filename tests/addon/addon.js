// A made-up add-on for the tests: a square that leaves its key and goes over all the others, in front of what is there or behind it.
const path = require("path");
const square = (r, g, b, x, y) => { const p = Buffer.alloc(48 * 48 * 4); for (let j = y; j < y + 16; j++) for (let i = x; i < x + 16; i++) p.set([r, g, b, 255], (j * 48 + i) * 4); return { t: "px", n: 48, d: p.toString("base64"), x: 0, y: 0, w: 144, h: 144 }; };
module.exports = (api) => {
  const mine = new Set(), hook = { events: [["Stop", "stop"]], file: path.join(api.data, "claude", "sample.sh"), text: "#!/bin/sh\nexit 0\n" }; let heard = 0, end = null;
  const draw = () => mine.forEach((c) => api.draw(c, [square(255, 0, 0, 16, 16)]));
  const home = () => { if (end) end(); end = null; api.keys().forEach((k) => api.visit(k.ctx, null)); };
  return {
    appear(ctx) { mine.add(ctx); draw(); }, disappear(ctx) { mine.delete(ctx); }, run: draw,
    press() { api.log("press"); api.log("now " + Object.entries(api.now()).map(([k, v]) => k + "=" + typeof v).join(" ")); if (!end) { let n = 0; const step = () => { n++; api.keys().forEach((k) => { if (!k.own) api.visit(k.ctx, [square(0, 255, 0, 16, 28)], { move: k.movable ? { dy: -20 - n % 2, sx: 0.7, sy: 0.7 } : null, under: k.c === 0 }); }); }; end = api.every(125, step); step(); } },
    touched() { api.log("touched"); },
    hold() { api.log("hold"); home(); },
    heard([what]) { heard++; if (what === "home") home(); if (what === "broken") throw new Error("PRIVATE"); api.changed(); },
    switch(on) { api.claude.hook(hook, on); },
    tell: () => ({ on: api.claude.hooked(hook.events, hook.file), found: true, rows: [["Heard", String(heard)]] }),
  };
};
