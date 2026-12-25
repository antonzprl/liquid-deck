const WebSocket = require("ws");
const { spawn, execFile } = require("child_process");
const fs = require("fs");
const path = require("path");

// The engine of Liquid Deck: decides what every button shows and does. The app (Swift) starts it, tells it which buttons
// are on the page, and sends key presses; the helper (Swift too) draws texts and symbols and watches the Mac.
const DATA = process.env.NEO_DATA || path.join(require("os").homedir(), "Library", "Application Support", "Liquid Deck");

const args = {};
for (let i = 2; i < process.argv.length; i += 2) {
  args[process.argv[i].replace(/^-+/, "")] = process.argv[i + 1];
}

const bin = path.join(__dirname, "helper");
const contexts = new Set();
let mic = false;
let helper = null;
// REC only shows after a key press ("armed") and clears when that mic session ends.
let armed = false;
let sawMic = false;
let armTimer = null;
let noSend = false, noSendTimer = null;   // held the mic key: dictate only, you send yourself
const shown = () => armed && mic;
// Claude's Quick Write (Dictate Anywhere, Ask Anywhere): it listens while a key is held and types the words itself, so nothing is sent afterwards
const holds = new Map();        // button -> { keys, icon }
let keysOf = null, heldAt = 0, talking = null;      // the button whose keys are down; the one that was used last, only it shows the waveform. null: Dictate
const talks = (c) => talking ? c === talking : !holds.has(c);
const idleFace = (c) => LOOK.dictateIdle((holds.get(c) || {}).icon);
function disarm() { armed = false; sawMic = false; clearTimeout(armTimer); contexts.forEach(sync); unduckSpotify(); }
const players = require("./players");
// ---- duck Spotify while dictating: down to ~20 % of its own volume, faded; back up afterwards ----
/// One app that gets quieter and loud again, one step after the other. It keeps how loud it was until it is that loud again:
/// a second dictation while it still rises would otherwise take the half-raised volume for the right one
function quieter(pick) {
  let d = null;
  const next = (mine, f) => {
    const job = mine.job = mine.job.then(f).catch(() => {}).then(() => {
      if (mine.job !== job) return;                 // more is waiting
      if (mine.from === null) mine.on = false;      // there was nothing to turn down
      if (!mine.on && d === mine) d = null;
    });
  };
  return {
    down() {
      if (d && d.on) return;
      const app = d ? d.app : pick();
      if (!app) return;
      if (!d) d = { app, from: null, job: Promise.resolve() };
      const mine = d; mine.on = true;
      next(mine, async () => { const v = await app.down(); if (mine.from === null) mine.from = v; });
    },
    up() {
      if (!d || !d.on) return;
      const mine = d; mine.on = false;
      next(mine, async () => { if (!mine.on && mine.from !== null) await mine.app.up(mine.from); });
    },
  };
}
const spotVolume = (script) => new Promise((ok) => execFile("/usr/bin/osascript", ["-e", script], (e, out) => { const v = parseInt(String(out || "").trim(), 10); ok(!e && v > 0 ? v : null); }));
const duckHere = quieter(() => ({ down: () => spotVolume(players.fadeDown("Spotify")), up: (v) => spotVolume(players.fadeUp("Spotify", v)) }));
let duckRemote = null, duckPausedRemote = false;
async function duckSpotify() {
  duckThere.down();
  // music on a device whose volume can't be set (iPhone): pause it there while you talk, resume afterwards
  if (spRemote && !spRemote.supportsVol && !duckPausedRemote && spotTok) {
    duckPausedRemote = true;
    const r = await spotApi("PUT", "/me/player/pause");
    if (!r) duckPausedRemote = false;
    else if (!armed) unduckSpotify();
    return;
  }
  const rv = typeof remoteVol === "function" ? remoteVol() : null;
  if (rv && duckRemote === null && typeof rv.volume === "number") {      // music on the phone / speaker: duck it there
    const from = rv.volume; duckRemote = { from, id: rv.id };
    const to = Math.max(4, Math.round(from * 0.2));
    for (let i = 1; i <= 3; i++) {
      await spotApi("PUT", `/me/player/volume?volume_percent=${Math.round(from - (from - to) * i / 3)}&device_id=${rv.id}`);
    }
    if (!armed) unduckSpotify();
    return;
  }
  duckHere.down();
}
function unduckSpotify() {
  duckThere.up();
  if (duckPausedRemote) {
    duckPausedRemote = false;
    setTimeout(() => spotApi("PUT", "/me/player/play"), 400);   // after Claude has the text
    return;
  }
  if (duckRemote) {
    const { from, id } = duckRemote; duckRemote = null;
    (async () => { for (let i = 1; i <= 4; i++) { await spotApi("PUT", `/me/player/volume?volume_percent=${Math.round(from * (0.2 + 0.8 * i / 4))}&device_id=${id}`); } })();
    return;
  }
  duckHere.up();
}

// Apple Music or Cider, if one of them plays for a button, a dial or the Infobar
const duckThere = quieter(() => (others.find((p) => fresh(p) && p.now.playing) || {}).app);

