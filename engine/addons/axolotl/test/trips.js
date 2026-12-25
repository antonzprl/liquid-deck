// Every trick and many whole trips with a clock of their own. node test/trips.js
const assert = require("assert"), Pet = require("../pet"), guy = require("../character"), Trips = require("../trips");
const kinds = [["volup", 0, 0], ["spotify", 1, 0], ["focus", 2, 0], ["newchat", 3, 0], ["voldown", 0, 1], ["empty", 1, 1], ["lamp", 2, 1], ["dictate", 3, 1], ["pet", 4, 1], ["usage5h", 4, 0]];
const keys = kinds.map(([kind, c, r]) => ({ ctx: kind, kind, c, r, icon: kind === "focus" ? "camera.fill" : "", tall: /^vol/.test(kind), movable: !/^vol|empty/.test(kind) }));
let t = 1e6, tick = null, on = new Map(), pressed = 0; const ids = new Set(), did = new Set();
const api = { keys: () => keys, every: (ms, f) => { tick = f; return () => { if (tick === f) tick = null; }; }, visit: (c, l, how) => { if (l) on.set(c, { l, how }); else on.delete(c); }, nudge() {}, press() { pressed++; } };
const trips = Trips({ api, guy: { draw: (c, id, ...a) => { ids.add(id); return guy.draw(c, id, ...a); } }, canvas: Pet.canvas, wear: () => "tophat", now: () => t }); trips.onTrick((n) => did.add(n));
function trip(want, f = () => {}) { let over = 0, n = 0, unseen = 0; assert(trips.start("pet", () => over++, want), "he can go"); assert(!trips.start("pet"), "only one trip at a time");
  while (trips.out && n++ < 5000) { t += 1000 / trips.FPS; if (tick) tick(); f(n); if (trips.out && ![...on.values()].some((v) => v.l.length)) unseen++; else unseen = 0; assert(unseen < 30, "nobody sees him for too long: " + JSON.stringify(trips.where())); }
  assert.equal(over, 1); for (let i = 0; i < 20 && tick; i++) { t += 70; tick(); } assert.equal(on.size, 0, "nothing stays behind"); return n / trips.FPS; }
const T = Object.keys(trips.TRICKS); for (const w of T) { trip(w); assert(did.has(w), "never did " + w); }
const len = []; for (let i = 0; i < 150; i++) len.push(trip()); len.sort((a, b) => a - b); assert(len.at(-1) < 60, "too long: " + len.at(-1));
for (let i = 5; i < 600; i += 23) { trip(null, (n) => { if (n === i) trips.finish(true); }); trip(null, (n) => { if (n === i) keys.forEach((k) => trips.touched(k.ctx)); }); }
// pressed somewhere else: he runs there. Called home: he runs home. Let out by hand: more visits
{ let came = 0; for (let i = 0; i < 60; i++) for (const to of ["lamp", "voldown", "empty", "usage5h"]) { const want = to === "voldown" ? "volup" : to; let hit = false, at = 0; trip(null, (n) => { const w = trips.where(); if (n === 40 + i * 3 && w) { trips.touched(to); at = n; } if (at && w && w.on === want) hit = true; }); if (hit) came++; } assert(came > 200, "he came: " + came); }
{ const back = []; for (let i = 10; i < 500; i += 9) { let at = 0, n1 = 0; trip(null, (n) => { n1 = n; if (n === i) { at = n; trips.back(); } }); if (at) back.push((n1 - at) / trips.FPS); } assert(Math.max(...back) < 6, "home too slowly: " + Math.max(...back)); }
{ let n = 0, all = 0; for (let i = 0; i < 40; i++) { n = 0; let was = ""; assert(trips.start("pet", () => {}, null, true)); let g = 0; while (trips.out && g++ < 5000) { t += 1000 / trips.FPS; if (tick) tick(); const w = trips.where(); if (w && w.on !== was) { was = w.on; n++; } } for (let j = 0; j < 20 && tick; j++) { t += 70; tick(); } assert(n >= 4, "visits " + n); all = Math.max(all, g / trips.FPS); } assert(all < 90, "too long: " + all); }
{ trips.start("pet", () => {}); for (let i = 0; i < 3000 && trips.out; i++) { t += 1000 / trips.FPS; if (tick) tick(); if (i % 5 === 0) trips.touched(keys[(i / 5) % keys.length].ctx); } assert(!trips.out, "he gets home although someone keeps pressing"); for (let i = 0; i < 20 && tick; i++) { t += 70; tick(); } assert.equal(on.size, 0); }
for (const id of ids) assert(id.endsWith("_") || guy.has(id), "no picture for " + id);
console.log(`trips: ok, ${T.length} tricks, ${ids.size} poses, ${len[75].toFixed(0)} s in the middle, ${len.at(-1).toFixed(0)} s the longest`);
