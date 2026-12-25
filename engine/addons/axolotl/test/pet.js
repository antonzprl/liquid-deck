// What the Agent Pet shows, with made-up steps of Claude Code and a clock of its own. node pet.js <test folder>
const fs = require("fs"), path = require("path"), assert = require("assert"), Pet = require("../pet"), guy = require("./character");
const D = path.join(process.argv[2], "pet-alone"); fs.rmSync(D, { recursive: true, force: true });
let t = new Date(2026, 5, 10, 15, 5).getTime(), shown = 0, nudged = 0, limit = 0, front = false, around = ""; const conf = { calm: false, dark: false };
const make = (file = path.join(__dirname, "character.js")) => Pet({ file, data: D, conf, log: () => {}, show: () => shown++, nudge: () => nudged++, used: () => limit, seen: () => front, mac: () => around, now: () => t, random: () => 0.4 });
const p = make(), at = (sec = 0) => { t += sec * 1000; p.tick(); return p.state(); }, say = (ev, kind = "", id = "one", agent = "", app = "com.example.term") => p.heard(ev, id, kind, app, agent);
const is = (want, sec = 0, why = "") => assert.equal(at(sec), want, why || want);
p.keys.add("k"); is("rest"); assert(shown > 0);
// one task from the beginning to the end
say("hello"); is("hello"); say("prompt"); is("thinking"); say("tool", "reading"); is("reading", 2);
say("done"); is("reading", 1, "a quick step stays long enough to be seen"); is("thinking", 4);
say("tool", "command"); is("command", 2); is("command", 900, "a long command"); say("broke"); is("failed"); is("thinking", 4);
say("tool", "testing"); say("asks"); is("needs"); assert(nudged > 0); is("needs", 1000, "it goes on asking"); say("done"); assert.notEqual(at(), "needs");
say("stop"); is("finished"); is("ready", 9, "done and nobody looked"); assert.equal(p.count().tasks, 1);
assert.equal(p.press(), true); is("highfive"); is("rest", 3); p.press(); is("poke"); is("rest", 3); assert.equal(p.app(), "com.example.term");
// several at once: who needs you comes first
say("prompt", "", "two", "", "com.example.editor"); say("tool", "writing", "two", "", "com.example.editor"); say("prompt"); say("asks", "", "two", "", "com.example.editor"); say("tool", "reading"); is("needs"); assert.equal(p.app(), "com.example.editor");
say("stopped", "", "two"); is("stopped"); is("reading", 7); say("stop"); is("finished"); is("ready", 9); front = true; is("rest", 1, "you are in Claude, so you saw it"); front = false;
// subagents
say("prompt"); say("tool", "agents"); say("agent", "", "one", "a"); say("agent", "", "one", "b"); say("done"); say("tool", "writing", "one", "a"); is("agents", 5); assert.equal(guy.last.n, 2);
say("agentend", "", "one", "a"); say("stop"); is("agents", 9, "one still works after the answer"); say("agentend", "", "one", "b"); is("rest", 9); assert.equal(p.count().tasks, 2);
// long, tired, squeezed, out of limit
say("prompt"); say("squeeze"); is("compact", 2); say("tool", "reading"); say("done"); for (let i = 0; i < 3; i++) { at(500); say("tool", "reading"); say("done"); } const seen = new Set(); limit = 93; for (let i = 0; i < 60; i++) seen.add(at(1)); assert(seen.has("long") && seen.has("tired") && seen.has("thinking"), [...seen].join());
say("fail", "limit"); is("empty", 1); limit = 0; assert.notEqual(at(16 * 60), "empty"); say("prompt"); is("thinking"); say("fail"); is("failed", 1);
// what goes on on this Mac shows while Claude Code rests, and never instead of its work
at(10); front = true; at(1); front = false; around = "tunes"; const heard = new Set(); for (let i = 0; i < 400; i++) heard.add(at(1)); assert(heard.has("tunes") && heard.has("jump") | heard.has("stand") && !heard.has("rest"));
around = "focus"; for (let i = 0; i < 400; i++) is("focus", 1, "no surprises while you concentrate"); around = "listening"; is("listening"); say("prompt"); say("tool", "python"); is("python", 2); say("stop"); is("finished"); is("listening", 9); around = ""; is("ready"); front = true; at(1); front = false;
const day = make(); let best = []; for (let i = p.count().tasks + 1; i <= 50; i++) { say("prompt"); at(2); say("stop"); best.push([p.count().tasks, at()]); at(13); } assert.deepEqual(best.filter((b) => b[1] !== "finished"), [[10, "trophy"], [20, "trophy"], [25, "medal"], [30, "trophy"], [40, "trophy"], [50, "statue"]]);
// nobody may look busy forever: a session that was killed never says goodbye
say("prompt"); is("thinking", 2); assert(["asleep", "rest", "stand", "jump"].includes(at(11 * 60))); say("tool", "command"); say("asks"); is("needs", 60); assert.notEqual(at(3 * 3600), "needs"); say("end"); say("nonsense"); say("tool", "x", ""); p.heard();
say("prompt"); say("stop"); say("end"); is("finished", 1, "a session that ends right after its answer"); is("ready", 9);
// what he wears: what just happened comes first, and what is over soon before what lasts
{ const wears = (want, sec = 0, why = "") => { at(sec); assert.equal(guy.last.outfit, want, why || String(want)); }, done = (n) => { for (let i = 0; i < n; i++) { say("prompt"); say("stop"); } };
  at(3 * 60); t = new Date(2026, 5, 11, 15, 0).getTime(); wears(null, 1, "a new day begins without anything"); assert.equal(p.count().tasks, 0);
  done(4); wears(null); done(1); wears("halo", 1, "five tasks and nothing broke"); around = "tunes"; wears("headphones", 1); around = ""; wears("halo", 1);
  say("prompt"); say("tool", "command"); say("broke"); wears("bandage", 1); wears("duck", 30, "still at it: it looks for the mistake"); wears(null, 170, "over, and no halo any more today");
  for (let i = 0; i < 8; i++) { say("tool", "reading"); say("done"); } wears("glasses", 1); wears(null, 301); say("tool", "command"); wears("sweatband", 200, "ten minutes"); say("stop"); wears(null, 1);
  say("prompt"); say("tool", "command"); say("broke"); say("stop"); wears("bandage", 60, "nobody fixes it now"); at(150); done(3); assert.equal(p.count().tasks, 10); wears("crown", 1); assert.equal(make().count().tasks, 10, "remembered"); done(15); wears("chain", 1);
  t = new Date(2026, 5, 11, 23, 30).getTime(); wears("chain", 1); t = new Date(2026, 5, 12, 23, 30).getTime(); wears("nightcap", 1, "a new day"); say("prompt"); wears("hoodie", 1, "still at work"); say("stop"); wears("nightcap", 1); say("prompt"); say("fail"); wears("bandage", 1); at(200); at(3600); done(1); at(9); }