const ws = new WebSocket("ws://127.0.0.1:" + args.port);
const send = (o) => { if (ws.readyState === 1) ws.send(JSON.stringify(o)); };
const LOG_FILE = path.join(DATA, "engine.log");
const log = (m) => {
  try {
    fs.mkdirSync(DATA, { recursive: true });
    try { if (fs.statSync(LOG_FILE).size > 256 * 1024) fs.renameSync(LOG_FILE, LOG_FILE + ".old"); } catch {}
    fs.appendFileSync(LOG_FILE, new Date().toISOString() + " " + m + "\n");
  } catch {}
};
const sync = (ctx) => { send({ event: "setState", context: ctx, payload: { state: shown() ? 1 : 0 } }); if (!talks(ctx)) face(ctx, idleFace(ctx)); else if (!recTimer && !(shown() && helper)) face(ctx, recP > 0 ? LOOK.dictateMorph(recP, recLv, (holds.get(ctx) || {}).icon) : idleFace(ctx)); if (typeof drawAllBars === "function") drawAllBars(); if (typeof recAnimate === "function") recAnimate(); };
const LOOK = require("./look");
const ACTION_EMPTY = "empty", ACTION_CUSTOM = "custom";   // only sent by Liquid Deck
const ACTION_CLAUDE = "claudeapp";
const ACTION_NEWCHAT = "newchat";
const staticCtx = new Map();   // ctx -> "claude" | "newchat"
let ccBadge = 0;               // Claude Code requests waiting for you (badge on the Claude key)
const staticLayers = (kind) => kind === "claude" ? LOOK.claude(ccBadge) : LOOK.newChat();
function setBadge(n) {
  const was = ccBadge; ccBadge = n;
  if (n === was) return;
  staticCtx.forEach((kind, c) => { if (kind === "claude") { face(c, staticLayers(kind)); if (n > was) bounce(c); } });
}
const pos = new Map(); // context -> { c, r }
const ctxAction = new Map(); // context -> action UUID
// ---------- wallpapers ----------
const ctxTheme = new Map();   // ctx -> folder of the wallpaper: bg/ the slices, tile/ and pill-cN.png glass calculated by the app (Glass.swift)
const walls = new Map();
function wallTheme(dir) {
  if (!walls.has(dir)) walls.set(dir, { bg: path.join(dir, "bg"), tile: path.join(dir, "tile"), dir });
  return walls.get(dir);
}
// what you changed about a button (icon, icon color, glass tint, name)
const hotkeys = new Map();      // dictation keys: "key code,modifiers" of Claude's own voice hotkey
const looks = new Map(), barOpt = new Map(), customCtx = new Map(), blankCtx = new Set();
const IDLE_ICONS = new Set(["mic", "lightbulb", "lightbulb.fill", "timer", "square.and.pencil", "music.note", "character.cursor.ibeam", "wand.and.sparkles"]);
function iconLayer(icon, c, k = {}) {
  if (icon === "claude") return { t: "claude", x: 72, y: 72, s: 88, c, bold: 0.5 };
  if (icon.startsWith("/") && k.full) return { t: "img", p: icon, x: 0, y: 0, w: 144, h: 144, sd: false };          // your picture as it is
  if (icon.startsWith("/") && k.glyph) return { t: "img", p: icon, x: 41, y: 41, w: 62, h: 62 };                   // its symbol on the glass, as big as an SF Symbol
  if (icon.startsWith("/") && /images\/[^/]+$/.test(icon)) return { t: "img", p: icon, x: 30, y: 30, w: 84, h: 84, r: 18, hl: true };   // a photo
  if (icon.startsWith("/")) return { t: "img", p: icon, x: 25, y: 25, w: 94, h: 94 };
  if (icon.startsWith("text:")) { const s = icon.slice(5); return { t: "text", s, z: [...s].length > 2 ? 34 : 50, w: "semibold", c, x: 72, y: 72, mw: 112 }; }
  return { t: "sym", n: icon, s: 48, w: "semibold", c, x: 72, y: 72 };
}
const rgbOf = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));
const tooClose = (c, tint) => typeof c === "string" && /^#[0-9a-f]{6}/i.test(c) && Math.hypot(...rgbOf(c).map((v, i) => v - rgbOf(tint)[i])) < 130;
function dress(ctx, layers) {
  const k = looks.get(ctx);
  if (!k) return layers;
  if (k.app) {      // the icon of an app is the key: only its name and Claude's badge are left to draw, the badge on the icon's corner
    layers = layers.filter((l) => l.t === "circ" || (l.t === "text" && l.x === 104)).map((l) => ({ ...l, x: l.x + (k.label ? 4 : 18), y: l.y + (!k.label ? -20 : k.labelAt === "top" ? 10 : -20) }));
    if (k.label) layers.push({ t: "text", s: k.label, z: Math.max(9, Math.min(24, Number(k.labelSize) || 17)), w: "semibold", c: /^#[0-9a-f]{6}$/i.test(k.labelColor || "") ? k.labelColor : "#ffffff", x: 72, y: k.labelAt === "top" ? 25 : 115, mw: 138 });
    return layers;
  }
  // a red mic on red glass would vanish: whatever is too close to the tint turns white
  if (k.tint) layers = layers.map((l) => (tooClose(l.c, k.tint) ? { ...l, c: "#ffffff" + l.c.slice(7) } : l));
  const i = layers.findIndex((l) => l.t === "claude" || (l.t === "sym" && l.s >= 40 && (l.own || IDLE_ICONS.has(l.n))));
  if (i >= 0 && (k.icon || k.color)) {
    const l = layers[i], white = /^#ffffff/i.test(l.c || ""), c = k.color && white ? k.color + (l.c || "").slice(7) : l.c;
    layers = layers.slice();
    layers[i] = k.icon ? { ...iconLayer(k.icon, c, k), ...(l.sd === undefined ? {} : { sd: l.sd }) } : { ...l, c };
  }
  if (k.label && !layers.some((l) => l.t === "artglow")) {
    const lit = layers.filter((l) => l.t === "tilelit"), rest = layers.filter((l) => l.t !== "tilelit");
    const col = /^#[0-9a-f]{6}$/i.test(k.labelColor || "") ? k.labelColor : "#ffffff", z = Math.max(9, Math.min(40, Number(k.labelSize) || 0));
    if (k.labelAt === "middle") layers = [...lit, ...(k.full ? rest : []), { t: "text", s: k.label, z: z || 24, w: "semibold", c: col, x: 72, y: 72, mw: 124 }];
    else if (k.full || layers.some((l) => l.t === "px")) layers = [...layers, { t: "text", s: k.label, z: z || 17, w: "semibold", c: col, x: 72, y: k.labelAt === "top" ? 22 : 122, mw: 124 }];      // like Elgato: on the picture
    else { const top = k.labelAt === "top";
      layers = [...lit, { t: "push", cx: 72, cy: 72, dx: 0, dy: top ? 13 : -13, sx: 0.8, sy: 0.8 }, ...rest, { t: "pop" },
        { t: "text", s: k.label, z: z || 17, w: "semibold", c: col, x: 72, y: top ? 36 : 108, mw: 108 }]; }
  }
  return layers;
}
const customFace = (ctx) => { const k = looks.get(ctx) || {}; return k.app ? [] : [iconLayer(k.icon || customCtx.get(ctx) || "sparkles", k.color || "#ffffff", k)]; };
// an empty slot: just the wallpaper
function blankFace(ctx) {
  const p = pos.get(ctx);
  if (!helper || !p || GLASS && !guests.has(ctx) && !mirrorSent.has(ctx)) return;
  const spec = JSON.stringify(hosted(ctx, GLASS ? [] : [{ t: "bg", p: path.join(themeOf(ctx).bg, `c${p.c}r${p.r}.png`) }]));
  if (lastSpec.get(ctx) === spec) return;
  lastSpec.set(ctx, spec);
  const seq = String(++imgSeq);
  expectImg(seq, { ctx, kind: "key" });
  sendSpec(ctx, seq, 144, 144, spec);
}
function applySettings(ctx, st) {
  ctxTheme.set(ctx, st.theme || "");
  if (st.feel) feel.set(ctx, st.feel); else feel.delete(ctx);
  if (st.hotkey) hotkeys.set(ctx, st.hotkey); else hotkeys.delete(ctx);
  if (st.held) holds.set(ctx, { keys: st.held, icon: st.heldIcon, insert: st.insert }); else holds.delete(ctx);
  if (st.look) looks.set(ctx, st.look); else looks.delete(ctx);
  if (st.bar) barOpt.set(ctx, st.bar); else barOpt.delete(ctx);
  if (st.volStep) { volStep = st.volStep; volTarget = st.volTarget || ""; }
}
const themeOf = (ctx) => wallTheme(ctxTheme.get(ctx) || "");
let imgSeq = 0;
let claudeFront = false;
let outDev = null;
const SPEAKER_RE = /jbl|boombox|soundlink|sonos|marshall|ultimate ears|\bue\b|bose|speaker|lautsprecher/i;            // default output device from the helper
// Apple's symbol for the current output, like the iOS volume display
function outSym() {
  if (!outDev) return null;
  const n = outDev.name;
  if (/airpods max/i.test(n)) return "airpodsmax";
  if (/airpods pro/i.test(n)) return "airpodspro";
  if (/airpods/i.test(n)) return "airpods";
  if (/beats/i.test(n)) return "beats.headphones";
  if (SPEAKER_RE.test(n)) return "hifispeaker";
  if (outDev.tr === "bt") return "headphones";
  if (outDev.tr === "airplay") return "airplayaudio";
  return null;
}      // Claude is the active app -> Infobar shows the limits
// short Live Activities on the Infobar as feedback to a press (volume, lamp)
let barFlash = null, barFlashTimer = null;
function flash(kind, data, ms = 1500) {
  barFlash = { kind, ...data, until: Date.now() + ms };
  clearTimeout(barFlashTimer);
  barFlashTimer = setTimeout(() => { barFlash = null; barCtx.forEach(drawBar); }, ms + 20);
  barCtx.forEach(drawBar);
}
const framePending = new Map();
const frameMs = () => (conf.calm ? 33 : 16);          // up to ~60 fps, 30 in low power; a key only gets a new frame once its last one has been shown
function canFrame(ctx) {
  const t0 = framePending.get(ctx);
  if (t0 && Date.now() - t0 < 100) return false;
  framePending.set(ctx, Date.now());
  return true;
} // volume key -> time its last frame was requested
const imgWaiting = new Map(); // seq -> { ctx, kind }
function expectImg(seq, entry) {
  imgWaiting.set(seq, entry);
  if (imgWaiting.size > 80) imgWaiting.delete(imgWaiting.keys().next().value);
}
// draw a key face: wallpaper slice + layers (see look.js); returns false when the helper isn't running
// ---------- Apple-style press: squish & spring, lit glass, icon bounce ----------
const held = new Set();       // keys currently held down (incl. volume)
const fx = new Map();         // ctx -> start time of an icon bounce
const baseLayers = new Map(); // ctx -> last layers drawn (unscaled)
// ---------- Liquid Glass press: the tile rests a little smaller and swells like a bubble ----------
const GLASS = process.env.NEO_GLASS === "live";      // the app draws the glass; otherwise calculated pictures of it are used
const feel = new Map();                 // ctx -> { grow, bounce } from the glass settings
const B_REST = 0.82, B_ON = 0.945;      // tile size as a share of the key: resting / pressed
const bub = new Map();                  // ctx -> spring { p: 0 resting ... 1 pressed (overshoots both ways), v, l: light, down, until, last }
function bubDown(ctx) {
  const now = Date.now(), b = bub.get(ctx) || { p: 0, v: 0, l: 0, last: now };
  b.down = true; b.until = now + 120;   // even a very short tap shows the swell
  bub.set(ctx, b); kick();
}
function bubUp(ctx) { const b = bub.get(ctx); if (b) { b.down = false; kick(); } }
function bubState(ctx, now) {
  const b = bub.get(ctx);
  if (!b) return { p: 0, l: 0 };
  let t = Math.min(0.1, (now - b.last) / 1000); b.last = now;
  const on = b.down || now < b.until ? 1 : 0;
  const w = 2 * Math.PI / (on ? 0.30 : 0.40), f = (feel.get(ctx) || {}).bounce ?? 0.5, z = Math.max(0.14, on ? 1 - 0.76 * f : 0.9 - 0.96 * f);   // quick and tight on the way in, looser wobble on the way out
  while (t > 0) {
    const h = Math.min(0.004, t); t -= h;
    b.v += (w * w * (on - b.p) - 2 * z * w * b.v) * h; b.p += b.v * h;
    b.l += (on - b.l) * (1 - Math.exp(-h / (on ? 0.05 : 0.16)));
  }
  if (Math.abs(on - b.p) < 0.004 && Math.abs(b.v) < 0.05 && Math.abs(on - b.l) < 0.01) { b.p = b.l = on; b.v = 0; if (!on) bub.delete(ctx); }
  return { p: b.p, l: b.l };
}
const bubMoving = (ctx) => { const b = bub.get(ctx); return !!b && !(b.down && b.p === 1 && b.v === 0); };
function bubTile(p, th, s, st, lamp) {
  const f = `c${p.c}r${p.r}.png`;
  return { t: "tile", bg: path.join(th.bg, f), p: path.join(th.tile, f), l: path.join(th.tile, "lit", f), s: +(144 * s).toFixed(2),
    lit: +Math.max(lamp ? 1 : 0, st.l).toFixed(3), glow: +st.l.toFixed(3), q: +Math.max(0, Math.min(1, st.p)).toFixed(3) };
}
function fxScale(ctx, now) {
  const t0 = fx.get(ctx);
  if (!t0) return 1;
  const t = (now - t0) / 1000;
  if (t > 0.55) { fx.delete(ctx); return 1; }
  return 1 + 0.16 * Math.exp(-t / 0.1) * Math.sin(t * 2 * Math.PI / 0.28);   // SF Symbol style bounce
}
function scaleLayers(layers, k) {
  const sc = (v) => 72 + (v - 72) * k;
  return layers.map((L) => {
    if (L.t === "bg" || L.t === "tile" || L.t === "artglow") return L;
    const o = { ...L };
    if (L.t === "img" || L.t === "rr" || L.t === "px") {
      const cx = L.x + L.w / 2, cy = L.y + L.h / 2;
      o.w = L.w * k; o.h = L.h * k; o.x = sc(cx) - o.w / 2; o.y = sc(cy) - o.h / 2;
      if (L.r != null) o.r = L.r * k;
    } else {
      if (L.x != null) o.x = sc(L.x);
      if (L.y != null) o.y = sc(L.y);
      if (L.t === "push") { if (L.dx) o.dx = L.dx * k; if (L.dy) o.dy = L.dy * k; }
      for (const f of ["r", "s", "z", "lw", "sw", "r0"]) if (typeof L[f] === "number") o[f] = L[f] * k;   // a text layer's s is its text, not a size
      if (L.rays) o.rays = L.rays.map((v) => v * k);
    }
    return o;
  });
}
let pressTimer = null;
function kick() { if (!pressTimer) pressTimer = setInterval(pressTick, frameMs()); }
function pressTick() {
  const moving = [...bub.keys()].filter(bubMoving);
  const ids = new Set([...fx.keys(), ...errAnim.keys(), ...moving]);
  ids.forEach((ctx) => {
    const L = baseLayers.get(ctx);
    if (!L) { fx.delete(ctx); bub.delete(ctx); return; }
    if (canFrame(ctx)) face(ctx, L);
  });
  if (!fx.size && !errAnim.size && !moving.length) { clearInterval(pressTimer); pressTimer = null; }
}
const bounce = (ctx) => { fx.set(ctx, Date.now()); kick(); };
const errAnim = new Map();
// something went wrong: an Apple-style shake and a red ✕
function showError(ctx) {
  if (helper && baseLayers.has(ctx)) { errAnim.set(ctx, Date.now()); kick(); }
  else send({ event: "showAlert", context: ctx });
}

function face(ctx, layers) {
  if (!helper) return false;
  baseLayers.set(ctx, layers);
  const now = Date.now();
  layers = dress(ctx, layers);
  const p = pos.get(ctx), st = p ? bubState(ctx, now) : null, th = themeOf(ctx);
  const grow = st ? (feel.get(ctx) || {}).grow ?? 1 : 1;
  const size = st ? B_REST + (B_ON - B_REST) * st.p * grow : 0;
  // the symbol grows along, but less than the glass; rings and covers keep their distance to the rim of the smaller tile
  const fills = layers.some((l) => l.t === "img" || (l.t === "ring" && l.r > 50));
  const pixels = layers.some((l) => l.t === "px");       // at rest exactly as big as the key, or its pixels would blur
  const ik = (st ? (pixels ? 1 : fills ? 0.922 : 0.961) * (1 + (B_ON / B_REST - 1) * 0.6 * st.p * grow) : 1) * fxScale(ctx, now);
  const tileLit = layers.some((l) => l.t === "tilelit"), chosen = layers.some((l) => l.t === "tilelit" && l.on);
  layers = layers.filter((l) => l.t !== "tilelit");
  // error: shake like a wrong passcode on the iPhone, red ✕ for a moment
  const e0 = errAnim.get(ctx);
  if (e0) {
    const te = (now - e0) / 1000;
    if (te > 0.9) errAnim.delete(ctx);
    else {
      const dx = te < 0.5 ? 9 * Math.exp(-te * 5) * Math.sin(te * 2 * Math.PI * 6) : 0;
      layers = [{ t: "sym", n: "xmark.circle.fill", s: 44, w: "medium", c: "#ff453a", m: "pal", pal: ["#ffffff", "#ff453a"], x: 72 + dx, y: 72 }];
    }
  }
  if (ik !== 1 && !(GLASS && st)) layers = scaleLayers(layers, ik);
  if (st) {
    const s = 144 * (GLASS ? B_REST / ik * (st ? 1 + (B_ON / B_REST - 1) * 0.6 * st.p * grow : 1) : size), e = 72 - s / 2;      // the album glow stays inside the glass
    layers = layers.map((l) => l.t === "px" ? { ...l, cx: e, cy: e, cw: s, ch: s, cr: s * 0.26 } : l.t === "artglow" ? { ...l, cx: e, cy: e, cw: s, ch: s, cr: s * 0.26 } : l);
    const tn = (looks.get(ctx) || {}).tint;
    const own = looks.get(ctx) || {};
    if (own.app && !GLASS) {      // without live glass the icon is drawn here: as big as the glass, 824 of its 1024 pixels are the icon
      const w = 144 * size * (own.label ? 0.74 : 1) * 1024 / 824, y = 72 + (!own.label ? 0 : own.labelAt === "top" ? 13.5 : -18) * size / B_REST;
      layers = [own.appOnGlass && !own.label ? bubTile(p, th, size, st, tileLit) : { t: "bg", p: path.join(th.bg, `c${p.c}r${p.r}.png`) }, { t: "img", p: own.app, x: +(72 - w / 2).toFixed(2), y: +(y - w / 2).toFixed(2), w: +w.toFixed(2), h: +w.toFixed(2), dim: 0 }].concat(layers);
    } else layers = [{ ...bubTile(p, th, size, st, tileLit), ...(tn ? { tn } : {}), ...(chosen ? { on: 1 } : {}), ...(GLASS ? { k: +ik.toFixed(4), p1: +st.p.toFixed(3) } : {}) }].concat(layers);
  }
  layers = layers.map((l) => (l.t === "sym" || l.t === "text" || l.t === "claude") && l.sd === undefined ? { ...l, sd: true } : l);
  const spec = JSON.stringify(hosted(ctx, layers));
  if (lastSpec.get(ctx) === spec) { framePending.delete(ctx); return true; }   // nothing changed: don't send the same picture again
  lastSpec.set(ctx, spec);
  const seq = String(++imgSeq);
  expectImg(seq, { ctx, kind: "key" });
  sendSpec(ctx, seq, 144, 144, spec);
  return true;
}
const lastSpec = new Map();   // ctx -> last spec sent
// ---------- visitors: an add-on may lay something over any key. The button below knows nothing of it and works as always ----------
const guests = new Map();     // ctx -> { layers, move: { dx, dy, sx, sy, a } what lies on the glass makes room, under: behind it }
function hosted(ctx, L) {
  const g = guests.get(ctx); if (!g) return L;
  const glass = (l) => l.t === "bg" || l.t === "tile" || l.t === "pill", m = g.move, on = L.filter((l) => !glass(l));
  const mine = m && on.length ? [{ t: "push", cx: 72, cy: 72, dx: +(m.dx || 0).toFixed(1), dy: +(m.dy || 0).toFixed(1), sx: +(m.sx ?? 1).toFixed(3), sy: +(m.sy ?? 1).toFixed(3), a: +(m.a ?? 1).toFixed(2) }, ...on, { t: "pop" }] : on;
  return [...L.filter(glass), ...(g.under ? [...g.layers, ...mine] : [...mine, ...g.layers])];
}
function again(ctx) { if (blankCtx.has(ctx)) blankFace(ctx); else if (volCtx.has(ctx)) drawVol(); else if (baseLayers.has(ctx)) face(ctx, baseLayers.get(ctx)); }
function visit(ctx, layers, how = {}) {
  const bare = GLASS && (blankCtx.has(ctx) || volCtx.get(ctx) === "t"), tell = (on) => { if (bare) { mirrorSent.delete(ctx); lastSpec.delete(ctx); send({ event: "neoMirror", context: ctx, payload: { guest: on } }); } };       // keys without a picture of their own
  if (!layers) { if (guests.delete(ctx)) { tell(false); if (bare) return; framePending.delete(ctx); again(ctx); setTimeout(() => again(ctx), 120); } return; }       // the last picture has to be one without it
  if (!pos.has(ctx) || !helper) return;
  if (!guests.has(ctx)) tell(true);
  guests.set(ctx, { layers, move: how.move, under: how.under }); if (volCtx.has(ctx) || canFrame(ctx)) again(ctx);
}
const BAR = LOOK.BAR;
function barFace(ctx, layers) {
  if (!helper) return false;
  const spec = JSON.stringify([{ t: "bg", p: path.join(themeOf(ctx).tile, "infobar.png") }].concat(layers));
  if (lastSpec.get(ctx) === spec) { framePending.delete(ctx); return true; }
  lastSpec.set(ctx, spec);
  const seq = String(++imgSeq);
  expectImg(seq, { ctx, kind: "bar" });
  sendSpec(ctx, seq, BAR.w, BAR.h, spec);
  return true;
}
function runHelper() {
  helper = spawn(bin, [], { stdio: ["pipe", "pipe", "pipe"] });
  setTimeout(redrawAll, 300);
  let buf = "";
  helper.stdout.on("data", (d) => {
    buf += d;
    const lines = buf.split("\n");
    buf = lines.pop();
    for (const l of lines) {
      if (l.startsWith("IMG ")) { onHelperImage(l); continue; }
      if (l === "EXCL ok") { if (meterPid) meterOk = true; continue; }
      if (l === "EXCL no") { log("meter: per-process mic check not available, keeping the drawn waveform"); stopMeter(); continue; }
      if (l.startsWith("PRIV ")) { onPrivacy(l.slice(5)); continue; }
      if (l === "USED") { claudeActive(); continue; }
      if (l.startsWith("FRONT ")) {
        const [bid, name] = l.slice(6).split("\t");
        const was = claudeFront;
        claudeFront = /claude/i.test(bid || "") || /^claude$/i.test((name || "").trim());
        if (claudeFront !== was) { if (claudeFront) setBadge(0); barCtx.forEach(drawBar); }
        continue;
      }
      if (l.startsWith("OUT ")) { const [name, tr] = l.slice(4).split("\t"); outDev = { name: name || "", tr: tr || "" }; if (typeof drawVol === "function") drawVol(); continue; }
      if (l === "1" || l === "0") {
        mic = l === "1";
        if (armed) {
          if (mic) sawMic = true;
          else if (sawMic) {
            disarm();
            // dictation ended: give Claude time to place the text, then send it
            if (helper && !noSend) helper.stdin.write("sendready\n"); // helper presses Return once the text has landed
            noSend = false;
            continue;
          }
        }
        contexts.forEach(sync);
      }
    }
  });
  helper.stderr.on("data", (d) => log("helper: " + d));
  helper.on("exit", (code) => {
    log("helper exited " + code);
    helper = null; keysOf = null;
    setTimeout(runHelper, 2000);
  });
}

// ---------- usage rings ----------
const ACTION_5H = "usage5h";
const ACTION_7D = "usage7d";
const usageCtx = new Map(); // context -> "5h" | "7d"
const claude = require("./claude")(DATA, log);
let claudeState = claude.status(), usage = claudeState.usage ? claude.usage() : null;
function readUsage() {
  const before = usage;
  usage = claudeState.usage ? claude.usage() : null;
  if (JSON.stringify(usage) === JSON.stringify(before)) return;
  checkLimitAlerts(before, usage);
  drawAllUsage();
  tellApp();
}
setInterval(readUsage, 3000);
// the optional check for the desktop app: after something happened in Claude Code or the Claude app, at most every 10 minutes
const CHECK_EVERY = 10 * 60000;
let checkAt = usage ? usage.at : 0, checking = false, checkNote = "", checkSoon = null, checkWatch = null;
function checkUsage() {
  checkSoon = null;
  if (checking || !conf.check || !claudeState.usage) return;
  checking = true; checkAt = Date.now();
  claude.ask((note) => { checking = false; checkNote = note; if (!note) log("claude check: ok"); readUsage(); tellApp(); });
}
function claudeActive() {
  if (checkSoon || checking || !conf.check || !claudeState.usage) return;
  checkSoon = setTimeout(checkUsage, Math.max(15000, checkAt + CHECK_EVERY - Date.now()));       // a moment later, so the answer you wait for comes first
}
function checkSetup() {
  const on = conf.check && claudeState.usage;
  if (on && !checkWatch) { checkWatch = claude.watch(claudeActive); if (!usage || Date.now() - usage.at > CHECK_EVERY) checkUsage(); }
  if (!on) { if (checkWatch) checkWatch.close(); checkWatch = null; clearTimeout(checkSoon); checkSoon = null; checkNote = ""; }
}

function drawUsage(ctx) {
  const weekly = usageCtx.get(ctx) === "7d";
  face(ctx, LOOK.usageKey(weekly ? "Week" : "5 h", usage && (weekly ? usage.seven_day : usage.five_hour), weekly));
}
let battAC = null, battPct = null;
const ACTION_BAR = "infobar";
const barCtx = new Set();
const conf = { h12: false, monthFirst: false, spotifyId: "", focusMusic: false, check: false, calm: false, levels: false, dark: false, music: false, cider: false };      // from the app
const clock = (d) => { const s = d.toLocaleTimeString(conf.h12 ? "en-US" : "de-DE", { hour: conf.h12 ? "numeric" : "2-digit", minute: "2-digit", hour12: conf.h12 }); return s.replace(/\s?[AP]M$/i, ""); };
function drawBar(ctx) {
  const now = new Date();
  const time = clock(now);
  const draft = noSend && !talking;
  const np = nowPlaying(); lastMusicSig = songSig(np);          // what is drawn, so the next look at the players notices a song that is missing here
  const o = { draft, time, five: usage && usage.five_hour, week: usage && usage.seven_day, listening: armed && mic, err: claudeState.usage ? "No numbers yet" : "Not connected", levels, timer: claudeFront && claudeState.usage ? null : timerPill(), song: claudeFront && claudeState.usage ? null : songInfo(), music: claudeFront && claudeState.usage ? null : np, limits: claudeFront && claudeState.usage,
    flash: barFlash && Date.now() < barFlash.until ? barFlash : null,
    date: now.toLocaleDateString("en-GB", { weekday: "long" }) + "\u0000" + now.toLocaleDateString(conf.monthFirst ? "en-US" : "en-GB", { day: "numeric", month: "long" }) };   // look.js: "Saturday 12 December" like the lock screen
  const bo = barOpt.get(ctx);          // what this page's Infobar should show
  if (bo) {
    if (bo.show === "usage") { o.limits = true; o.timer = o.song = o.music = null; }
    else if (bo.show === "clock") { o.limits = false; o.timer = o.song = o.music = null; }
    else if (bo.show === "music") { o.limits = false; o.timer = null; o.song = songInfo(); o.music = np; }
    else if (bo.show === "timer") { o.limits = false; o.song = o.music = null; o.timer = timerPill(); }
    else if (bo.show === "big" || bo.show === "battery" || bo.show === "text") { o.limits = false; o.timer = o.song = o.music = null; o.extra = { kind: bo.show, text: bo.text, pct: battPct, ac: battAC }; }
    if (bo.dictation === false) o.listening = false;
    if (bo.volume === false && o.flash && o.flash.kind === "volume") o.flash = null;
  }
  const k = barKind(o);
  marqueeTick(k === "song" && tooLong(o.song.name, BAR.titleW, BAR.titleZ));
  if (helper) barCompose(ctx, o);
}
// Infobar transitions, Dynamic Island style: old content shrinks and fades, new content springs in
const barState = new Map();   // ctx -> { kind, layers, trans: { from, t0 } }
let barTransTimer = null;
const barKind = (o) => o.listening ? "listen" : o.flash ? "flash-" + o.flash.kind : o.extra ? "extra-" + o.extra.kind : o.limits ? "normal" : o.song ? "song" : o.timer ? "timer" : o.music ? "music" : "clock";
function barCompose(ctx, o) {
  let layers = LOOK.infobar(o);
  const kind = barKind(o);
  let st = barState.get(ctx);
  if (!st) { st = { kind, layers, trans: null }; barState.set(ctx, st); }
  else if (kind !== st.kind) {
    st.trans = { from: st.trans ? st.lastFrame || st.layers : st.layers, t0: Date.now(), pill: kind !== "normal" };
    st.kind = kind;
    if (!barTransTimer) barTransTimer = setInterval(barTick, frameMs());
  }
  st.layers = layers;
  const dot = privDot();
  if (dot) layers = layers.concat([dot]);
  if (!st.trans) { barFace(ctx, layers); return; }
  const t = (Date.now() - st.trans.t0) / 1000;
  if (t > 0.5) { st.trans = null; barFace(ctx, layers); return; }
  if (!canFrame(ctx)) return;
  const kOut = Math.min(1, t / 0.16);
  const spring = 1 - Math.exp(-t / 0.08) * Math.cos(2 * Math.PI * t / 0.3);   // 0 -> 1 with a small overshoot
  const grow = st.trans.pill ? { sx: 0.7 + 0.3 * spring, sy: 0.82 + 0.18 * spring } : { sx: 0.92 + 0.08 * spring, sy: 0.92 + 0.08 * spring };
  const frame = [
    { t: "push", cx: BAR.cx, cy: BAR.cy, sx: 1 - 0.12 * kOut, sy: 1 - 0.12 * kOut, a: 1 - kOut }, ...st.trans.from, { t: "pop" },
    { t: "push", cx: BAR.cx, cy: BAR.cy, ...grow, a: Math.min(1, t / 0.18) }, ...layers, { t: "pop" },
  ];
  st.lastFrame = frame;
  barFace(ctx, frame);
}
function barTick() {
  let any = false;
  barState.forEach((st, ctx) => { if (st.trans) { any = true; drawBar(ctx); } });
  if (!any) { clearInterval(barTransTimer); barTransTimer = null; }
}
const drawAllBars = () => { barCtx.forEach(drawBar); animate(); };

// speech-like waveform: bars scroll left, new bar comes in on the right
const levels = new Array(14).fill(0.08);
let animTimer = null, env = 0, target = 0, phaseLeft = 0;
function nextLevel() {
  if (--phaseLeft <= 0) {             // switch between a "word" and a short pause
    const talking = Math.random() < 0.75;
    target = talking ? 0.45 + Math.random() * 0.5 : 0.05;
    phaseLeft = talking ? 3 + Math.floor(Math.random() * 6) : 1 + Math.floor(Math.random() * 3);
  }
  env += (target - env) * 0.45;
  const jitter = (Math.random() - 0.5) * 0.35 * env;
  return Math.max(0.06, Math.min(1, env + jitter));
}
// ---- real microphone level for the waveform ----
// The meter is its own little background app next to this file. macOS counts it as part of Liquid Deck when it asks for the microphone.
// It talks to us over UDP on localhost, and the dictation detector ignores its process.
const dgram = require("dgram");
const METER_APP = path.join(__dirname, "Liquid Deck Mic Level.app");
let meterSock = null, meterPid = 0, meterPort = 0, meterPeak = -1, meterOk = false, meterWanted = false, meterPing = null;
function meterSend(msg) { if (meterSock && meterPort) meterSock.send(msg, meterPort, "127.0.0.1"); }
function startMeter() {
  meterWanted = true;
  if (meterSock || !helper) return;
  meterSock = dgram.createSocket("udp4");
  meterSock.on("message", (msg) => {
    const t = msg.toString();
    if (t.startsWith("pid ")) {
      const [, pid, port] = t.split(" ");
      meterPort = parseInt(port, 10);
      if (parseInt(pid, 10) !== meterPid) { meterPid = parseInt(pid, 10); if (helper) helper.stdin.write(`exclude ${meterPid}\n`); }
      return;
    }
    if (t === "denied") { log("meter: microphone access denied (System Settings > Privacy & Security > Microphone > Liquid Deck)"); stopMeter(); return; }
    const v = parseFloat(t);
    if (!isNaN(v)) meterPeak = Math.max(meterPeak, v);
  });
  meterSock.bind(0, "127.0.0.1", () => {
    const port = meterSock.address().port;
    if (!meterWanted || !fs.existsSync(METER_APP)) return stopMeter();
    execFile("/usr/bin/open", ["-g", "-n", METER_APP, "--args", String(port)], (e) => { if (e) log("meter: open failed: " + e.message); });
    meterPing = setInterval(() => meterSend("k"), 300);
  });
}
function stopMeter() {
  meterWanted = false;
  if (meterPing) { clearInterval(meterPing); meterPing = null; }
  meterSend("q");
  if (meterSock) { try { meterSock.close(); } catch (_) {} meterSock = null; }
  meterPort = 0; meterOk = false; meterPeak = -1;
  if (meterPid && helper) helper.stdin.write("exclude 0\n");
  meterPid = 0;
}
function animate() {
  const on = armed && mic && barCtx.size > 0;
  if (on && !animTimer) {
    startMeter();
    animTimer = setInterval(() => {
      let v;
      if (meterOk && meterPeak >= 0) {
        // real level: peak since the last bar, lightly smoothed so it reads like the Claude app's waveform
        env += (meterPeak - env) * 0.6;
        v = Math.max(0.06, Math.min(1, env));
        meterPeak = 0;
      } else v = nextLevel();
      levels.shift(); levels.push(v); barCtx.forEach(drawBar);
    }, 80);
  } else if (!on && animTimer) {
    clearInterval(animTimer); animTimer = null; levels.fill(0.08); env = 0;
    stopMeter();
  }
}
const drawAllUsage = () => { usageCtx.forEach((_, c) => drawUsage(c)); drawAllBars(); };
// keep the clock current
let lastMinute = "";
setInterval(() => { const m = new Date().getMinutes() + ":" + new Date().getHours(); if (m !== lastMinute) { lastMinute = m; drawAllBars(); } }, 1000);

// redraw every 30 s so the pace line stays current
setInterval(drawAllUsage, 30000);

// ---------- Apple Shortcuts lamp ----------
const ACTION_LAMP = "lamp";
const os = require("os");
const lampCtx = new Map(); // context -> { name, status, on, statusOk }
const RUN_SCRIPT = [
  "on run argv",
  "  tell application \"Shortcuts Events\"",
  "    set r to run shortcut (item 1 of argv)",
  "  end tell",
  "  try",
  "    return r as text",
  "  on error",
  "    return \"\"",
  "  end try",
  "end run",
];
// Runs through Shortcuts Events (it already has Home access), falls back to the CLI.
function runShortcut(name) {
  const args = [];
  RUN_SCRIPT.forEach((l) => args.push("-e", l));
  args.push(name);
  return new Promise((resolve, reject) => {
    execFile("/usr/bin/osascript", args, { timeout: 20000 }, (err, out, serr) => {
      if (!err) return resolve(String(out).trim());
      log("osascript: " + ((serr || err.message || "").trim() || (err.killed ? "timed out" : "failed")));
      // fallback: shortcuts command line tool
      const file = path.join(os.tmpdir(), "liquiddeck-" + process.pid + "-" + Date.now() + ".txt");
      execFile("/usr/bin/shortcuts", ["run", name, "--output-path", file], { timeout: 20000 }, (err2, _o, serr2) => {
        let text = "";
        try { text = fs.readFileSync(file, "utf8").trim(); fs.unlinkSync(file); } catch {}
        if (err2) return reject(new Error((serr2 || err2.message || "").trim() || "shortcuts timed out"));
        resolve(text);
      });
    });
  });
}
function parseOn(text) {
  const t = String(text || "").trim().toLowerCase();
  if (/^(on|an|true|yes|ja|1|ein)$/.test(t)) return true;
  if (/^(off|aus|false|no|nein|0)$/.test(t)) return false;
  return null;
}
function lampDraw(ctx) {
  const l = lampCtx.get(ctx);
  if (!l) return;
  send({ event: "setState", context: ctx, payload: { state: l.on ? 1 : 0 } });
  const turnedOn = l.on && l.drawnOn === false;
  l.drawnOn = l.on;
  face(ctx, LOOK.lamp(l.on, (looks.get(ctx) || {}).icon));
  if (turnedOn) bounce(ctx);
  if (l.flashOn !== undefined && l.flashOn !== l.on) flash("lamp", { on: l.on, icon: (looks.get(ctx) || {}).icon, name: (looks.get(ctx) || {}).label || l.name });
  l.flashOn = l.on;
}
async function lampStatus(ctx) {
  const l = lampCtx.get(ctx);
  if (!l || !l.status) return;
  // a failed status shortcut is retried every 2 minutes instead of never
  if (l.statusOk === false && Date.now() - (l.failedAt || 0) < 120000) return;
  try {
    const v = parseOn(await runShortcut(l.status));
    l.statusOk = true;
    if (v !== null && v !== l.on) { l.on = v; lampDraw(ctx); }
  } catch (e) {
    l.statusOk = false; l.failedAt = Date.now(); // no status shortcut yet: follow presses, retry later
    log("lamp status: " + e.message);
  }
}
// no background polling: every Shortcut run shows a spinner in the menu bar
async function lampPress(ctx) {
  const l = lampCtx.get(ctx);
  if (!l) return;
  try {
    const v = parseOn(await runShortcut(l.name));
    l.on = v !== null ? v : !l.on;
    lampDraw(ctx);
    // always confirm with the status shortcut after a press
    l.statusOk = undefined;
    setTimeout(() => lampStatus(ctx), 1500);
  } catch (e) {
    log("lamp: " + e.message);
    showError(ctx);
  }
}

// ---------- Wave Link: buttons that mute a channel or put the app in front into one; dials further below ----------
const ACTION_WAVE = "wave", ACTION_WAVEAPP = "waveapp";
const waveCtx = new Map(), waveApp = new Set();       // context -> id of its channel; those that move an app
const waveWas = new Map();                            // how many waves a button shows, so a sound level redraws only when that changes
const wave = require("./wavelink")({ log, changed: () => { waveDrawAll(); tellStrip(); }, told: () => tellApp(), loud: () => { waveCtx.forEach((_id, c) => waveDraw(c, true)); tellLevels(); } });
const waveDrawAll = () => waveCtx.forEach((_id, c) => waveDraw(c));
function waveDraw(ctx, quiet) {
  const id = waveCtx.get(ctx), c = wave.channel(id), here = !!c && wave.here() === id;
  const loud = conf.levels && !conf.calm ? Math.ceil(wave.loudness(id) * 3) / 3 : -1;       // three waves; -1: no levels
  if (quiet && (waveApp.has(ctx) || waveWas.get(ctx) === loud)) return;
  waveWas.set(ctx, loud); face(ctx, waveApp.has(ctx) ? LOOK.waveApp(c, here) : LOOK.wave(c, here, loud));
}
function wavePress(ctx) {
  const id = waveCtx.get(ctx);
  if (!(waveApp.has(ctx) ? wave.move(id, (ok) => { if (!ok && waveCtx.has(ctx)) showError(ctx); }) : wave.mute(id))) showError(ctx);
}
function waveSet(ctx, m) { waveCtx.set(ctx, m.payload.settings.channel || ""); waveDraw(ctx); waveListen(); }
/// Wave Link only reports how loud those channels are that show it; none while the deck is dark
function waveListen() {
  wave.listen(!conf.levels || conf.dark ? [] : [...(conf.calm ? [] : [...waveCtx].filter(([c]) => !waveApp.has(c)).map(([, id]) => id)), ...stripWaves()]);
}

// ---------- Dictate key animation while recording ----------
let recTimer = null, recLast = 0, recFrames = 0;
let recP = 0, recV = 0;                     // spring: 0 idle ... 1 recording
const recLv = new Array(7).fill(0.08);      // what the bars show, easing towards the microphone level
function recAnimate() {
  if (recTimer || !contexts.size || !(shown() || recP > 0)) return;
  recLast = Date.now(); recFrames = 0;
  recTimer = setInterval(recTick, frameMs());
}
function recTick() {
  const now = Date.now(), on = shown() ? 1 : 0;
  if (!contexts.size) { clearInterval(recTimer); recTimer = null; recP = on; recV = 0; return; }
  if (!helper) return;
  let t = Math.min(0.1, (now - recLast) / 1000); recLast = now;
  const tgt = levels.slice(-7), e = 1 - Math.exp(-t / 0.05);
  for (let i = 0; i < 7; i++) recLv[i] += ((on ? tgt[i] : 0) - recLv[i]) * e;
  const w = 2 * Math.PI / 0.42, z = 0.74;
  while (t > 0) { const h = Math.min(0.004, t); t -= h; recV += (w * w * (on - recP) - 2 * z * w * recV) * h; recP += recV * h; }
  const still = Math.abs(on - recP) < 0.004 && Math.abs(recV) < 0.05;
  if (still) { recP = on; recV = 0; }
  if (still && on && !conf.calm && ++recFrames % 2) return;       // only the waveform moves now: 30 pictures a second are enough
  if (still && !on) { if (GLASS) send({ event: "neoVoice", payload: { v: 0 } }); clearInterval(recTimer); recTimer = null; contexts.forEach((c) => face(c, idleFace(c))); return; }
  // the press spring may be drawing this key right now: it then takes the newest layers along instead of repainting old ones
  if (GLASS) send({ event: "neoVoice", payload: { v: still && !on ? 0 : +(recP * recLv.reduce((a, b) => a + b, 0) / 7).toFixed(3), at: talking || "" } });
  const L = LOOK.dictateMorph(recP, recLv, (holds.get(talking) || {}).icon);
  contexts.forEach((c) => { if (!talks(c)) return; if (canFrame(c)) face(c, L); else baseLayers.set(c, L); });
}

// ---------- Apple-style volume slider (top key = up, bottom key = down) ----------
const { readVolume, setVolume, setMuted } = require("./volume");
const ACTION_VUP = "volup";
const ACTION_VDOWN = "voldown";
const volCtx = new Map(); // context -> "t" | "b"
const STEP = 6.25;        // same 16 steps as the Mac's volume keys
let volTarget = "";        // "mac" = never the Spotify device
let volStep = STEP;
let vol = 50, volMuted = false, volKnown = false;
let disp = 50;             // what the keys currently show (animated)
let vAnim = null;           // { from, to, start, dir }
let volAnimTimer = null, repeatTimer = null, repeatDelay = null, lastUserChange = 0;

// Liquid Deck's window draws the glass itself (Apple's real one, live). It gets what lies on the glass as a clear picture, and the glass's size and light
let mirrorOn = false;
const mirrorT = new Map(), mirrorSent = new Map();      // ctx -> timer, last contents
function sendSpec(ctx, seq, w, h, spec) {
  if (GLASS) { imgWaiting.delete(seq); glassNow(ctx, spec); return; }
  helper.stdin.write(`spec ${seq} ${w} ${h} ${spec}\n`);
  if (mirrorOn) mirrorSoon(ctx);
}
// Liquid Deck draws all the glass itself, for the Neo and its window: it only needs the glass's state and a clear picture of what lies on it
function glassNow(ctx, spec) {
  const bar = barCtx.has(ctx), L = JSON.parse(spec), g = L.find((l) => l.t === "tile") || L.find((l) => l.t === "pill");
  if (g) send({ event: "neoMirror", context: ctx, payload: { glass: g.t === "tile" ? { s: g.s, lit: g.lit, on: g.on || 0, p: g.p1, k: g.k } : { w: g.w, h: g.h, cy: g.cy, lit: g.glow, p: pill.p, lv: volMuted ? 0 : +(disp / 100).toFixed(4) } } });
  const under = bar ? L.filter((l) => l.t === "img" && l.x === 0 && l.y === 0 && l.w === BAR.w) : [];
  const on = JSON.stringify(L.filter((l) => l.t !== "bg" && l.t !== "tile" && l.t !== "pill" && !under.includes(l)));
  if (mirrorSent.get(ctx) === on) { framePending.delete(ctx); return; }
  mirrorSent.set(ctx, on);
  const seq = String(++imgSeq);
  expectImg(seq, { ctx, kind: "mirror" });
  helper.stdin.write(`mirrorclear ${seq} ${bar ? BAR.w : 144} ${bar ? BAR.h : 144} ${on}\n`);
}
function mirrorSoon(ctx) {
  if (blankCtx.has(ctx)) return;
  const bar = barCtx.has(ctx);
  if (bar) clearTimeout(mirrorT.get(ctx)); else if (mirrorT.has(ctx)) return;       // keys: at most 40 a second, always the newest
  mirrorT.set(ctx, setTimeout(() => { mirrorT.delete(ctx); mirrorNow(ctx, bar); }, bar ? 130 : 25));
}
function mirrorNow(ctx, bar) {
  const spec = lastSpec.get(ctx);
  if (!helper || !mirrorOn || !spec) return;
  const ask = (cmd, w, h, sp) => { const seq = String(++imgSeq); expectImg(seq, { ctx, kind: "mirror" }); helper.stdin.write(`${cmd} ${seq} ${w} ${h} ${sp}\n`); };
  if (bar) return ask("mirror", BAR.w, BAR.h, spec);
  const L = JSON.parse(spec), g = L.find((l) => l.t === "tile") || L.find((l) => l.t === "pill");
  if (!g) return ask("mirror", 144, 144, spec);         // no separate glass: the whole picture
  const glass = g.t === "tile" ? { s: g.s, lit: g.lit, tn: g.tn || "" } : { w: g.w, h: g.h, cy: g.cy, lit: g.glow, lv: volMuted ? 0 : +(disp / 100).toFixed(4), tn: g.fc || "" };
  send({ event: "neoMirror", context: ctx, payload: { glass } });
  const on = JSON.stringify(L.filter((l) => l.t !== "bg" && l.t !== "tile" && l.t !== "pill"));
  if (mirrorSent.get(ctx) === on) return;
  mirrorSent.set(ctx, on);
  ask("mirrorclear", 144, 144, on);
}
function onHelperImage(line) {
  const sp = line.indexOf(" ", 4);
  const seq = line.slice(4, sp), b64 = line.slice(sp + 1);
  const e = imgWaiting.get(seq);
  imgWaiting.delete(seq);
  if (!e) return;
  if (e.kind === "mirror") { if (GLASS) framePending.delete(e.ctx); if (mirrorOn || GLASS) send({ event: "neoMirror", context: e.ctx, payload: { image: "data:image/png;base64," + b64 } }); return; }
  framePending.delete(e.ctx);
  const uri = "data:image/png;base64," + b64;
  if (e.kind === "bar") send({ event: "setFeedback", context: e.ctx, payload: { face: uri } });
  else send({ event: "setImage", context: e.ctx, payload: { image: uri } });
}

// The pill pops open once like the buttons, then only the level moves. At 0 and 100 % it gives a little and eases back
const PILL_GIVE = 0.05;
const pill = { p: 0, v: 0, l: 0, e: 0, ev: 0, dir: 1, until: 0, give: 0, last: 0 };
function pillLimit(dir) { pill.dir = dir; pill.give = Date.now() + (repeatTimer ? 220 : 90); }   // held at the limit: stays there, no pulsing
function pillStep(on) {
  const now = Date.now(), P = pill;
  let t = Math.min(0.1, (now - (P.last || now)) / 1000); P.last = now;
  const w = 2 * Math.PI / (on ? 0.30 : 0.40), z = on ? 0.62 : 0.8, we = 2 * Math.PI / 0.34, give = now < P.give ? PILL_GIVE : 0;
  while (t > 0) {
    const h = Math.min(0.004, t); t -= h;
    P.v += (w * w * (on - P.p) - 2 * z * w * P.v) * h; P.p += P.v * h;
    P.ev += (we * we * (give - P.e) - 2 * we * P.ev) * h; P.e += P.ev * h;
    P.l += (on - P.l) * (1 - Math.exp(-h / (on ? 0.05 : 0.16)));
  }
  const still = !give && Math.abs(on - P.p) < 0.004 && Math.abs(P.v) < 0.05 && Math.abs(P.e) < 0.0015 && Math.abs(P.ev) < 0.03 && Math.abs(on - P.l) < 0.01;
  if (still) { P.p = P.l = on; P.v = P.e = P.ev = 0; }
  return still;
}
function drawPill(level) {
  const volHeld = [...volCtx.keys()].some((c) => held.has(c));
  const still = pillStep(volHeld || Date.now() < pill.until ? 1 : 0);
  const s = 0.88 + 0.12 * pill.p * ((feel.get([...volCtx.keys()][0]) || {}).grow ?? 1), e = Math.max(-0.12, Math.min(0.12, pill.e));
  const h = Math.min(580 * s * (1 + e), 672), w = 176 * s * (1 - e * 0.8), cy = 338 - pill.dir * (h - 580 * s) / 2;   // stretches towards the pressed side
  volCtx.forEach((which, ctx) => {
    if (!canFrame(ctx)) return;
    const th = themeOf(ctx), at = pos.get(ctx) || { c: 0, r: which === "t" ? 0 : 1 }, c = at.c, pair = at.r >> 1, fc = (looks.get(ctx) || {}).tint;
    const L = [{ t: "pill", top: which === "t", bg: path.join(th.bg, `c${c}r${at.r}.png`), p: path.join(th.dir, `pill-c${c}${pair ? "b" + pair : ""}.png`),
      lv: +(volMuted ? 0 : level / 100).toFixed(4), ...(fc ? { fc } : {}),
      w: +w.toFixed(2), h: +h.toFixed(2), cy: +cy.toFixed(2), glow: +pill.l.toFixed(3), q: +Math.max(0, Math.min(1, pill.p)).toFixed(3) }];
    if (which === "b") L.push({ ...(GLASS ? pillSymbolAt(154.88, 510.4, 338, level, volMuted) : pillSymbolAt(w, h, cy, level, volMuted)), ...(fc && !volMuted && level > 20 ? { c: "#ffffffe6" } : {}) }, ...remoteBadge());
    const spec = JSON.stringify(hosted(ctx, L));
    if (lastSpec.get(ctx) === spec) { framePending.delete(ctx); return; }
    lastSpec.set(ctx, spec);
    const seq = String(++imgSeq);
    expectImg(seq, { ctx, kind: "key" });
    sendSpec(ctx, seq, 144, 144, spec);
  });
  if (still && !volHeld && !vAnim && Date.now() >= pill.until && volAnimTimer) { clearInterval(volAnimTimer); volAnimTimer = null; }
}
const SHRINK_AFTER_MS = 1500;

function drawVol() {
  let level = disp;
  if (vAnim) {
    const p = Math.min(1, (Date.now() - vAnim.start) / 250);
    level = vAnim.from + (vAnim.to - vAnim.from) * (1 - Math.pow(1 - p, 3));
    disp = level;
    if (p >= 1) { vAnim = null; disp = vol; level = vol; }
  }
  if (helper) drawPill(Math.max(0, Math.min(100, level)));
}
function remoteBadge() {
  const rv = remoteVol();
  return rv ? [{ t: "circ", x: 118, y: 120, r: 16, c: "#00000026" }, { t: "circ", x: 118, y: 118, r: 16, c: "#ffffff30", sc: "#ffffff70", sw: 1 },
    { t: "sym", n: LOOK.deviceSym(rv.type), s: 14, w: "semibold", c: "#ffffff", x: 118, y: 118 }] : [];
}
function wake() {
  if (!volAnimTimer) pill.last = Date.now();
  pill.until = Date.now() + SHRINK_AFTER_MS;   // stays open between taps
  if (!volAnimTimer) volAnimTimer = setInterval(drawVol, frameMs());
}

function pillSymbolAt(w, h, cy, level, muted) {
  const gy = cy + h / 2 - 0.656 * w;                 // glyph centre, canvas points
  const y = (gy - 388) / 2, z = 0.15 * w;            // bottom key pixels
  const lv = muted ? 0 : level / 100;
  const c = lv > 0.2 ? "#858585" : "#9e9e9e";
  const out = outSym();
  // the speaker box is tall and narrow: bigger and lighter so its two drivers stay open at this size
  if (out === "hifispeaker") return { t: "sym", n: out, s: z * 1.4, w: "medium", c, x: 72, y, sd: false };
  if (out) return { t: "sym", n: out, s: z * 1.05, w: "semibold", c, x: 72, y, sd: false };
  if (muted || lv === 0) return { t: "sym", n: "speaker.slash.fill", s: z, w: "semibold", c, x: 72, y, sd: false };
  return { t: "sym", n: "speaker.wave.3.fill", s: z, w: "semibold", c, x: 72, y, v: lv, sd: false };
}
function animateTo(target, dir) {
  vAnim = { from: disp, to: target, start: Date.now(), dir };
  flash("volume", { level: target, muted: volMuted, device: remoteVol(), out: outSym() });
  wake();
  drawVol();
}
// the newest value wins: a dial asks for more steps than macOS can follow
let macNext = null, macBusy = false;
async function setMacVolume(v) {
  macNext = v;
  if (macBusy) return;
  macBusy = true;
  while (macNext !== null) { const x = macNext; macNext = null; await setVolume(x).catch((e) => log("volume: " + e.message)); }
  macBusy = false;
}
async function volChange(delta, step = volStep) {
  lastUserChange = Date.now();
  const rv = remoteVol();
  if (rv) {   // music plays on another device: the slider controls that device
    const target = Math.max(0, Math.min(100, Math.round((vol + delta) / volStep) * volStep));
    if (target === vol) { pillLimit(delta > 0 ? 1 : -1); flash("volume", { level: vol, device: rv }); wake(); return; }
    vol = target; volMuted = false; rv.volume = target;
    animateTo(target, delta > 0 ? 1 : -1);
    setRemoteVolume(target);
    return;
  }
  const target = Math.max(0, Math.min(100, Math.round((vol + delta) / volStep) * volStep));
  const wasMuted = volMuted;
  if (target === vol && !wasMuted) {
    // already at the limit: rubber-band like iOS
    pillLimit(delta > 0 ? 1 : -1);
    flash("volume", { level: vol, muted: volMuted, out: outSym() });
    wake();
    return;
  }
  vol = target; volMuted = false;
  animateTo(target, delta > 0 ? 1 : -1);
  setMacVolume(target);
}
function volStopRepeat() { clearTimeout(repeatDelay); clearInterval(repeatTimer); repeatDelay = repeatTimer = null; }
async function volPoll() {
  if ((volCtx.size === 0 && !stripHas("vol")) || vAnim || repeatTimer || Date.now() - lastUserChange < 1500) return;
  if (remoteVol()) return;            // showing the other device's volume
  const asked = Date.now();
  try {
    const r = await readVolume();
    if (r.vol === null || lastUserChange >= asked) return;            // macOS takes 0.2 s: if someone turned it meanwhile, the answer is an old one
    if (!volKnown) { volKnown = true; vol = disp = r.vol; volMuted = r.muted; drawVol(); return; }
    // macOS rounds the volume (56.25 -> 56): small differences are ours, adopt silently
    if (Math.abs(r.vol - vol) < 2 && r.muted === volMuted) { vol = disp = r.vol; return; }
    if (r.vol !== vol || r.muted !== volMuted) {
      const dir = r.vol > vol ? 1 : -1;
      vol = r.vol; volMuted = r.muted;
      animateTo(r.vol, dir);
    }
  } catch (e) { log("volume read: " + e.message); }
}
setInterval(volPoll, 1000);

// ---------- Spotify + Focus ----------
const { spotifyRead, spotifyCmd, artFile } = require("./spotify");
const ACTION_FOCUS = "focus";
const focusCtx = new Set();
const downAt = new Map();
const holdTimers = new Map(), longDone = new Set();
// hold: next song / cancel the timer, fired at 0.45 s while the key is still down
function longPress(ctx) {
  const p = playerOf(ctx);
  if (p) p.skip(ctx);
  else if (focusCtx.has(ctx)) focusHold(ctx);
  else if (addons.has(ctx)) addons.on(ctx, "hold");
}

// ---- Spotify, Apple Music and Cider: what one plays, its buttons, and how the cover moves on them ----
const SP_PLAY = 92, SP_PAUSE = 76, SP_DIM = 0.22;   // leaves the glass tile rim visible around the cover
function player(id, name, o) {
  const P = { id, name, app: o.app, ctx: new Set(), now: null, art: null, paused: null, holdUntil: 0, playedAt: 0, last: null, state: "off", tick, tap, skip, step, settle, known: false };
  let size = SP_PLAY, dim = 0, anim = null, skipping = null, lastTrack = null, timer = null, busy = false, again = false, nextAt = 0;
  function spring(paused) {
    P.paused = paused;
    anim = { from: size, to: paused ? SP_PAUSE : SP_PLAY, dFrom: dim, dTo: paused ? SP_DIM : 0, t0: Date.now() };
    kick();
  }
  function state(now) {
    if (anim) {
      const t = (now - anim.t0) / 1000;
      if (t > 0.6) { size = anim.to; dim = anim.dTo; anim = null; }
      else {
        const e = Math.exp(-t / 0.075) * (1 + t / 0.075);                     // critically damped: smooth, no bounce
        size = anim.to + (anim.from - anim.to) * e;
        dim = anim.dTo + (anim.dFrom - anim.dTo) * Math.exp(-t / 0.08);
      }
    }
    let slide = null;
    if (skipping) {
      const t = (now - skipping.t0) / 1000;
      const kOut = Math.min(1, t / 0.22), eOut = 1 - Math.pow(1 - kOut, 3);
      if (skipping.phase === "out" && (P.art !== skipping.old || t > 2.5)) { skipping.phase = "in"; skipping.tIn = now; }
      if (skipping.phase === "out") slide = { old: skipping.old, oldDx: -90 * eOut, oldOp: 1 - eOut, dx: 0, op: 0 };
      else {
        const ti = (now - skipping.tIn) / 1000, kIn = Math.min(1, ti / 0.3), eIn = 1 - Math.pow(1 - kIn, 3);
        slide = { old: skipping.old !== P.art ? skipping.old : null, oldDx: -90 * eOut, oldOp: 1 - eOut, dx: 90 * (1 - eIn), op: Math.min(1, ti / 0.15) };
        if (ti > 0.32 && kOut >= 1) { skipping = null; slide = null; }
      }
    }
    return { size, dim, slide };
  }
  function draw() {
    const running = P.now && P.now.running;
    if (!P.art || typeof P.art !== "string") { P.ctx.forEach((c) => face(c, o.plain ? LOOK.player({ running, sym: o.plain, paused: P.paused && !!P.now && !!P.now.name, token: P.state === "token" }) : LOOK.spotify({ running, art: null }))); return; }
    const st = state(Date.now());
    const animating = anim || skipping;
    P.ctx.forEach((c) => { if (!animating || canFrame(c)) face(c, LOOK.spotify({ running, art: P.art, size: st.size, dim: st.dim, slide: st.slide, remote: o.remote ? o.remote() : null })); });
  }
  function kick() {
    if (timer) return;
    timer = setInterval(() => {
      if (!P.art) { state(Date.now()); skipping = null; }          // no cover, nothing slides
      draw();
      if (!anim && !skipping) { clearInterval(timer); timer = null; draw(); }
    }, frameMs());
  }
  /// asks the app. now: don't wait until it is due. look: also if nothing on the page shows it, after a change under Connections
  async function tick(now, look) {
    if (busy) { again = again || now === true; return; }
    if ((!o.wanted() && !look) || (now !== true && Date.now() < nextAt - 100)) return;
    busy = true;
    try {
      P.now = await o.app.read();
      P.art = P.now.running && (o.plain || P.now.art) ? await o.app.art(P.now, path.join(DATA, "art")).catch((e) => { log("art: " + e.message); return null; }) : null;
      mood(P.now.running ? "on" : "closed");
    } catch (e) {
      if (!o.plain) log(id + ": " + e.message);
      else { P.now = null; P.art = null; mood(e.code === "token" ? "token" : e.code === "-1743" ? "denied" : "error", e.code); }
    }
    busy = false; P.seen = Date.now(); P.known = true;
    if (P.now && P.now.playing) P.playedAt = P.seen;
    if (o.plain) nextAt = P.seen + (P.state !== "on" ? 10000 : P.seen - P.playedAt > 60000 ? 6000 : 2000) * (conf.calm ? 1.5 : 1);       // hardly anything while nothing plays
    settle();
    if (again) { again = false; tick(true); }
  }
  /// what the app says about the connection, and one line in the log when that changes
  function mood(s, code) {
    if (s === P.state) return;
    P.state = s; P.last = null;
    if (o.plain) { if (code) log(`${id}: ${code}`); tellApp(); }
  }
  function settle() {
    const album = (lead().art) || "";
    if (GLASS && albumSent !== album) { albumSent = album; send({ event: "neoAlbum", payload: { art: albumSent } }); }
    if (!helper || (P.art && typeof P.art !== "string")) return;
    const pausedNow = !!(P.now && !P.now.playing);
    if (P.paused === null) { P.paused = pausedNow; size = pausedNow ? SP_PAUSE : SP_PLAY; dim = pausedNow ? SP_DIM : 0; }
    // right after a press, the app still reports the old state for a moment: don't spring back and forth
    else if (pausedNow !== P.paused && Date.now() > P.holdUntil) spring(pausedNow);
    // new song: Dynamic Island moment on the Infobar
    const track = P.now && P.now.running ? `${P.now.name}\u0000${P.now.artist}` : null;
    if (track && lastTrack !== null && track !== lastTrack && lead() === P) showBanner(P);
    if (track) lastTrack = track;
    const musicSig = songSig(nowPlaying());
    if (musicSig !== lastMusicSig) { lastMusicSig = musicSig; barCtx.forEach(drawBar); }
    const sig = JSON.stringify([P.now && P.now.running, P.art, P.paused, o.remote ? o.remote() : null, ...(o.plain ? [P.state, !!P.now && !!P.now.name] : [])]);
    if (sig === P.last && !anim && !skipping) return;
    P.last = sig;
    draw();
    if (skipping || anim) kick();
  }
  const soon = () => setTimeout(() => tick(true), 300);
  const wrong = (e, ctx) => { log(id + ": " + e.message); if (ctx) showError(ctx); };
  let waiting = null;
  function open(ctx) {
    execFile("/usr/bin/open", o.app.open, (e) => {
      if (e) return wrong(new Error("could not be opened"), ctx);
      const until = Date.now() + 20000; clearInterval(waiting);          // an app takes a while until it answers
      waiting = setInterval(() => { if ((P.now && P.now.running) || Date.now() > until) { clearInterval(waiting); waiting = null; } else tick(true); }, 2000);
    });
  }
  async function tap(ctx) {
    // closed: a press opens it, like the play key of a keyboard does. Only a press, asking never does. What we know can be 15 seconds old
    if (o.plain && P.now && !P.now.running) {
      let now; try { now = await o.app.read(); } catch (e) { return wrong(e, ctx); }
      if (!now.running) return open(ctx);
      P.now = now; P.seen = Date.now(); P.paused = !now.playing; mood("on");
    }
    if (helper && (typeof P.art === "string" || (o.plain && P.now)) && P.paused !== null) { spring(!P.paused); P.holdUntil = Date.now() + 2500; }   // respond instantly, the app confirms a moment later
    o.app.cmd("play").then(soon).catch((e) => wrong(e, ctx));
  }
  function skip(ctx) {
    if (helper && typeof P.art === "string") { skipping = { t0: Date.now(), old: P.art, phase: "out" }; kick(); }
    o.app.cmd("next").then(soon).catch((e) => wrong(e, ctx));
  }
  function step(n) { o.app.cmd(n > 0 ? "next" : "prev").then(soon).catch((e) => wrong(e)); }
  return P;
}
const spot = player("spotify", "Spotify", { remote: () => spRemote, wanted: () => spot.ctx.size > 0 || stripHas("spotify") || spotBar(),
  app: { read: spotifyRead, art: (n, dir) => artFile(n.art, dir), cmd: (c) => spotifyCmd({ play: "playpause", next: "next track", prev: "previous track" }[c]) } });
// a button of theirs, or the song dial and an Infobar with a song if that was switched on under Connections. Nobody else makes us ask, and nobody asks in the dark
const songBar = () => [...barCtx].some((c) => ["auto", "music"].includes((barOpt.get(c) || {}).show || "auto"));
// "Spotify first" also on a page that only has an Infobar, once another app may show its songs there. known: never the first one to ask macOS for Spotify
const spotBar = () => spot.known && !conf.dark && others.some((p) => conf[p.id]) && songBar();
const other = (id, name, plain) => { const p = player(id, name, { app: players[id], plain, wanted: () => !conf.dark && (p.ctx.size > 0 || (conf[id] && (stripHas("spotify") || songBar()))) }); return p; };
const others = [other("music", "Apple Music", "music.quarternote.3"), other("cider", "Cider", "music.note.list")];
const CIDER_TOK = path.join(DATA, "cider-token.json");
const playerOf = (ctx) => [spot, ...others].find((p) => p.ctx.has(ctx));
const fresh = (p) => !!p.now && p.now.running && (p === spot ? spot.ctx.size > 0 || stripHas("spotify") || spotBar() : Date.now() - p.seen < 20000 && !conf.dark && (p.ctx.size > 0 || conf[p.id]));
/// whose song the Infobar and the dial show: the one that plays, Spotify first. If none does, the one that played last. Always Spotify if nobody uses another
function lead() {
  const l = [spot, ...others].filter(fresh);
  return l.find((p) => p.now.playing) || l.filter((p) => p.now.name).sort((a, b) => b.playedAt - a.playedAt)[0] || spot;
}
const showPlayer = (p) => { p.last = null; if (p !== spot && p.known) p.settle(); p.tick(true); };
let bannerTimer = null, spBanner = null, lastMusicSig = "", albumSent = "";
const bannerBars = new Array(6).fill(0.3), bannerTargets = new Array(6).fill(0.3);
let bannerRetarget = 0;
function showBanner(p) {
  spBanner = { until: Date.now() + 4000, p };
  if (bannerTimer) return;
  bannerTimer = setInterval(() => {
    if (Date.now() - bannerRetarget > 140) { bannerRetarget = Date.now(); for (let i = 0; i < bannerBars.length; i++) bannerTargets[i] = 0.2 + Math.random() * 0.8; }
    for (let i = 0; i < bannerBars.length; i++) bannerBars[i] += (bannerTargets[i] - bannerBars[i]) * 0.25;
    if (Date.now() > spBanner.until) { spBanner = null; clearInterval(bannerTimer); bannerTimer = null; }
    barCtx.forEach(drawBar);
  }, conf.calm ? 50 : 32);
}
// music as a permanent Live Activity while it plays
// scrolling titles: phase in seconds since the title appeared; the bar redraws ~30x/s while a long title is shown
let marqueeTitle = "", marqueeT0 = 0, marqueeTimer = null;
function marqueePhase(title) {
  if (title !== marqueeTitle) { marqueeTitle = title; marqueeT0 = Date.now(); }
  return (Date.now() - marqueeT0) / 1000;
}
function marqueeTick(on) {
  if (on && !marqueeTimer) marqueeTimer = setInterval(() => barCtx.forEach(drawBar), conf.calm ? 50 : 32);
  else if (!on && marqueeTimer) { clearInterval(marqueeTimer); marqueeTimer = null; }
}
const tooLong = (t, px, z) => (t || "").length * z * 0.58 > px;   // rough SF Pro width estimate
const KEEP_PAUSED_MS = 5 * 60 * 1000;   // like the Lock Screen: a paused song stays a while
const songSig = (np) => JSON.stringify(np && { ...np, mq: 0 });
const songOf = (p) => ({ name: p.now.name, artist: p.now.artist, art: typeof p.art === "string" ? p.art : null });
function nowPlaying() {
  const p = lead(), sp = p.now;
  if (!sp || !sp.running || !sp.name) return null;
  if (sp.playing) p.playedAt = Date.now();
  else if (Date.now() - p.playedAt > KEEP_PAUSED_MS) return null;
  return { ...songOf(p), paused: !sp.playing, mq: marqueePhase(sp.name || "") };
}
setInterval(() => { const p = lead(), rest = Date.now() - p.playedAt; if (p.now && !p.now.playing && p.playedAt && rest > KEEP_PAUSED_MS && rest < KEEP_PAUSED_MS + 3000) barCtx.forEach(drawBar); }, 2000);
function songInfo() {
  const p = spBanner && spBanner.p;
  if (!p || !p.now || !p.now.running) return null;
  return { ...songOf(p), bars: bannerBars.slice(), mq: marqueePhase(p.now.name || "") };
}
setInterval(() => { spot.tick(); others.forEach((p) => p.tick()); }, 2000);

const FOCUS_PRESETS = [5, 15, 25, 50];
const FOCUS_FILE = path.join(DATA, "focus-minutes.txt");
let FOCUS_MIN = 25;
try { const v = parseInt(fs.readFileSync(FOCUS_FILE, "utf8"), 10); if (v >= 1 && v <= 180) FOCUS_MIN = v; } catch (_) {}
let fPreviewUntil = 0, presetTimer = null;
let fTotal = FOCUS_MIN * 60, fLeft = fTotal, fRunning = false, fEnd = 0, fDone = false;
let fDrawnRunning = null;
function focusInfo() {
  const leftMs = fRunning ? Math.max(0, fEnd - Date.now()) : fLeft * 1000;
  const left = Math.ceil(leftMs / 1000);
  const end = fRunning ? clock(new Date(fEnd)) : "";
  return { left, total: fTotal, frac: fTotal ? Math.min(1, leftMs / (fTotal * 1000)) : 0, running: fRunning, done: fDone, end, preview: Date.now() < fPreviewUntil ? FOCUS_MIN : 0,
    glow: fDone ? 0.5 + 0.5 * Math.sin(Date.now() / 450) : 0 };
}
// shown on the Infobar while the timer is active (like a Live Activity)
function timerPill() {
  if (fDone) return { state: "done" };
  if (!fRunning && fLeft === fTotal) return null;
  const o = focusInfo();
  return { state: fRunning ? "run" : "pause", frac: o.frac, text: `${Math.floor(o.left / 60)}:${String(o.left % 60).padStart(2, "0")}` };
}
function focusDraw() {
  const o = focusInfo();
  const changed = fDrawnRunning !== null && fDrawnRunning !== fRunning;
  fDrawnRunning = fRunning;
  if (changed) setTimeout(() => focusCtx.forEach(bounce), 0);
  focusCtx.forEach((c) => { face(c, LOOK.focus(o)); });
}
const missingShortcuts = new Set();
function focusShortcut(name) {   // optional "Focus On" / "Focus Off" shortcuts; stop trying once we know they don't exist
  if (missingShortcuts.has(name)) return;
  runShortcut(name).catch((e) => { if (/Can.t get shortcut/i.test(String(e && e.message || e))) missingShortcuts.add(name); });
}
let fLastSec = -1, fTold = false;
setInterval(() => {
  if (fRunning) {
    fLeft = Math.max(0, Math.ceil((fEnd - Date.now()) / 1000));
    if (fEnd - Date.now() <= 0) {
      fRunning = false; fDone = true; fLeft = 0;
      execFile("/usr/bin/afplay", ["/System/Library/Sounds/Glass.aiff"], () => {});
      focusShortcut("Focus Off");
      focusMusic("stop");
      setTimeout(() => focusCtx.forEach(bounce), 0);
      barCtx.forEach(drawBar);
    }
  }
  if (fRunning !== fTold) { fTold = fRunning; tellApp(); }      // the app keeps the deck on meanwhile
  // smooth ring while running, soft glow when done
  if ((fRunning || fDone) && focusCtx.size) focusDraw();
  if (fRunning && fLeft !== fLastSec) { fLastSec = fLeft; barCtx.forEach(drawBar); }
}, 200);
let fPausedMs = 0;
function focusShort() {
  if (fDone) { fDone = false; fLeft = fTotal; fPausedMs = 0; focusDraw(); barCtx.forEach(drawBar); return; }
  if (fRunning) { fRunning = false; fPausedMs = Math.max(0, fEnd - Date.now()); fLeft = Math.ceil(fPausedMs / 1000); focusShortcut("Focus Off"); focusMusic("pause"); }
  else { focusMusic(fPausedMs ? "resume" : "start"); fRunning = true; fEnd = Date.now() + (fPausedMs || fLeft * 1000); focusShortcut("Focus On"); }
  focusDraw();
  barCtx.forEach(drawBar);
}
// idle: holding steps through 5 / 15 / 25 / 50 min while the key is down
function focusPresetStep() {
  FOCUS_MIN = FOCUS_PRESETS[(FOCUS_PRESETS.indexOf(FOCUS_MIN) + 1) % FOCUS_PRESETS.length];
  fTotal = fLeft = FOCUS_MIN * 60;
  try { fs.writeFileSync(FOCUS_FILE, String(FOCUS_MIN)); } catch (_) {}
  fPreviewUntil = Date.now() + 1800;
  flash("timerset", { title: FOCUS_MIN + " min", sub: "Focus timer · tap to start" }, 1800);
  focusDraw();
  focusCtx.forEach(bounce);
  setTimeout(() => { if (Date.now() >= fPreviewUntil) focusDraw(); }, 1850);
}
function focusHold(ctx) {
  if (fDone) { fDone = false; fLeft = fTotal; fPausedMs = 0; focusShort(); return; }   // done: start the same length again
  if (fRunning || fPausedMs > 0) { focusLong(); return; }                               // running / paused: cancel
  focusPresetStep();
  clearInterval(presetTimer);
  presetTimer = setInterval(() => { if (!held.has(ctx)) { clearInterval(presetTimer); presetTimer = null; return; } focusPresetStep(); }, 750);
}
function focusLong() {
  const was = fRunning, wasPaused = !fRunning && fPausedMs > 0;
  fRunning = false; fDone = false; fLeft = fTotal; fPausedMs = 0;
  if (was || wasPaused) { focusShortcut("Focus Off"); focusMusic("stop"); }
  focusDraw();
  barCtx.forEach(drawBar);
}

// =============== Spotify Connect: bring playback from the phone to this Mac ===============
// Uses Spotify's Web API (Premium and your own free developer app). The app passes your Client ID; you log in from its Connections page.
const SPOT_TOK = path.join(DATA, "spotify-token.json");
const SPOT_PORT = 47812, SPOT_REDIRECT = `http://127.0.0.1:${SPOT_PORT}/callback`;
let spotTok = null; try { spotTok = JSON.parse(fs.readFileSync(SPOT_TOK, "utf8")); } catch (_) {}
let spotVerifier = null, spotServer = null, spRemote = null, macName = null;
const spotClientId = () => conf.spotifyId;
let spotNote = "";      // what the Connections page says: "", "waiting" or "failed"
execFile("/usr/sbin/scutil", ["--get", "ComputerName"], (e, o) => { if (!e) macName = String(o).trim(); });
const spotPage = (t, sub) => `<!doctype html><meta charset="utf-8"><title>${t}</title><body style="background:#000;color:#fff;font:15px -apple-system;display:grid;place-items:center;height:100vh;margin:0"><div style="text-align:center"><div style="font-size:44px">${t.includes("connected") ? "✓" : "✕"}</div><h2 style="font-weight:600">${t}</h2><p style="color:#999">${sub}</p></div>`;
function ensureSpotServer() {
  if (spotServer) return;
  spotServer = require("http").createServer(async (req, res) => {
    const u = new URL(req.url, SPOT_REDIRECT);
    if (u.pathname !== "/callback") { res.writeHead(404); res.end(); return; }
    const code = u.searchParams.get("code");
    const ok = code && spotVerifier ? await spotToken({ grant_type: "authorization_code", code, redirect_uri: SPOT_REDIRECT, code_verifier: spotVerifier }) : false;
    res.writeHead(200, { "content-type": "text/html; charset=utf-8" });
    res.end(ok ? spotPage("Spotify connected", "You can close this tab. Tap the album cover while music plays on your phone to bring it to your Mac.")
               : spotPage("Spotify login failed", "Go back to Liquid Deck and try again."));
    spotNote = ok ? "" : "failed"; tellApp();
    if (ok) { log("spotify connect: logged in"); pollSpotDevice(); setTimeout(() => { try { spotServer.close(); } catch (_) {} spotServer = null; }, 2000); }
  });
  spotServer.on("error", (e) => log("spotify connect server: " + e.message));
  spotServer.listen(SPOT_PORT, "127.0.0.1");
}
function spotLogin() {
  const id = spotClientId();
  if (!id) return;
  spotNote = "waiting"; tellApp();
  const crypto = require("crypto");
  spotVerifier = crypto.randomBytes(48).toString("base64url");
  const challenge = crypto.createHash("sha256").update(spotVerifier).digest("base64url");
  ensureSpotServer();
  const url = "https://accounts.spotify.com/authorize?" + new URLSearchParams({ client_id: id, response_type: "code", redirect_uri: SPOT_REDIRECT,
    code_challenge_method: "S256", code_challenge: challenge, scope: "user-read-playback-state user-modify-playback-state" });
  execFile("/usr/bin/open", [url], () => {});
}
async function spotToken(params) {
  if (!spotClientId()) return false;             // the app has not passed it yet: ask again later, keep the login
  try {
    const r = await fetch("https://accounts.spotify.com/api/token", { method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ client_id: spotClientId(), ...params }) });
    const j = await r.json().catch(() => ({}));
    if (!r.ok || !j.access_token) {
      log("spotify token: " + r.status + " " + (/^[a-z_]{1,40}$/.test(j.error) ? j.error : "no reason given"));      // never the answer itself: it can hold a login
      if (params.grant_type === "refresh_token" && (r.status === 400 || r.status === 401)) { spotNote = "failed"; spotLogout(); }      // not for a short outage
      return false;
    }
    spotTok = { access: j.access_token, refresh: j.refresh_token || (spotTok && spotTok.refresh), exp: Date.now() + (j.expires_in - 60) * 1000 };
    fs.writeFileSync(SPOT_TOK, JSON.stringify(spotTok), { mode: 0o600 });
    return true;
  } catch (e) { log("spotify token: " + e.message); return false; }
}
function spotLogout() { spotTok = null; spRemote = null; spot.last = null; try { fs.unlinkSync(SPOT_TOK); } catch (_) {} tellApp(); }
async function spotApi(method, p, body) {
  if (!spotTok) return null;
  if (Date.now() > spotTok.exp && !(await spotToken({ grant_type: "refresh_token", refresh_token: spotTok.refresh }))) return null;
  try {
    const r = await fetch("https://api.spotify.com/v1" + p, { method, headers: { authorization: "Bearer " + spotTok.access, ...(body ? { "content-type": "application/json" } : {}) },
      body: body ? JSON.stringify(body) : undefined });
    if (r.status === 204 || r.status === 202) return {};
    if (!r.ok) { log(`spotify api ${method} ${p.split("?")[0]}: ${r.status}`); return null; }
    return await r.json().catch(() => ({}));
  } catch (e) { log("spotify api: " + e.message); return null; }
}
// where is Spotify playing right now?
const remoteVol = () => (volTarget !== "mac" && spRemote && spRemote.supportsVol ? spRemote : null);
let upNextFor = null, upNextTimer = null;
async function pollSpotDevice() {
  if (!spotTok) return;
  const j = await spotApi("GET", "/me/player");
  const d = j && j.device;
  const remote = d && macName && d.name !== macName && (j.is_playing || duckPausedRemote)
    ? { name: d.name, type: d.type, id: d.id, supportsVol: !!d.supports_volume, volume: d.volume_percent } : null;
  if (remote && (!spRemote || remote.name !== spRemote.name)) log(`spotify connect: playing on another device (${remote.type}), volume control ${remote.supportsVol ? "yes" : "no"}`);
  const was = remoteVol();
  const key = (r) => JSON.stringify(r ? [r.name, r.type] : null);
  if (key(remote) !== key(spRemote)) { spRemote = remote; spot.last = null; spot.tick(); }
  else if (remote && spRemote) Object.assign(spRemote, { id: remote.id, supportsVol: remote.supportsVol, volume: Date.now() - lastUserChange > 2500 ? remote.volume : spRemote.volume });
  // volume slider follows the music: switch between the Mac's and the other device's volume
  const now = remoteVol();
  if (now && typeof now.volume === "number" && Date.now() - lastUserChange > 2500 && Math.round(now.volume) !== Math.round(vol)) {
    const dir = now.volume > vol ? 1 : -1; vol = now.volume; volMuted = false; animateTo(now.volume, dir);
  } else if (was && !now) { volKnown = false; volPoll(); }
  else if (!was && now) drawVol();
  // "Up next" 10 s before the end of the song
  const item = j && j.item;
  if (j && j.is_playing && item && item.id !== upNextFor && typeof j.progress_ms === "number") {
    const left = item.duration_ms - j.progress_ms;
    if (left > 0 && left < 17000) {
      upNextFor = item.id;
      clearTimeout(upNextTimer);
      upNextTimer = setTimeout(async () => {
        const q = await spotApi("GET", "/me/player/queue");
        const next = q && q.queue && q.queue[0];
        if (next && next.name) flash("upnext", { title: next.name, sub: "Up next · " + ((next.artists || []).map((x) => x.name).join(", ") || (next.show && next.show.name) || "") }, 9000);
      }, Math.max(0, left - 10000));
    }
  }
}
let rvPending = null, rvBusy = false;
function setRemoteVolume(v) {      // throttled: the latest value wins
  rvPending = v;
  if (rvBusy) return;
  rvBusy = true;
  const go = async () => {
    const val = rvPending; rvPending = null;
    await spotApi("PUT", `/me/player/volume?volume_percent=${Math.round(val)}${spRemote && spRemote.id ? "&device_id=" + spRemote.id : ""}`);
    if (rvPending !== null) setTimeout(go, 120); else rvBusy = false;
  };
  go();
}
// focus timer -> Spotify's public "Deep Focus" playlist on this Mac, if you switched it on under Connections
const DEEP_FOCUS = "spotify:playlist:37i9dQZF1DWZeKCadgRdKQ";
async function macDeviceId() {
  const j = await spotApi("GET", "/me/player/devices");
  const devs = (j && j.devices) || [];
  const me = devs.find((d) => d.name === macName) || devs.find((d) => d.type === "Computer");
  return me && me.id;
}
let beforeFocus = null;   // what was playing when the timer started, to put back afterwards
async function focusMusic(action) {
  if (!spotTok || (!conf.focusMusic && !beforeFocus)) return;
  if (action === "start") {
    const now = await spotApi("GET", "/me/player");
    beforeFocus = now && now.item ? {
      playing: !!now.is_playing, device: now.device && now.device.id, shuffle: !!now.shuffle_state,
      context: now.context && now.context.uri, track: now.item.uri, position: now.progress_ms || 0,
    } : { playing: false };
    let id = await macDeviceId();
    if (!id) { execFile("/usr/bin/open", ["-g", "-a", "Spotify"], () => {}); await new Promise((r) => setTimeout(r, 3500)); id = await macDeviceId(); }
    if (!id) { log("focus music: this Mac isn't a Spotify device right now"); return; }
    await spotApi("PUT", "/me/player/shuffle?state=true&device_id=" + id);
    const r = await spotApi("PUT", "/me/player/play?device_id=" + id, { context_uri: DEEP_FOCUS });
    if (r) flash("focusmusic", { title: "Deep Focus", sub: "Playing for your focus session" }, 3000);
    else log("focus music: Spotify refused to start Deep Focus");
    setTimeout(spot.tick, 800);
  } else if (action === "stop") {
    // timer done or cancelled: back to exactly how it was before
    const b = beforeFocus; beforeFocus = null;
    if (!b || !b.playing) { await spotApi("PUT", "/me/player/pause"); setTimeout(spot.tick, 500); return; }
    const dev = b.device ? "?device_id=" + b.device : "";
    await spotApi("PUT", "/me/player/shuffle?state=" + b.shuffle + (b.device ? "&device_id=" + b.device : ""));
    const body = b.context && !b.context.includes(DEEP_FOCUS.split(":").pop())
      ? { context_uri: b.context, offset: { uri: b.track }, position_ms: b.position }
      : { uris: [b.track], position_ms: b.position };
    let r = await spotApi("PUT", "/me/player/play" + dev, body);
    if (!r && body.context_uri) r = await spotApi("PUT", "/me/player/play" + dev, { uris: [b.track], position_ms: b.position });   // e.g. song no longer in that playlist
    if (r) flash("focusmusic", { title: "Back to your music", sub: "Focus session over" }, 2500);
    setTimeout(spot.tick, 800);
  } else if (action === "pause") spotApi("PUT", "/me/player/pause").then(() => setTimeout(spot.tick, 500));
  else if (action === "resume") spotApi("PUT", "/me/player/play").then(() => setTimeout(spot.tick, 500));
}
setInterval(pollSpotDevice, 6000);
async function bringToMac(ctx, retried) {
  const j = await spotApi("GET", "/me/player/devices");
  const devs = (j && j.devices) || [];
  const me = devs.find((d) => d.name === macName) || devs.find((d) => d.type === "Computer");
  if (!me) {
    if (!retried) {   // the Mac only shows up as a device while the Spotify app runs
      execFile("/usr/bin/open", ["-g", "-a", "Spotify"], () => {});
      setTimeout(() => bringToMac(ctx, true), 3500);
    } else { log("spotify connect: this Mac isn't in the device list"); showError(ctx); }
    return;
  }
  const from = spRemote && spRemote.name;
  const r = await spotApi("PUT", "/me/player", { device_ids: [me.id], play: true });
  if (!r) { showError(ctx); return; }
  spRemote = null; spot.last = null;
  bounce(ctx);
  flash("spot", { title: "Playing on this Mac", sub: from ? "from " + from : "" }, 3000);
  setTimeout(spot.tick, 700);
}
// =============== reactive Infobar: system moments ===============
// (os is required near the top)
const fmtLeft = (iso) => {
  const ms = new Date(iso) - Date.now();
  if (!(ms > 0)) return "";
  const h = Math.floor(ms / 3600000), m = Math.round((ms % 3600000) / 60000);
  return h ? `resets in ${h} h ${m} min` : `resets in ${m} min`;
};
// 2) Claude limits: warn at 80 % / 90 %, tell when it resets
function checkLimitAlerts(before, now) {
  const b = before && before.five_hour, n = now && now.five_hour;
  if (!n || typeof n.utilization !== "number") return;
  const prev = b && typeof b.utilization === "number" ? b.utilization : null;
  if (prev === null) return;
  for (const th of [90, 80]) {
    if (prev < th && n.utilization >= th) { flash("limit", { title: `5-hour limit at ${Math.round(n.utilization)}%`, sub: fmtLeft(n.resets_at), severe: th >= 90 }, 5000); return; }
  }
  if (prev >= 30 && n.utilization < 5) flash("reset", { title: "5-hour limit reset", sub: "Full Claude usage again" }, 4000);
}
// 1) Claude Code hooks -> UDP 47811
const ccSock = require("dgram").createSocket("udp4");
ccSock.on("error", (e) => log("cc listener: " + e.message));
ccSock.on("message", (m) => hear(m.toString()));
function hear(text) {
  const [tag, ev, proj, msg] = text.split("\t");
  if (tag !== "cc") return addons.call(tag, "heard", text.split("\t").slice(1));
  if (ev === "stop") flash("cc-done", { title: "Claude Code finished", sub: proj || "" }, 4500);
  else if (ev === "notify") { flash("cc-wait", { title: "Claude Code needs you", sub: (msg || proj || "").replace(/^Claude /, "") }, 6000); if (!claudeFront) setBadge(Math.min(9, ccBadge + 1)); }
}
if (process.env.NEO_HOOKS !== "off") ccSock.bind(claude.PORT, "127.0.0.1");       // a simulated deck must not show what the Claude Code of this Mac does
// 2) add-ons: buttons that live in the data folder, and those in engine/addons that come with the app (addons.js). What they get here must stay as it is
const kindOf = (ctx) => { const a = ctxAction.get(ctx) || "", at = volCtx.get(ctx); return at ? (at === "t" ? "volup" : "voldown") : a; };
const addons = require("./addons")({ dir: path.join(DATA, "addons"), ours: path.join(__dirname, "addons"), notes: path.join(DATA, "claude"), log, make: (own) => ({
  data: DATA, conf,                                   // conf.calm: low power, draw little. conf.dark: nobody sees the deck
  draw: (ctx, layers) => { if (canFrame(ctx)) face(ctx, layers); },                       // the face of its own button (layers: look.js)
  /// all keys of this page. movable: its icon can make room. icon: an SF Symbol, if it has one
  keys: () => [...pos].filter(([c]) => !barCtx.has(c) && !stripCtx.has(c)).map(([ctx, p]) => { const k = looks.get(ctx) || {}, kind = kindOf(ctx), tall = /^vol/.test(kind);
    return { ctx, c: p.c, r: p.r, kind, icon: k.icon && !k.icon.includes("/") ? k.icon : customCtx.get(ctx) || "", app: !!k.app, tall, movable: !tall && !k.app && kind !== ACTION_EMPTY, own: addons.has(ctx) }; }),
  visit,                                              // (ctx, layers or null, { move, under }): something on top of any key
  nudge: bounce, press: (ctx) => { if (!volCtx.has(ctx) && baseLayers.has(ctx) && !held.has(ctx)) { bubDown(ctx); setTimeout(() => { if (!held.has(ctx)) bubUp(ctx); }, 110); } },        // only how it looks, the button does nothing
  error: showError,
  /// what goes on: used is the share of Claude's 5-hour limit, front if Claude is in front
  now: () => ({ used: (usage && usage.five_hour && usage.five_hour.utilization) || 0, front: claudeFront, dictating: armed && mic, focus: fRunning, music: [spot, ...others].some((p) => fresh(p) && p.now.playing) }),      // nobody asks Spotify without one of its buttons
  open: (bundle, done = () => {}) => execFile("/usr/bin/open", ["-b", String(bundle)], (e) => done(!e)), openClaude: (done = () => {}) => execFile("/usr/bin/open", ["-a", "Claude"], (e) => done(!e)), looked: () => setBadge(0),
  claude: { found: claude.installed, hooked: claude.hooked, hook: (o, on) => { try { claude.hook({ ...o, name: "hooks of " + own.no }, on); claudeState = claude.status(); } catch (e) { claudeState = { ...claudeState, error: e.message }; } }, rehook: claude.rehook, version: claude.version },
  changed: () => tellApp(),                           // tell() has something new
}) });
// what the app's Connections page shows
function tellApp() {
  send({ event: "neoState", payload: { spotify: spotTok ? "on" : spotNote || "off", claude: claudeState, usageAt: usage ? usage.at : 0, checkNote, addons: addons.tell(), timer: fRunning, wave: { state: wave.state(), channels: wave.list() }, music: others[0].state, cider: others[1].state } });
}
function setPlayers() { players.ciderToken(CIDER_TOK); others.forEach((p) => { p.last = null; if (!p.ctx.size && !conf[p.id]) p.state = "off"; else if (!conf.dark) p.tick(true, true); }); }
function configure(p) { Object.assign(conf, p); wave.use(!!p.wave); waveListen(); waveDrawAll(); spot.last = null; setPlayers(); drawAllUsage(); focusDraw(); checkSetup(); addons.each("run"); tellApp(); }
function claudeSwitch(p) {
  let error = "";
  try { if ("usage" in p) claude.setUsage(!!p.usage); if ("messages" in p) claude.setMessages(!!p.messages); } catch (e) { error = e.message; log("claude: " + error); }
  claudeState = claude.status(); if (error) claudeState.error = error;
  usage = claudeState.usage ? claude.usage() : null;
  checkSetup(); drawAllUsage(); tellApp();
}
// 4) charging / low battery
let battLowWarned = 100;
function pollBattery() {
  execFile("/usr/bin/pmset", ["-g", "batt"], (e, out) => {
    if (e || !out) return;
    const ac = /AC Power/.test(out), m = out.match(/(\d+)%/), pct = m ? parseInt(m[1], 10) : null;
    if (pct === null) return;
    if (battAC === false && ac) flash("charge", { title: "Charging", sub: "Power adapter", pct }, 3500);
    if (!ac) {
      for (const th of [10, 20]) if (pct <= th && battLowWarned > th) { battLowWarned = th; flash("lowbatt", { title: "Low Battery", sub: `${pct}% remaining`, pct }, 5000); break; }
    } else battLowWarned = 100;
    const news = battPct !== pct || battAC !== ac; battAC = ac; battPct = pct;
    if (news && typeof drawAllBars === "function") drawAllBars();
  });
}
setInterval(pollBattery, 5000); pollBattery();
// 3) AirPods / headphones connecting
let btKnown = null;
function pollBluetooth() {
  execFile("/usr/sbin/system_profiler", ["SPBluetoothDataType", "-json"], { timeout: 9000, maxBuffer: 4 << 20 }, (e, out) => {
    if (e || !out) return;
    let conn = [];
    try {
      const d = JSON.parse(out).SPBluetoothDataType || [];
      for (const ctl of d) for (const dev of ctl.device_connected || []) for (const [name, p] of Object.entries(dev)) conn.push({ name, p });
    } catch (_) { return; }
    const names = new Set(conn.map((c) => c.name));
    if (btKnown) {
      for (const c of conn) {
        if (btKnown.has(c.name)) continue;
        const spk = /speaker/i.test(c.p.device_minorType || "") || SPEAKER_RE.test(c.name);
        const audio = spk || /headphone|headset|earbud/i.test(c.p.device_minorType || "") || /airpods|beats|buds|headphone/i.test(c.name);
        if (!audio) continue;
        const lv = ["device_batteryLevelLeft", "device_batteryLevelRight", "device_batteryLevelMain", "device_batteryLevel"]
          .map((k) => parseInt(c.p[k], 10)).filter((v) => !isNaN(v));
        const pct = lv.length ? Math.min(...lv) : undefined;
        const icon = spk ? "hifispeaker" : /max/i.test(c.name) ? "airpodsmax" : /pro/i.test(c.name) ? "airpodspro" : /airpods/i.test(c.name) ? "airpods" : "headphones";
        flash("airpods", { title: c.name, sub: "Connected", pct, icon }, 4000);
      }
    }
    btKnown = names;
  });
}
setInterval(pollBluetooth, 10000); pollBluetooth();
// 5) camera / microphone in use (privacy indicator)
let privCam = false, privMic = "";
function onPrivacy(line) {
  const [cam, mic] = line.split("\t");
  const camOn = cam === "1";
  if (camOn && !privCam) flash("cam", { title: "Camera on", sub: mic ? mic : "An app is using the camera" }, 3500);
  else if (mic && mic !== privMic) flash("mic", { title: "Microphone on", sub: mic }, 3500);
  privCam = camOn; privMic = mic || "";
  barCtx.forEach(drawBar);
}
const privDot = () => privCam ? { t: "circ", x: BAR.dotX, y: BAR.dotY, r: 3.5, c: "#30d158" } : privMic ? { t: "circ", x: BAR.dotX, y: BAR.dotY, r: 3.5, c: "#ff9f0a" } : null;   // iOS: green = camera, orange = microphone
// 6) Focus modes
let focusState = null;
function pollFocusMode() {
  const db = path.join(require("os").homedir(), "Library", "DoNotDisturb", "DB");
  fs.readFile(path.join(db, "Assertions.json"), "utf8", (e, raw) => {
    if (e) { if (e.code === "EPERM" || e.code === "EACCES") clearInterval(focusPoll); if (focusState === null) { focusState = "n/a"; log("focus mode: can't read the Focus database (" + e.code + ")"); } return; }
    let mode = "";
    try {
      const recs = (JSON.parse(raw).data || [])[0]?.storeAssertionRecords || [];
      if (recs.length) mode = recs[recs.length - 1].assertionDetails?.assertionDetailsModeIdentifier || "default";
    } catch (_) { return; }
    if (focusState === "n/a") focusState = null;
    if (focusState !== null && mode !== focusState) {
      let name = "Do Not Disturb", icon = "moon.fill";
      if (mode) {
        try {
          const cfg = JSON.parse(fs.readFileSync(path.join(db, "ModeConfigurations.json"), "utf8"));
          const mc = (cfg.data || [])[0]?.modeConfigurations?.[mode]?.mode;
          if (mc && mc.name) name = mc.name;
          if (mc && mc.symbolImageName) icon = mc.symbolImageName;
        } catch (_) {}
        flash("focus", { title: name, sub: "On", icon }, 3000);
      } else flash("focus", { title: "Focus", sub: "Off", icon: "moon" }, 2500);
    }
    focusState = mode;
  });
}
const focusPoll = setInterval(pollFocusMode, 3000); pollFocusMode();

