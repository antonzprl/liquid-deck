// Axolotl: a small character that shows what Claude Code is doing, and lives its own life while nothing runs.
// This file knows what is going on and when he does what. How he looks is in character.js, where he walks in trips.js, how it all hangs on Liquid Deck in addon.js.
//   draw(ctx, id, t, outfit, n)   one picture, 48 x 48. t counts 8 a second, n is the number of subagents
//   IS { id: … } every state he can draw. GROUPS { chance, time, year } what he does by himself, roll(date, random, sunset) picks one, fits(date) says what he wears
//   WEAR [ … ]                    the outfits he has. Those in happened() are for what goes on, all others are up to fits
// Claude Code tells a hook what it does (hooks.js). The hook passes on only the kind of work: no commands, files or messages.
const fs = require("fs"), path = require("path");
const N = 48, FPS = 8, MIN = 60e3;

/// the few things of a canvas the character uses, into plain bytes: red, green, blue, alpha
function canvas() {
  const px = new Uint8ClampedArray(N * N * 4);
  let c = [0, 0, 0], s = { a: 1, k: 1, x: 0, y: 0, clip: [0, 0, N, N] }, box = null; const old = [];
  function each(x, y, w, h, f) {
    if (s.k < 0) { x = s.x - x - w; y = s.y - y - h; } else { x += s.x; y += s.y; }
    const x1 = Math.min(s.clip[2], Math.round(x + w)), y1 = Math.min(s.clip[3], Math.round(y + h)), x0 = Math.max(s.clip[0], Math.round(x));
    for (let j = Math.max(s.clip[1], Math.round(y)); j < y1; j++) for (let i = x0; i < x1; i++) f((j * N + i) * 4);
  }
  return {
    px,
    get globalAlpha() { return s.a; }, set globalAlpha(v) { s.a = v; },
    set fillStyle(v) { c = [1, 3, 5].map((i) => parseInt(v.slice(i, i + 2), 16)); },
    fillRect(x, y, w, h) {
      const a = Math.max(0, Math.min(1, s.a));
      each(x, y, w, h, (i) => {
        const b = px[i + 3] / 255, o = a + b * (1 - a); if (!o) return;
        for (let j = 0; j < 3; j++) px[i + j] = (c[j] * a + px[i + j] * b * (1 - a)) / o;
        px[i + 3] = o * 255;
      });
    },
    clearRect(x, y, w, h) { each(x, y, w, h, (i) => px.fill(0, i, i + 4)); },
    save() { old.push({ ...s }); }, restore() { s = old.pop() || s; },
    translate(x, y) { s.x += x * s.k; s.y += y * s.k; },
    rotate() { s.k = -s.k; },                       // only half a turn
    beginPath() { box = null; }, rect(x, y, w, h) { box = [x + s.x, y + s.y, x + s.x + w, y + s.y + h]; },
    clip() { if (box) s.clip = [Math.max(s.clip[0], box[0]), Math.max(s.clip[1], box[1]), Math.min(s.clip[2], box[2]), Math.min(s.clip[3], box[3])]; },
  };
}

/// about when the sun sets here, without asking where here is: right to half an hour in Europe and most of the US
function sunset(d) {
  const day = (d - new Date(d.getFullYear(), 0, 1)) / 864e5, summer = new Date(d.getFullYear(), 0, 1).getTimezoneOffset() - d.getTimezoneOffset();
  return 12.4 + summer / 60 + 6 + 2 * Math.sin(2 * Math.PI * (day - 80) / 365);
}