// a question stays until the one who asked goes on
{ const q = make(), ev = (e, k = "", a = "") => { q.heard(e, "x", k, "com.example.term", a); q.tick(); return q.state(); }; q.keys.add("k"); t += 60e3;
  ev("prompt"); ev("agent", "", "a"); ev("agent", "", "b"); assert.equal(ev("asks"), "needs"); assert.equal(ev("tool", "reading", "a"), "needs", "a step of a subagent answers nothing"); assert.notEqual(ev("done"), "needs");
  assert.equal(ev("asks", "", "a"), "needs"); ev("asks", "note"); assert.equal(ev("tool", "reading", "b"), "needs"); assert.equal(ev("stop"), "needs", "the main one is done, a subagent still asks"); assert.notEqual(ev("done", "", "a"), "needs", "answered, and the message about it left nothing");
  ev("asks", "", "b"); assert.notEqual(ev("agentend", "", "b"), "needs"); ev("prompt"); ev("asks"); q.forget(); assert(!["needs", "thinking"].includes(q.state()), "switched off"); q.keys.clear(); q.run(); }
// several tools at once, and a question only a message told about
{ const q = make(), ev = (e, k = "", a = "", sec = 0) => { t += sec * 1000; q.heard(e, "x", k, "com.example.term", a); q.tick(); return q.state(); }; q.keys.add("k"); t += 60e3;
  ev("prompt"); ev("tool", "web"); ev("asks", "web"); assert.equal(ev("tool", "reading"), "needs", "sent together"); assert.equal(ev("done", "reading"), "needs", "the other tool answers nothing"); assert.notEqual(ev("done", "web"), "needs");
  ev("tool", "web"); ev("asks", "web"); assert.notEqual(ev("tool", "reading", "", 3), "needs", "refused, and it goes on");
  ev("agent", "", "a"); ev("tool", "web", "a"); ev("asks", "web", "a"); assert.equal(ev("done", "reading", "a"), "needs"); ev("asks", "note"); assert.notEqual(ev("done", "web", "a"), "needs");
  ev("tool", "plug", "a"); assert.equal(ev("asks", "note"), "needs"); assert.notEqual(ev("done", "plug", "a"), "needs", "a dialog of a subagent, known only from the message");
  ev("stop"); ev("asks", "web", "a"); ev("asks", "note"); ev("done", "web", "a"); ev("agentend", "", "a"); assert.notEqual(q.state(), "needs"); ev("prompt"); assert.equal(ev("asks", "note"), "needs"); assert.notEqual(ev("stop"), "needs"); q.keys.clear(); q.run(); }