// ---------- dials (+ models): the app draws their strip and only needs to know what they are worth ----------
const ACTION_STRIP = "strip";
const stripCtx = new Map();      // ctx -> what its dials do
const stripWaves = () => [...stripCtx.values()].flat().filter((k) => k.startsWith("wave:")).map((k) => k.slice(5));       // channels of its dials
const stripHas = (k) => [...stripCtx.values()].some((l) => l.includes(k));
let stripSent = "";
function tellStrip() {
  if (!stripCtx.size) return;
  const o = {}, rv = remoteVol();
  if (stripHas("vol") && (volKnown || rv)) o.vol = { level: +(vol / 100).toFixed(4), muted: volMuted, out: rv ? LOOK.deviceSym(rv.type) : outSym() || "" };
  const p = lead(), sp = p.now;
  if (stripHas("spotify") && sp) o.spotify = { running: !!sp.running, playing: Date.now() < p.holdUntil ? !p.paused : !!sp.playing, name: sp.running && sp.name || "", artist: sp.artist || "", art: sp.running && typeof p.art === "string" ? p.art : "", ...(p === spot ? {} : { app: p.name }) };
  if (stripHas("focus")) {
    const f = focusInfo(), idle = !fRunning && !fDone && fPausedMs === 0;
    o.focus = { left: f.left, level: +(fDone ? 1 : idle ? FOCUS_MIN / 120 : f.frac).toFixed(3), running: fRunning, done: fDone, idle, min: FOCUS_MIN };
  }
  const ids = stripWaves();
  if (ids.length) o.wave = { state: wave.state(), here: wave.here(), levels: conf.levels, channels: Object.fromEntries(ids.map((id) => [id, wave.channel(id)]).filter(([, c]) => c).map(([id, { name, level, muted, mic, app }]) => [id, { name, level, muted, mic, app }])) };
  const s = JSON.stringify(o);
  if (s !== stripSent) { stripSent = s; send({ event: "neoStrip", payload: o }); }
}
setInterval(tellStrip, 100);
/// how loud the channels on the strip are: whenever Wave Link says something new, in low power at most five times a second
let levelsAt = 0, levelsLater = null;
function tellLevels() {
  const ids = stripWaves(), rest = conf.calm ? levelsAt + 200 - Date.now() : 0;
  if (!ids.length || levelsLater) return;
  if (rest > 0) { levelsLater = setTimeout(() => { levelsLater = null; tellLevels(); }, rest); return; }
  levelsAt = Date.now(); send({ event: "neoStrip", payload: { loud: Object.fromEntries(ids.map((id) => [id, wave.loudness(id)])) } });
}
const DIAL_STEP = 2;             // percent a tick
function dialMute() {
  lastUserChange = Date.now();
  const rv = remoteVol();
  if (rv) {                      // other devices know no mute: down to 0 and back
    if (vol > 0) { rv.before = vol; vol = 0; } else vol = rv.before || 30;
    rv.volume = vol; animateTo(vol, vol ? 1 : -1); setRemoteVolume(vol); return;
  }
  volMuted = !volMuted;
  animateTo(vol, volMuted ? -1 : 1);
  setMuted(volMuted).catch((e) => log("mute: " + e.message));
}
let skipTicks = 0, skipTickAt = 0, skipAt = 0;
function dialSkip(n) {      // two ticks a track, so a light touch does nothing and a spin doesn't run through the album
  const now = Date.now();
  if (now - skipAt < 450) return;
  if (now - skipTickAt > 700 || Math.sign(n) !== Math.sign(skipTicks)) skipTicks = 0;
  skipTicks += n; skipTickAt = now;
  if (Math.abs(skipTicks) < 2) return;
  skipTicks = 0; skipAt = now;
  lead().step(n);
}
function dialFocus(n) {
  if (fDone) { fDone = false; fLeft = fTotal; fPausedMs = 0; }
  const limit = (ms) => Math.max(60e3, Math.min(180 * 60e3, ms));
  if (fRunning) { fEnd = Date.now() + limit(fEnd - Date.now() + n * 60e3); fLeft = Math.ceil((fEnd - Date.now()) / 1000); }
  else if (fPausedMs > 0) { fPausedMs = limit(fPausedMs + n * 60e3); fLeft = Math.ceil(fPausedMs / 1000); }
  else {
    FOCUS_MIN = Math.max(5, Math.min(120, (n > 0 ? Math.floor(FOCUS_MIN / 5) : Math.ceil(FOCUS_MIN / 5)) * 5 + n * 5));
    fTotal = fLeft = FOCUS_MIN * 60;
    try { fs.writeFileSync(FOCUS_FILE, String(FOCUS_MIN)); } catch (_) {}
  }
  focusDraw(); barCtx.forEach(drawBar);
}
function dial(ctx, p) {
  const n = Math.max(-12, Math.min(12, p.ticks || 0));
  if (p.kind === "vol") { if (n) volChange(n * DIAL_STEP, DIAL_STEP); else dialMute(); }
  else if (p.kind === "spotify") { if (n) dialSkip(n); else { const p = lead(); if (p === spot) spTap(ctx); else p.tap(ctx); } }
  else if (p.kind === "focus") { if (n) dialFocus(n); else focusShort(); }
  else if (p.kind.startsWith("wave:")) { if (n) wave.step(p.kind.slice(5), n * DIAL_STEP / 100); else wave.mute(p.kind.slice(5)); }
  tellStrip();
}