/// show(ctx, layers) draws a key, nudge(ctx) lets it bounce, used() is the share of the 5-hour limit, seen() if Claude is in front,
/// trips lets him leave his key (trips.js), mac() is what goes on around him: "listening", "focus", "tunes" or nothing
module.exports = ({ file, data, conf, log, show, nudge, used, seen, mac = () => "", trips = null, now = Date.now, random = Math.random }) => {
  let guy = null; try { if (fs.existsSync(file)) guy = require(file); } catch (e) { log("axolotl: the character can't be read"); }
  const KEEP = path.join(data, "axolotl.json"), all = guy ? [...guy.GROUPS.chance, ...guy.GROUPS.time, ...guy.GROUPS.year] : [];
  let kept = {}; try { kept = JSON.parse(fs.readFileSync(KEEP, "utf8")) || {}; } catch {}
  const met = new Set((Array.isArray(kept.seen) ? kept.seen : []).filter((i) => all.includes(i)));
  const tricks = new Set(Array.isArray(kept.tricks) ? kept.tricks : []);          // what he has done with other buttons
  let stay = kept.stay === true;          // it never leaves its key
  let day = kept.day || "", tasks = kept.tasks || 0, oops = kept.oops || 0;        // finished today, broken today
  const save = () => { try { fs.mkdirSync(data, { recursive: true }); fs.writeFileSync(KEEP + ".new", JSON.stringify({ seen: [...met], tricks: [...tricks], day, tasks, oops, stay })); fs.renameSync(KEEP + ".new", KEEP); } catch {} };

  const dayOf = (t) => { const d = new Date(t); return `${d.getFullYear()}-${d.getMonth() + 1}-${d.getDate()}`; };
  const today = () => { const d = dayOf(now()); if (d !== day) { day = d; tasks = oops = 0; } };

  // ---------- what Claude Code is doing ----------
  const sessions = new Map();          // id -> { at, busy: since when, tool, toolAt, ended, squeezed, app, agents: id -> last sign, asks: who needs you ("" is the main one, "?" if nobody said) -> { at, kind: which tool waits } }
  let taps = 0, tapped = 0, tappedOn = "";
  let act = null, touch = null, ready = 0, lastAt = now(), outOf = 0, last = null;        // act: what just happened, for a few seconds
  const play = (id, s, sec) => { act = { id, s, until: now() + sec * 1000 }; };
  let hurt = 0, hurtBy = null, reads = [];          // when something broke last and where, when he read something
  const broke = (s, t) => { today(); oops++; hurt = t; hurtBy = s; save(); };
  const ask = (s, who, kind, t) => s.asks.set(who, { at: t, kind });
  /// several tools run at once: a question is over when its own tool is done, or when the one who asked goes on (not in the same moment)
  const answered = (s, who, ev, kind, t) => { const q = s.asks.get(who); if (q && (ev === "tool" ? t - q.at > 1500 : !kind || !q.kind || q.kind === kind)) s.asks.delete(who); if (ev !== "tool" || !who) s.asks.delete("?"); };
  function heard(ev, id, kind, app, agent) {
    if (!id || typeof id !== "string") return;
    const t = now(); let s = sessions.get(id);
    if (!s) { if (sessions.size > 40) sessions.delete(sessions.keys().next().value); sessions.set(id, s = { agents: new Map(), asks: new Map() }); }
    s.at = lastAt = t; if (/^[A-Za-z0-9.-]{3,100}$/.test(app || "") && !/^dev\.liquiddeck\./.test(app)) s.app = app;
    if (ev !== "end") last = s;
    if (ev !== "squeeze") s.squeezed = false;
    if (agent && ev !== "agent" && ev !== "agentend") {        // a subagent: only a sign of life, the main one may be done already
      s.agents.set(agent, t); if (ev === "asks" || (ev === "tool" && kind === "asks")) ask(s, agent, kind, t); else if (/^(tool|done|broke)$/.test(ev)) answered(s, agent, ev, kind, t);
      return tick();
    }
    const work = () => { if (!s.busy) s.busy = t; if (act && act.s === s && act.id !== "failed") act = null; ready = 0; outOf = 0; };
    switch (ev) {
      case "hello": if (kind !== "compact") play("hello", s, 5); break;
      case "prompt": if (act && act.s === s) act = null; s.busy = 0; s.asks.delete(""); s.asks.delete("?"); s.tool = null; work(); break;
      case "tool": work(); if (kind === "reading" || kind === "searching") reads = [...reads.slice(-7), t]; if (kind === "asks") ask(s, "", kind, t); else answered(s, "", ev, kind, t); s.tool = kind; s.toolAt = t; s.ended = 0; break;
      case "done": answered(s, "", ev, kind, t); s.ended = t; break;
      case "broke": answered(s, "", ev, kind, t); s.ended = t; if (s.busy) { broke(s, t); play("failed", s, 3); } break;
      case "asks": if (kind !== "note") ask(s, "", kind, t); else if (!s.asks.size) ask(s, "?", "", t); break;          // a message never says who asks, and comes after the question
      case "agent": s.agents.set(agent || "?", t); break;
      case "agentend": s.agents.delete(agent || "?"); s.asks.delete(agent); s.asks.delete("?"); break;
      case "squeeze": s.squeezed = true; break;
      case "stop": {
        const was = s.busy; s.busy = 0; s.asks.delete(""); if (!s.agents.size) s.asks.delete("?"); s.tool = null;
        if (!was || s.agents.size) break;                    // others still work for it
        today(); tasks++; save(); if (told) told(); { const big = tasks === 25 ? "medal" : tasks === 50 ? "statue" : tasks % 10 ? "" : "trophy"; play(big && drawable(big) ? big : "finished", s, big ? 12 : 8); } ready = t; break;
      }
      case "fail": s.busy = 0; s.asks.delete(""); if (!s.agents.size) s.asks.delete("?"); s.tool = null; if (kind === "limit") outOf = t; else { broke(s, t); play("failed", s, 8); } break;
      case "stopped": s.busy = 0; s.asks.clear(); s.tool = null; s.agents.clear(); play("stopped", s, 6); break;
      case "end": sessions.delete(id); if (act && act.s === s && act.id === "hello") act = null; break;         // what it finished is still worth a jump
      default: return;
    }
    tick();
  }
  /// it no longer hears Claude Code, so nothing of it may stay
  function forget() { sessions.clear(); act = last = whose = hurtBy = null; ready = outOf = hurt = 0; reads = []; tick(); }
  /// what one of them does right now, null: nothing. A session that was killed never says so, so everything runs out at some time
  function working(s, t) {
    s.agents.forEach((at, a) => { if (t - at > 15 * MIN) s.agents.delete(a); });
    const runs = s.tool && !s.ended;
    if (s.busy && t - s.at > (runs ? 120 : 10) * MIN) s.busy = 0;
    if (!s.busy) return s.agents.size ? "agents" : null;
    if (s.squeezed) return "compact";
    if (s.tool && s.tool !== "asks" && (runs || t - s.ended < 2500 && t - s.toolAt < 6000)) return s.tool;       // a quick one stays long enough to be seen
    if (s.agents.size) return "agents";
    if (t - s.busy > 20 * MIN && (t / 1000) % 60 < 15) return "long";
    if (used() >= 90 && (t / 1000) % 60 > 45) return "tired";
    return "thinking";
  }

  // ---------- what he does by himself ----------
  let moment = null, next = now() + 30e3, free = false;          // free: someone let him out, so he stays out while Claude Code works
  /// out of his key, to the other buttons
  function leave(t, want, long, from) { if (stay || !trips || conf.calm || conf.dark || !keys.size) return false; moment = glance = null; return trips.start(keys.has(from) ? from : [...keys][0], () => { free = false; next = Math.max(next, now() + (60 + 120 * random()) * 1000); id = ""; tick(); }, want, long); }
  /// let out by hand: works while Claude Code works too, but not while it needs you or while you dictate
  function letOut(from) {
    const t = now(); lastAt = t; if (stay || mac() === "listening" || (trips && trips.out)) return false;
    touch = null; if (what(t)[0] === "needs") return false;
    act = null; ready = 0; free = leave(t, undefined, true, from); id = ""; tick(); return free;
  }

  // ---------- someone presses another button ----------
  let glance = null, presses = [], turned = 0;
  /// k: the button (api.keys), h: his own. He looks up, or does something that fits. What Claude Code does stays in front
  function noticed(k, h) {
    const t = now(); if (conf.dark || conf.calm || !keys.size || (touch && t < touch.until) || PROUD.test(id) || /^(needs|hello|stopped|listening|focus|brb)$/.test(id)) return;
    presses = [...presses.filter((x) => t - x < 4000), t]; const what = k.kind + " " + (k.icon || ""), on = glance && t < glance.until;
    const dx = k.c - h.c, dy = k.r - h.r, look = Math.abs(dx) >= Math.abs(dy) ? (dx < 0 ? "lookL" : "lookR") : dy < 0 ? "lookU" : "lookD";
    let g;
    if (id === "asleep" || (on && glance.id === "stir")) { if (presses.length < 3) g = ["stir", 2.4]; else { g = ["woken", 5]; lastAt = t; } }
    else if (on && glance.id === "woken") return;
    else if (WORK.has(id) || (on && glance.busy)) { if (t - turned < 5000) return; g = [look, 1.1]; }          // only a short look up from work
    else if (presses.length >= 6) g = ["dizzy", 3];
    else g = k.kind === "volup" ? ["loud", 1.6] : k.kind === "voldown" ? ["hush", 1.8] : /lamp|light|sun/.test(what) ? ["dazzled", 3] : /camera|photo/.test(what) ? ["selfie", 3] : /spotify|play|music|skip/.test(what) ? ["tunes", 3] : /newchat|pencil|bubble|message/.test(what) ? ["plane", 5] : [look, 2];
    if (!drawable(g[0])) return;
    turned = t; glance = { id: g[0], until: t + g[1] * 1000, busy: WORK.has(id) || (on && glance.busy) }; tick();
  }
  function alone(t) {
    if (outOf && t - outOf < 300 * MIN && !(used() < 90 && t - outOf > 15 * MIN) || used() >= 100) return "empty";
    if (ready && (t - ready > 30 * MIN || seen())) ready = 0;
    const around = mac(), near = drawable(around) ? around : "";
    if (near === "listening") return near;
    if (ready) return "ready";                    // it is done and nobody looked yet
    if (near === "focus") return near;            // no surprises while someone wants to concentrate
    if (trips && trips.out) return "brb";
    if (moment && t < moment.until) return moment.id;
    const d = new Date(t), exact = guy.fits(d, sunset(d)).exact, awake = t - lastAt < 10 * MIN;
    if (exact && !conf.dark && !(moment && moment.exact === exact && t - moment.until < 2 * MIN)) moment = { id: exact, exact, until: t + (60 - d.getSeconds()) * 1000 };
    else if (t >= next && !conf.dark && random() < (awake ? .35 : .15) && leave(t)) return "brb";
    else if (t >= next && !conf.dark) moment = { id: guy.roll(d, random, sunset(d)), until: t + 12e3 };
    else return near || (awake ? "rest" : "asleep");
    next = moment.until + (awake ? 25 + 45 * random() : 180 + 240 * random()) * 1000;
    if (all.includes(moment.id) && !met.has(moment.id)) { met.add(moment.id); save(); if (told) told(); }
    return moment.id;
  }
  function what(t) {
    if (touch && t < touch.until) return [touch.id]; touch = null;
    const l = [...sessions.values()].sort((a, b) => b.at - a.at);
    const ask = l.find((s) => [...s.asks.values()].some((q) => t - q.at < 120 * MIN)); if (ask) return ["needs", ask];
    if (act && t < act.until && !(free && /^(hello|stopped)$/.test(act.id))) return [act.id, act.s]; if (act && t >= act.until) act = null;
    if (free && trips.out && mac() !== "listening") return ["brb", null];
    if (glance && t < glance.until && mac() !== "listening") return [glance.id]; glance = null;
    for (const s of l) { const w = working(s, t); if (w) return [w, s]; }
    return [alone(t), null];
  }

  // ---------- what he wears ----------
  /// what just happened comes before every outfit of the day. What is over soon comes first, or a crown would hide it until midnight
  function happened(t) {
    const busy = [...sessions.values()].some((s) => s.busy && t - s.busy > 10 * MIN), n = dayOf(t) === day ? tasks : 0;
    const fixing = hurtBy && hurtBy.busy && t - hurt > 20e3;
    return [hurt && t - hurt < 3 * MIN && (fixing ? "duck" : "bandage"), busy && "sweatband", reads.length > 7 && t - reads[0] < 5 * MIN && "glasses",
      mac() === "tunes" && "headphones", n >= 25 && "chain", n >= 10 && "crown", n >= 5 && !oops && "halo"].find((w) => w && (guy.WEAR || []).includes(w));
  }
  function outfit(t) {
    const w = happened(t) || guy.fits(new Date(t)).wear;
    return w === "nightcap" && [...sessions.values()].some((s) => s.busy) && guy.WEAR.includes("hoodie") ? "hoodie" : w;       // still at work that late
  }

  // ---------- showing it ----------
  const keys = new Set(), SLOW = { rest: 4, ready: 4, asleep: 4, empty: 2, brb: 2, focus: 4, tunes: 3, listening: 2, waiting: 2 };
  const WORK = new Set("thinking writing command searching reading testing agents long tired web commit push build install plan plug skill compact cleanup waiting browser server remote python branches".split(" "));
  const PROUD = /^(finished|failed|trophy|medal|statue)$/;
  let id = "", since = 0, timer = null, every = 0, told = null, whose = null;
  function tick() {
    if (!guy) return;
    const t = now(); if (taps === 3 && t - tapped >= 900) { taps = 0; if (!touch || touch.id === "giggle") { letOut(tappedOn); } }
    let [n, s] = what(t); if (n !== "brb" && trips && trips.out) trips.finish(true);         // something is going on: home at once
    if (!moment || moment.id !== n) next = Math.max(next, n === "rest" || n === "asleep" || n === "tunes" ? 0 : t + 20e3);        // no surprise right after work
    if (n !== id && WORK.has(n) && WORK.has(id) && t - since < 1500) n = id;       // not a new picture with every little step
    whose = s;
    if (n !== id) { id = n; since = t; if (n === "needs") keys.forEach(nudge); }
    if (!keys.size || conf.dark) return;
    const slow = SLOW[id] || 1, f = conf.calm ? 16 : Math.floor(Math.floor((t - since) / 1000 * FPS + 0.5) / slow) * slow;      // low power: one still picture of everything
    const agents = [...sessions.values()].reduce((a, x) => a + x.agents.size, 0), made = new Map();
    const face = (i) => { if (!made.has(i)) { const c = canvas(); guy.draw(c, guy.GROUPS && !drawable(i) ? "thinking" : i, f, outfit(t), agents); made.set(i, [{ t: "px", n: N, d: Buffer.from(c.px).toString("base64"), x: 0, y: 0, w: 144, h: 144, sd: true }]); } return made.get(i); };
    keys.forEach((k) => show(k, face(id === "brb" && trips && trips.home !== k ? "rest" : id)));          // the sign only hangs where it left
  }
  const drawable = (i) => guy.has ? guy.has(i) : !guy.IS || i in guy.IS || i === "rest" || i === "ready";
  function run() {          // no timer while nobody can see him
    if (trips && trips.out && (conf.dark || conf.calm)) trips.finish(true);
    const want = !guy || !keys.size || conf.dark ? 0 : conf.calm ? 1000 : 1000 / FPS;
    if (want !== every) { clearInterval(timer); every = want; timer = want ? setInterval(tick, want) : null; }
    if (want) tick();
  }

  // ---------- touching him ----------
  /// true: the first press of a row, which also opens what he works for
  function press(on) {
    tappedOn = on; const t = now(), done = ready || (act && /^(finished|trophy|medal|statue)$/.test(act.id)); taps = t - tapped < 900 ? taps + 1 : 1; tapped = t;
    const [i, sec] = taps >= 10 ? ["hides", 5] : taps >= 5 ? ["dizzy", 4] : taps > 2 ? ["giggle", 2] : taps > 1 ? ["petted", 3] : done ? ["highfive", 2.5] : id === "asleep" ? ["woken", 5] : ["poke", 1.6];
    if (done) act = null; ready = 0; lastAt = t;
    touch = drawable(i) ? { id: i, until: t + sec * 1000 } : { id: "poke", until: t + 1600 };
    id = ""; tick();                            // from its beginning
    return taps === 1;
  }
  if (trips) trips.onTrick((n) => { if (!tricks.has(n)) { tricks.add(n); save(); if (told) told(); } });
  /// out he goes, or home again. If he can't leave right now, he is petted
  function hold(from) { lastAt = now(); taps = 0; if (trips && trips.out) return trips.back(); if (letOut(from)) return; touch = { id: "petted", until: now() + 3000 }; id = ""; tick(); }

  return {
    stays: () => stay, stay(on) { stay = !!on; save(); if (told) told(); },
    there: !!guy, keys, leave: (want) => leave(now(), want), heard, forget, press, hold, noticed, run, tick, canvas,
    add(c) { keys.add(c); run(); }, remove(c) { if (!keys.delete(c)) return; if (trips && trips.out && trips.home === c) trips.finish(true, true); run(); },
    app: () => (whose || last || {}).app || "",
    state: () => id, outfit: () => outfit(now()), tell(f) { told = f; },
    count: () => ({ tricks: tricks.size, seen: met.size, of: all.length, tasks: day === dayOf(now()) ? tasks : 0 }),
  };
};
module.exports.canvas = canvas; module.exports.sunset = sunset;