// two of them on a page, and the button of a trip that goes away
{ const seen = {}, calls = [], tr = { out: false, home: "", start(c) { this.out = true; this.home = c; return true; }, finish(...a) { calls.push(a); this.out = false; }, back() {}, onTrick() {} };
  const q = Pet({ file: path.join(__dirname, "character.js"), data: D + "-two", conf, log: () => {}, show: (k, l) => seen[k] = l[0].d, nudge: () => {}, used: () => 0, seen: () => false, now: () => t, random: () => 0.9, trips: tr });
  q.keys.add("a"); q.keys.add("b"); q.tick(); assert.equal(seen.a, seen.b); q.hold("b"); assert.equal(tr.home, "b", "the one you hold leaves"); assert.notEqual(seen.a, seen.b, "the sign hangs only there");
  q.remove("a"); assert(tr.out); q.remove("b"); assert.deepEqual(calls, [[true, true]], "its button is gone, so the trip ends"); }
// kept in its key: neither by itself nor by hand
{ let asked = 0; const q = Pet({ file: path.join(__dirname, "character.js"), data: D + "-stay", conf, log: () => {}, show: () => {}, nudge: () => {}, used: () => 0, seen: () => false, now: () => t, random: () => 0, trips: { out: false, start: () => { asked++; return true; }, finish() {}, back() {}, onTrick() {} } });
  q.keys.add("k"); q.stay(true); assert(q.stays()); q.hold(); assert.equal(q.state(), "petted"); for (let i = 0; i < 300; i++) { t += 5000; q.tick(); } assert.equal(asked, 0, "it stays"); q.stay(false); q.hold(); assert.equal(asked, 1, "and may leave again"); }