function redrawAll() {
  if (!helper) return;
  try {
    contexts.forEach(sync);
    staticCtx.forEach((kind, c) => face(c, staticLayers(kind)));
    lampCtx.forEach((_l, c) => lampDraw(c));
    waveDrawAll();
    focusDraw();
    blankCtx.forEach(blankFace); customCtx.forEach((_k, c) => face(c, customFace(c))); usageCtx.forEach((_k, c) => drawUsage(c));
    showPlayer(spot); others.forEach((p) => { if (p.ctx.size) showPlayer(p); });
    drawVol(); addons.each("run");
    barCtx.forEach(drawBar);
  } catch (e) { log("redraw: " + e.message); }
}

function staticOpen(ctx) {
  const args = staticCtx.get(ctx) === "claude" ? ["-a", "Claude"] : ["claude://claude.ai/new"];
  setBadge(0);
  execFile("/usr/bin/open", args, (e) => { if (e) { log("open: " + e.message); showError(ctx); } });
}
const playerTap = (ctx) => { const p = playerOf(ctx); if (p === spot) spTap(ctx); else p.tap(ctx); };
function spTap(ctx) {
  // playing on another device (phone, speaker…): a tap brings it to this Mac
  if (spRemote && spotTok) { bringToMac(ctx); return; }
  spot.tap(ctx);
}
function dictatePress(ctx, only) {          // only: dictate without sending (what holding the key does)
  if (!helper) { send({ event: "showAlert", context: ctx }); return; }
  const hk = (hotkeys.get(ctx) || "").split(",");
  if (hk.length !== 2) { showError(ctx); return; }
  letGo(); talking = null;
  helper.stdin.write(`press ${hk[0]} ${hk[1]}\n`);
  if (armed && mic) return; // this press stops dictation; mic-off will disarm
  armed = true;
  sawMic = mic;
  noSend = !!only;
  clearTimeout(noSendTimer);
  if (only) { bounce(ctx); barCtx.forEach(drawBar); }
  else noSendTimer = setTimeout(() => { if (held.has(ctx) && armed) { noSend = true; bounce(ctx); barCtx.forEach(drawBar); } }, 450);
  duckSpotify();
  clearTimeout(armTimer);
  // if the mic never comes on, forget the press
  armTimer = setTimeout(() => { if (armed && !sawMic) disarm(); }, 5000);
}
function holdKeys(ctx) {
  if (!helper) { send({ event: "showAlert", context: ctx }); return; }
  letGo();
  helper.stdin.write(`hold ${holds.get(ctx).keys}\n`);
  keysOf = talking = ctx; heldAt = Date.now(); armed = true; sawMic = mic; noSend = true;
  clearTimeout(noSendTimer); clearTimeout(armTimer);
  contexts.forEach(sync); duckSpotify();
}
function letGo() {
  if (!keysOf) return;
  const c = keysOf; keysOf = null; if (helper) helper.stdin.write("letgo\n");
  if (helper && sawMic && (holds.get(c) || {}).insert) helper.stdin.write("insert\n");
  if (!sawMic && Date.now() - heldAt > 1500) { log(`the keys ${(holds.get(c) || {}).keys} were held, but nothing listened`); showError(c); }      // most likely Dictate anywhere is off in Claude
  // Claude is done with the microphone right away. If something else still uses it, this button must not go on listening
  clearTimeout(armTimer); armTimer = setTimeout(() => { if (armed && talking) { noSend = false; disarm(); } }, 1000);
}
// what a button does by itself, when Liquid Deck handles press / hold / double press
function defaultAction(ctx, what) {
  if (what === "hold") { if (contexts.has(ctx)) dictatePress(ctx, true); else longPress(ctx); return; }
  if (staticCtx.has(ctx)) staticOpen(ctx);
  else if (playerOf(ctx)) playerTap(ctx);
  else if (focusCtx.has(ctx)) focusShort();
  else if (usageCtx.has(ctx)) readUsage();
  else if (addons.has(ctx)) addons.on(ctx, "press");
  else if (lampCtx.has(ctx)) lampPress(ctx);
  else if (waveCtx.has(ctx)) wavePress(ctx);
  else if (contexts.has(ctx)) dictatePress(ctx);
}

ws.on("open", () => {
  send({ event: args.registerEvent, uuid: args.engineUUID });
  runHelper();
});

ws.on("message", (raw) => {
  let m;
  try { m = JSON.parse(raw); } catch { return; }
  switch (m.event) {
    case "willAppear":
      lastSpec.delete(m.context); barState.delete(m.context);
      ctxAction.set(m.context, m.action);
      if (m.payload && m.payload.coordinates) pos.set(m.context, { c: m.payload.coordinates.column, r: m.payload.coordinates.row });
      applySettings(m.context, (m.payload && m.payload.settings) || {});
      if (m.action === ACTION_STRIP) { stripCtx.set(m.context, m.payload.settings.dials || []); stripSent = ""; volPoll(); spot.tick(); others.forEach((p) => p.tick(true)); tellStrip(); waveListen(); break; }
      if (m.action === ACTION_EMPTY) { blankCtx.add(m.context); blankFace(m.context); break; }
      if (m.action === ACTION_CUSTOM) { customCtx.set(m.context, m.payload.settings.icon || "sparkles"); face(m.context, customFace(m.context)); break; }
      if (m.action === ACTION_VUP || m.action === ACTION_VDOWN) {
        volCtx.set(m.context, m.action === ACTION_VUP ? "t" : "b");
        volKnown = false; volPoll(); drawVol();
        break;
      }
      if (m.action === ACTION_CLAUDE || m.action === ACTION_NEWCHAT) {
        const kind = m.action === ACTION_CLAUDE ? "claude" : "newchat";
        staticCtx.set(m.context, kind);
        face(m.context, staticLayers(kind));
        break;
      }
      if (m.action.startsWith("addon:")) { if (!addons.appear(m.context, m.action)) face(m.context, [iconLayer("puzzlepiece.extension.fill", "#ffffff")]); break; }
      { const p = [spot, ...others].find((p) => p.id === m.action); if (p) { p.ctx.add(m.context); showPlayer(p); break; } }
      if (m.action === ACTION_FOCUS) { focusCtx.add(m.context); focusDraw(); break; }
      if (m.action === ACTION_LAMP) {
        const st = (m.payload && m.payload.settings) || {};
        lampCtx.set(m.context, { name: st.shortcut || "", status: st.status || "", on: m.payload && m.payload.state === 1, statusOk: undefined });
        lampDraw(m.context);
        lampStatus(m.context);
        break;
      }
      if (m.action === ACTION_WAVE || m.action === ACTION_WAVEAPP) { if (m.action === ACTION_WAVEAPP) waveApp.add(m.context); waveSet(m.context, m); break; }
      if (m.action === ACTION_BAR) {
        barCtx.add(m.context);
        drawBar(m.context); if (spotBar()) spot.tick(); others.forEach((p) => p.tick());
        break;
      }
      if (m.action === ACTION_5H || m.action === ACTION_7D) {
        usageCtx.set(m.context, m.action === ACTION_7D ? "7d" : "5h");
        drawUsage(m.context);
        break;
      }
      contexts.add(m.context);
      sync(m.context);
      break;
    case "willDisappear":
      lastSpec.delete(m.context); clearTimeout(holdTimers.get(m.context)); holdTimers.delete(m.context); longDone.delete(m.context);
      staticCtx.delete(m.context); bub.delete(m.context); fx.delete(m.context); baseLayers.delete(m.context);
      stripCtx.delete(m.context);
      volCtx.delete(m.context); ctxTheme.delete(m.context);
      [spot, ...others].forEach((p) => p.ctx.delete(m.context));
      focusCtx.delete(m.context); addons.disappear(m.context); if (guests.has(m.context)) visit(m.context, null); pos.delete(m.context);
      lampCtx.delete(m.context); waveCtx.delete(m.context); waveApp.delete(m.context); waveWas.delete(m.context); waveListen();
      barCtx.delete(m.context);
      usageCtx.delete(m.context); hotkeys.delete(m.context);
      contexts.delete(m.context); if (keysOf === m.context) letGo(); holds.delete(m.context); if (talking === m.context) talking = null;
      looks.delete(m.context); barOpt.delete(m.context); customCtx.delete(m.context); blankCtx.delete(m.context); held.delete(m.context); mirrorSent.delete(m.context); lastSpec.delete(m.context);
      break;
    case "neoConfig": configure(m.payload); break;
    case "neoClaude": claudeSwitch(m.payload); break;
    case "neoSpotify": if (m.payload.do === "login") spotLogin(); else { spotNote = ""; spotLogout(); } break;
    // ---------- buttons with your own actions ----------
    case "neoPress":          // only the movement, the app decides what happens. shown: nobody pressed it, a plugin says that something worked
      if (m.payload.down) { held.add(m.context); if (!m.payload.shown) addons.each("touched", m.context); if (baseLayers.has(m.context)) bubDown(m.context); }
      else { held.delete(m.context); bubUp(m.context); }
      break;
    case "neoDial": dial(m.context, m.payload); break;
    case "neoDo": defaultAction(m.context, m.payload.what); break;
    case "neoRun": runShortcut(m.payload.name).catch((e) => { log("shortcut: " + e.message); showError(m.context); }); break;
    case "neoMirror":
      mirrorOn = !!m.payload.on;
      if (mirrorOn) { mirrorSent.clear(); lastSpec.forEach((_s, c) => mirrorSoon(c)); }
      break;
    case "neoHear": hear(m.payload.text); break;          // tests play Claude Code with it
    case "neoAddon": if (m.payload.option) addons.call(m.payload.id, "option", String(m.payload.option), !!m.payload.on); else addons.call(m.payload.id, "switch", m.payload.on); tellApp(); break;
    case "neoFocus": {
      const v = +m.payload.min;
      if (!FOCUS_PRESETS.includes(v) || fRunning || fPausedMs > 0) break;
      FOCUS_MIN = v; fTotal = fLeft = v * 60; fDone = false;
      try { fs.writeFileSync(FOCUS_FILE, String(v)); } catch (_) {}
      focusDraw();
      break;
    }
    case "neoError": showError(m.context); break;
    case "keyDown":
      held.add(m.context); addons.each("touched", m.context);
      if (!volCtx.has(m.context) && baseLayers.has(m.context)) bubDown(m.context);
      if (staticCtx.has(m.context) || customCtx.has(m.context) || blankCtx.has(m.context)) break;
      if (volCtx.has(m.context)) {
        const d = volCtx.get(m.context) === "t" ? volStep : -volStep;
        wake();
        volChange(d);
        volStopRepeat();
        repeatDelay = setTimeout(() => { repeatTimer = setInterval(() => { wake(); volChange(d); }, 160); }, 400); // hold to repeat
        break;
      }
      if (playerOf(m.context) || focusCtx.has(m.context) || addons.has(m.context)) {
        const c = m.context;
        downAt.set(c, Date.now());
        clearTimeout(holdTimers.get(c));
        holdTimers.set(c, setTimeout(() => { holdTimers.delete(c); longDone.add(c); longPress(c); }, 450));
        break;
      }
      if (usageCtx.has(m.context)) { readUsage(); break; }
      if (lampCtx.has(m.context)) { lampPress(m.context); break; }
      if (waveCtx.has(m.context)) { wavePress(m.context); break; }
      if (holds.has(m.context)) holdKeys(m.context); else dictatePress(m.context);
      break;
    case "didReceiveSettings":
      applySettings(m.context, (m.payload && m.payload.settings) || {});
      if (stripCtx.has(m.context)) { stripCtx.set(m.context, m.payload.settings.dials || []); stripSent = ""; volPoll(); spot.tick(); others.forEach((p) => p.tick(true)); tellStrip(); waveListen(); break; }
      lastSpec.delete(m.context); framePending.delete(m.context);
      if (barCtx.has(m.context)) { drawBar(m.context); break; }
      if (volCtx.has(m.context)) { drawVol(); break; }
      if (customCtx.has(m.context)) { customCtx.set(m.context, m.payload.settings.icon || "sparkles"); face(m.context, customFace(m.context)); break; }
      if (waveCtx.has(m.context)) { waveSet(m.context, m); break; }
      if (baseLayers.has(m.context)) face(m.context, lampCtx.has(m.context) ? LOOK.lamp(lampCtx.get(m.context).on, (looks.get(m.context) || {}).icon) : baseLayers.get(m.context));      // a lamp that is on looks different with another icon
      if (lampCtx.has(m.context)) {
        const st = (m.payload && m.payload.settings) || {};
        const l = lampCtx.get(m.context);
        const name = st.shortcut || "", status = st.status || "";
        if (name !== l.name || status !== l.status) { l.name = name; l.status = status; l.statusOk = undefined; lampStatus(m.context); }
      }
      break;
    case "keyUp": {
      held.delete(m.context); if (keysOf === m.context) letGo();
      if (volCtx.has(m.context)) setTimeout(drawVol, 0);
      bubUp(m.context);
      if (staticCtx.has(m.context)) {
        staticOpen(m.context);
        break;
      }
    }
      if (volCtx.has(m.context)) { volStopRepeat(); break; }
      if (playerOf(m.context) || focusCtx.has(m.context) || addons.has(m.context)) {
        clearTimeout(holdTimers.get(m.context)); holdTimers.delete(m.context);
        downAt.delete(m.context);
        if (longDone.delete(m.context)) break;          // the long press already happened while holding
        if (playerOf(m.context)) {
          playerTap(m.context);
        } else if (addons.has(m.context)) addons.on(m.context, "press");
        else focusShort();
        break;
      }
      if (usageCtx.has(m.context) || lampCtx.has(m.context) || waveCtx.has(m.context) || customCtx.has(m.context) || blankCtx.has(m.context)) break;
      sync(m.context); // keep the icon tied to the real mic state
      break;
  }
});

ws.on("close", () => {
  if (helper) helper.kill();
  process.exit(0);
});