// touching him
p.press(); is("highfive"); assert.equal(p.press(), false, "only the first press opens something"); is("petted"); p.press(); is("giggle"); p.press(); p.press(); is("dizzy"); for (let i = 0; i < 5; i++) { at(.5); assert.equal(p.press(), false); } is("hides"); at(6); assert.equal(p.press(), true); is("poke"); p.hold(); is("petted"); at(5);
// alone: moments now and then, remembered once, and nothing while the deck is dark
const alone = new Set(); for (let i = 0; i < 3000; i++) alone.add(at(1)); assert(alone.has("jump") || alone.has("stand")); assert(alone.has("asleep")); while (at(1) !== "asleep"); p.press(); is("woken"); at(6); assert(p.count().seen >= 1 && p.count().of === 4); assert.equal(make().count().seen, p.count().seen, "remembered");
t = new Date(2026, 11, 24, 12, 0, 1).getTime(); is("noon"); assert.equal(guy.last.outfit, "hat"); is("noon", 55); assert.notEqual(at(6), "noon");
conf.dark = true; shown = 0; at(1); assert.equal(shown, 0); conf.dark = false; conf.calm = true; at(1); const still = guy.last.t; at(1); assert.equal(guy.last.t, still, "low power: one still picture"); conf.calm = false;
const nobody = make(path.join(__dirname, "missing.js")); assert.equal(nobody.there, false); nobody.add("k"); nobody.heard("prompt", "one"); nobody.remove("k");
// out of his key: three quick presses, and now and then by himself. Whatever Claude Code does brings him home
{ let over = null, out = false, home = 0, long = false; const trips = { get out() { return out; }, start(k, f, want, l) { if (out) return false; out = true; long = l; over = f; return true; }, back() { this.finish(); }, finish() { if (!out) return; out = false; home++; over(); }, onTrick() {} };
  fs.rmSync(D, { recursive: true, force: true }); t = new Date(2026, 5, 10, 15, 5).getTime(); around = ""; limit = 0; front = false;
  const q = Pet({ file: path.join(__dirname, "character.js"), data: D, conf, log: () => {}, show: () => shown++, nudge: () => {}, used: () => limit, seen: () => front, mac: () => around, now: () => t, trips }); q.keys.add("k");
  const go = (sec) => { t += sec * 1000; q.tick(); return q.state(); }, three = () => { q.press(); go(.2); q.press(); go(.2); q.press(); go(1); }; go(1);
  three(); assert(out && long, "three presses"); assert.equal(go(1), "brb"); q.hold(); assert(!out && home === 1, "called home"); go(1);
  q.hold(); assert(out && long, "holding him"); assert.equal(q.state(), "brb"); q.heard("prompt", "one", "", "com.example.term"); q.heard("tool", "one", "reading"); assert(out, "let out, so he stays out while it works"); assert.equal(go(5), "brb"); q.heard("hello", "two"); assert(out);
  q.heard("asks", "one"); assert(!out, "it needs you"); assert.equal(q.state(), "needs"); q.hold(); assert(!out, "not while it needs you"); q.heard("done", "one"); go(1);
  q.hold(); assert(out, "while it works"); q.heard("stop", "one"); assert(!out, "it is done"); assert.equal(q.state(), "finished"); q.hold(); assert(out, "also while he is proud"); q.hold(); assert(!out); go(1);
  q.hold(); around = "listening"; go(1); assert(!out, "you dictate"); q.hold(); assert(!out); around = "focus"; go(1); q.hold(); assert(out, "you want him out"); go(1); assert(out); trips.finish(); around = ""; go(1); assert(!out);
  let n = 0, by = 0; while (n++ < 40000 && by < 8) { go(1); if (out) { by++; assert.equal(q.state(), "brb"); go(20); trips.finish(); } } assert(by === 8, "by himself: " + by); let sleeps = 0; for (let i = 0; i < 2000; i++) { if (go(1) === "asleep") sleeps++; if (out) { go(20); trips.finish(); } } assert(sleeps > 500, "a trip does not keep him awake: " + sleeps);
  three(); if (!out) three(); assert(out); conf.calm = true; q.run(); assert(!out, "low power"); assert(!q.leave()); conf.calm = false; q.remove("k"); }
// someone presses another button
{ fs.rmSync(D, { recursive: true, force: true }); t = new Date(2026, 5, 10, 15, 5).getTime(); around = ""; const q = make(); q.keys.add("k"); const go = (sec) => { t += sec * 1000; q.tick(); return q.state(); }, h = { c: 1, r: 1 }, b = (kind, c, r, icon = "") => { q.noticed({ kind, c, r, icon }, h); return q.state(); };
  go(1); for (const [k, c, r, want, icon] of [["x", 0, 1, "lookL"], ["x", 3, 0, "lookR"], ["x", 1, 0, "lookU"], ["x", 1, 2, "lookD"], ["volup", 0, 0, "loud"], ["voldown", 0, 1, "hush"], ["lamp", 2, 1, "dazzled"], ["spotify", 2, 1, "tunes"], ["newchat", 2, 1, "plane"], ["custom", 2, 1, "selfie", "camera.fill"]]) { assert.equal(b(k, c, r, icon), want); assert.equal(go(6), "rest", "after " + want); }
  for (let i = 0; i < 6; i++) { b("x", 0, 1); go(.2); } assert.equal(q.state(), "dizzy", "many at once"); go(6);
  q.heard("prompt", "one"); go(3); assert.equal(b("volup", 0, 0), "lookL", "only a short look up from work"); assert.equal(go(1.3), "thinking"); assert.equal(b("x", 0, 1), "thinking", "not with every press"); q.heard("asks", "one"); assert.equal(b("x", 0, 1), "needs"); go(6); assert.equal(b("x", 0, 1), "needs");
  q.heard("stop", "one"); assert.equal(b("x", 0, 1), "finished"); q.press(); go(4); q.press(); assert.equal(b("x", 0, 1), "poke", "his own key comes first"); go(4); q.noticed({ kind: "x", c: 0, r: 0 }, h); around = "listening"; assert.equal(go(.2), "listening"); around = "focus"; go(1); assert.equal(b("x", 0, 1), "focus"); around = "";
  while (go(1) !== "asleep"); assert.equal(b("x", 0, 1), "stir"); assert.equal(go(3), "asleep"); go(5); if (q.state() === "asleep") { b("x", 0, 1); go(.3); b("x", 0, 1); go(.3); assert.equal(b("x", 0, 1), "woken"); go(6); assert.notEqual(q.state(), "asleep"); }
  conf.calm = true; go(1); const was = q.state(); assert.equal(b("x", 0, 1), was, "low power"); conf.calm = false; }
// the small canvas
const c = Pet.canvas(), px = (x, y) => [...c.px.slice((y * 48 + x) * 4, (y * 48 + x) * 4 + 4)]; c.fillStyle = "#ff0000"; c.fillRect(-3, 0, 5, 2); assert.deepEqual(px(1, 1), [255, 0, 0, 255]); assert.deepEqual(px(2, 0), [0, 0, 0, 0]);
c.globalAlpha = 0.5; c.fillStyle = "#0000ff"; c.fillRect(0, 0, 1, 1); c.fillRect(10, 10, 1, 1); assert.deepEqual(px(0, 0), [128, 0, 128, 255]); assert.deepEqual(px(10, 10), [0, 0, 255, 128]); c.globalAlpha = 1;
c.save(); c.translate(48, 48); c.rotate(Math.PI); c.fillRect(0, 0, 2, 1); c.restore(); assert.deepEqual(px(47, 47), [0, 0, 255, 255]); assert.deepEqual(px(46, 47), [0, 0, 255, 255]); assert.deepEqual(px(45, 47)[3], 0);
c.save(); c.beginPath(); c.rect(20, 20, 2, 2); c.clip(); c.fillRect(0, 0, 48, 48); c.restore(); assert.equal(px(21, 21)[3], 255); assert.equal(px(22, 21)[3], 0); c.clearRect(0, 0, 48, 48); assert(c.px.every((v) => v === 0));
const sun = (m, d) => Pet.sunset(new Date(2026, m, d)); assert(sun(5, 21) - sun(11, 21) > 3 && sun(11, 21) > 15 && sun(5, 21) < 23);
console.log("agent pet: ok"); process.exit(0);
