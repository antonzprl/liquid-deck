// Apple-style key faces: SF Symbols + SF Pro on the wallpaper slice (rendered by the Swift helper)
// Apple system colours (dark mode), used with Apple's meanings
const ORANGE = "#ff9f0a", GREEN = "#30d158", BLUE = "#0a84ff", INDIGO = "#5e5ce6";
const W = "#ffffff", DIM = "#ffffff99", FAINT = "#ffffff2e", RED = "#ff453a", YEL = "#ffd60a";
const a = (hex, alpha) => hex.slice(0, 7) + Math.round(Math.max(0, Math.min(1, alpha)) * 255).toString(16).padStart(2, "0");

const dictateIdle = (icon = "mic") => [{ t: "sym", n: icon, s: 48, w: "semibold", c: W, x: 72, y: 72 }];   // outline when idle (like timer / pencil), filled red while recording
// idle <-> recording in one continuous move: the mic slides up and fills with red while the waveform grows out from under it.
// p: 0 idle ... 1 recording (a spring, may overshoot a little), lv: 7 bar levels 0...1
function dictateMorph(p, lv, icon = "mic") {
  const q = Math.max(0, Math.min(1, p)), hex = (v) => Math.round(255 * v).toString(16).padStart(2, "0");
  const s = 1 + (42 / 48 - 1) * p, L = [{ t: "push", cx: 72, cy: 72, dx: 0, dy: -18 * p, sx: s, sy: s }];
  // red arrives first, white leaves after: the mic never turns see-through in the middle
  const fill = Math.min(1, q / 0.6), line = Math.max(0, Math.min(1, (1 - q) / 0.6));
  if (line > 0.01) L.push({ t: "sym", n: icon, s: 48, w: "semibold", c: W + hex(line), x: 72, y: 72 });
  if (fill > 0.01) L.push({ t: "sym", n: "mic.fill", s: 48, w: "semibold", c: RED + hex(fill), x: 72, y: 72, ...(line > 0.01 ? { sd: false } : {}) });
  L.push({ t: "pop" });
  lv.forEach((v, i) => {
    const g = Math.max(0, Math.min(1, (q - 0.2 - Math.abs(i - 3) * 0.08) / 0.5));      // from the middle outwards
    if (g <= 0.01) return;
    // at rest every bar is exactly 3 px wide with 2 px between on the Neo
    const h = (5 + Math.max(0, Math.min(1, v)) * 20) * g;
    L.push({ t: "rr", x: 72.78 + (i - 3) * 7.8 - 2.34, y: 101 - h / 2, w: 4.68, h, r: 2.34, c: RED + hex(g) });
  });
  return L;
}
// a desk lamp shines out of its bulb: the lamp itself stays white, or it would look like a yellow lamp. The symbol has only one color, so the bulb is cut out of it.
const BULB = [0.99, 0.16, 0.99, 0.571, 0.52, 0.571], BEAM = [0.5, 0.5, 1, 0.24, 1, 1, 0.24, 1];      // the light falls out of the open side of the shade
const isDesk = (icon) => /^lamp\.desk(\.fill)?$/.test(icon || "");
const lamp = (on, icon) => on && isDesk(icon)
  ? [{ t: "tilelit" }, { t: "glow", x: 82, y: 62, r: 46, c: a(YEL, 0.9), cut: BEAM }, { t: "sym", n: "lamp.desk.fill", s: 48, w: "semibold", c: W, x: 72, y: 72 },
     { t: "sym", n: "lamp.desk.fill", s: 48, w: "semibold", c: YEL, cut: BULB, x: 72, y: 72, sd: false }]
  : on ? [{ t: "tilelit" }, { t: "sym", n: "lightbulb.fill", s: 48, w: "semibold", c: YEL, m: "pal", pal: [YEL, "#d1d1d6"], x: 72, y: 72 }]
  : [{ t: "sym", n: "lightbulb", s: 48, w: "semibold", c: W, x: 72, y: 72 }];     // off: white outline, like the other icons
// a channel of Wave Link: its symbol, red and crossed out while muted, faint while Wave Link isn't open. Its glass is lit while the app in front plays there.
// loud: how many of the waves are lit, 0 to 1; -1 shows no level
const wave = (c, here, loud = -1) => [...(here ? [{ t: "tilelit", on: 1 }] : []), { t: "sym", n: !c ? "speaker.slash" : c.mic ? (c.muted ? "mic.slash.fill" : loud < 0 ? "mic.fill" : "mic.and.signal.meter.fill") : c.muted ? "speaker.slash.fill" : loud < 0 ? "speaker.wave.2.fill" : "speaker.wave.3.fill", ...(c && !c.muted && loud >= 0 ? { v: loud } : {}), s: 46, w: "semibold", c: !c ? DIM : c.muted ? RED : W, x: 72, y: 72, ...(c && !c.muted ? { own: 1 } : {}) }];      // own: your icon may take its place
// puts the app in front into a channel: a check mark once it is there
const waveApp = (c, here) => here
  ? [{ t: "tilelit", on: 1 }, { t: "sym", n: "checkmark.app.fill", s: 48, w: "semibold", c: W, m: "pal", pal: [GREEN, W], x: 72, y: 72 }]
  : [{ t: "sym", n: "arrow.down.app", s: 48, w: "semibold", c: c ? W : DIM, x: 72, y: 72, ...(c ? { own: 1 } : {}) }];
const newChat = () => [{ t: "sym", n: "square.and.pencil", s: 46, w: "semibold", c: W, x: 74, y: 70 }];
const claude = (badge) => {
  // the Claude mark in white like the SF Symbols, its lines thickened to their semibold weight
  const L = [{ t: "claude", x: 72, y: 72, s: 88, c: W, bold: 0.5 }];   // optically matched to the 48 pt symbols
  // iOS-style notification badge: red, white number, sits on the corner of the icon
  if (badge > 0) L.push({ t: "circ", x: 104, y: 40, r: 14, c: RED, sd: true },
    { t: "text", s: String(badge), z: 17, w: "semibold", c: W, x: 104, y: 40, sd: false });
  return L;
};

// timer: a plain SF Symbol when idle (like the other keys); big digits only while it runs
// timer for the smaller, swelling buttons: a ring would nearly touch the rim of the glass, so big digits with a slim line underneath
function focus({ left, total, frac, running, done, glow, preview }) {
  const bar = (f, c, y = 92) => [{ t: "rr", x: 35, y, w: 74, h: 6, r: 3, c: "#ffffff2e" }]
    .concat(f > 0.001 ? [{ t: "rr", x: 35, y, w: Math.max(6, 74 * Math.min(1, f)), h: 6, r: 3, c }] : []);
  if (done) return [{ t: "sym", n: "bell.fill", s: 48, w: "semibold", c: a(ORANGE, 0.55 + 0.45 * (glow || 0)), x: 72, y: 72 }];
  if (!running && left === total) return preview
    ? [{ t: "text", s: String(preview), z: 48, w: "medium", k: -0.5, c: W, x: 72, y: 64 }, { t: "text", s: "min", z: 16, w: "semibold", c: ORANGE, x: 72, y: 98 }]
    : [{ t: "sym", n: "timer", s: 48, w: "semibold", c: W, x: 72, y: 72 }];
  const m = Math.floor(left / 60), digits = `${m}:${String(left % 60).padStart(2, "0")}`, z = m >= 100 ? 29 : m >= 10 ? 35 : 40;
  if (running) return [{ t: "text", s: digits, z, w: "medium", k: -0.8, c: W, x: 72, y: 66 }, ...bar(frac, ORANGE)];
  return [{ t: "text", s: digits, z, w: "medium", k: -0.8, c: a(W, 0.55), x: 72, y: 59 }, ...bar(frac, a(ORANGE, 0.5), 83),
    { t: "sym", n: "pause.fill", s: 12, w: "semibold", c: DIM, x: 72, y: 103 }];
}
// Claude usage on a key (Liquid Deck): number, slim line in the pace colour, what it is
function usageKey(label, w, weekly) {
  const { has, p, pace, col } = usageRow(weekly ? "WK" : "5H", w);
  const L = [{ t: "text", s: has ? Math.round(p) + "%" : "--", z: has && p >= 99.5 ? 32 : 38, w: "medium", k: -0.8, c: has ? W : DIM, x: 72, y: 56 },
    { t: "rr", x: 35, y: 80, w: 74, h: 6, r: 3, c: "#ffffff2e" }];
  if (has && p > 0) L.push({ t: "rr", x: 35, y: 80, w: Math.max(6, 74 * p / 100), h: 6, r: 3, c: col });
  if (pace !== null) L.push({ t: "rr", x: 35 + Math.max(0, Math.min(72, 74 * pace - 1)), y: 77.5, w: 2, h: 11, r: 1, c: W, sd: true });
  return L.concat([{ t: "text", s: label, z: 15, w: "semibold", c: DIM, x: 72, y: 102 }]);
}
// Apple Music style: cover springs smaller when paused (no grey, no badge), glow in the album's colours
const deviceSym = (type) => ({ Smartphone: "iphone", Tablet: "ipad", Speaker: "hifispeaker.fill", TV: "tv", Computer: "laptopcomputer",
  CastAudio: "hifispeaker.fill", AVR: "hifispeaker.2.fill", Automobile: "car.fill" }[type] || "dot.radiowaves.left.and.right");
function spotify({ running, art, size, dim, slide, remote }) {
  const badge = remote ? [{ t: "circ", x: 114, y: 116, r: 17, c: "#00000026" }, { t: "circ", x: 114, y: 114, r: 17, c: "#ffffff30", sc: "#ffffff70", sw: 1 },
    { t: "sym", n: deviceSym(remote.type), s: 15, w: "semibold", c: W, x: 114, y: 114 }] : [];
  if (!art) return [{ t: "sym", n: "music.note", s: 48, w: "semibold", c: running ? W : a(W, 0.35), x: 72, y: 72 }, ...badge];
  const L = [];
  const cover = (p, sz, dx, op) => {
    const x = 72 - sz / 2 + dx, y = 72 - sz / 2;
    return { t: "img", p, x, y, w: sz, h: sz, r: sz * 0.12, sh: op == null || op > 0.9, dim: dim || 0, op, hl: true };
  };
  const g = 156;   // fixed and larger than the tile, so the blurred square never shows edges (also when the cover shrinks on pause)
  L.push({ t: "artglow", p: art, x: 72 - g / 2 + (slide ? slide.dx : 0), y: 72 - g / 2, w: g, h: g, a: 0.16 });   // just a hint of the album colour, the glass stays visible
  if (slide && slide.old) L.push({ ...cover(slide.old, size * 0.94, slide.oldDx, Math.max(0, slide.oldOp)), dim: 0, sh: false });
  L.push(cover(art, size, slide ? slide.dx : 0, slide ? slide.op : 1));
  return L.concat(badge);
}

// Apple Music and Cider without a cover: their symbol, faint while the app is closed. A song that is paused says so, and Cider asks for its token
function player({ running, sym, paused, token }) {
  const up = token || (running && paused), L = [{ t: "sym", n: sym, s: up ? 40 : 48, w: "semibold", c: running && !paused ? W : a(W, running || token ? 0.7 : 0.35), x: 72, y: up ? 62 : 72, own: 1 }];
  if (token) L.push({ t: "text", s: "Token", z: 18, w: "semibold", c: W, x: 72, y: 102, mw: 108 });
  else if (up) L.push({ t: "sym", n: "pause.fill", s: 13, w: "semibold", c: DIM, x: 72, y: 102 });
  return L;
}

const flashSym = (flash) => ({ "cc-done": ["checkmark.circle.fill", GREEN], "cc-wait": ["exclamationmark.bubble.fill", ORANGE],
  limit: ["gauge.with.dots.needle.67percent", flash.severe ? RED : ORANGE], reset: ["arrow.clockwise.circle.fill", GREEN],
  airpods: [flash.icon || "airpodspro", W], charge: ["bolt.fill", GREEN], lowbatt: ["battery.25percent", RED],
  cam: ["video.fill", GREEN], mic: ["mic.fill", ORANGE], spot: ["laptopcomputer", BLUE],
  upnext: ["forward.fill", W], timerset: ["timer", ORANGE], focusmusic: ["headphones", INDIGO], focus: [flash.icon || "moon.fill", INDIGO] })[flash.kind] || ["info.circle.fill", W];
function usageRow(label, w) {
  const has = !!w && typeof w.utilization === "number";
  const p = has ? Math.max(0, Math.min(100, w.utilization)) : 0;
  // pace: how far through the window we are (where you'd be at an even pace), like Claude's "Now" line
  const winMs = label === "5H" ? 5 * 3600e3 : 7 * 86400e3;
  const resets = has && w.resets_at ? new Date(w.resets_at).getTime() : NaN;
  const pace = isFinite(resets) ? Math.max(0, Math.min(1, 1 - (resets - Date.now()) / winMs)) : null;
  // Apple colours: red near the real limit, orange ahead of pace, green under it
  const col = p >= 90 ? RED : pace === null ? W : p > pace * 100 + 2 ? ORANGE : GREEN;
  return { has, p, pace, col };
}

// Infobar 232 x 50
function infobarExtra(time, { kind, text, pct, ac }) {
  if (kind === "big") return [{ t: "text", s: time, z: 37, w: "semibold", k: -1, c: W, x: 116, y: 25 }];
  if (kind === "text") { const s = text || "Your text", n = s.length; return [{ t: "text", s, z: n > 31 ? 10.5 : n > 25 ? 12 : n > 20 ? 14 : n > 14 ? 17 : 20, w: "semibold", c: text ? W : DIM, x: 116, y: 25, mw: 206 }]; }
  const L = [{ t: "text", s: time, z: 28, w: "semibold", k: -0.6, c: W, x: 12, y: 25, a: "l" }];
  if (typeof pct !== "number") return L;
  const step = [0, 25, 50, 75, 100].reduce((a, b) => Math.abs(b - pct) < Math.abs(a - pct) ? b : a);
  L.push({ t: "sym", n: ac ? "battery.100percent.bolt" : `battery.${step}percent`, s: 18, w: "medium", c: ac ? GREEN : pct <= 20 ? RED : W, x: 148, y: 25 });
  L.push({ t: "text", s: pct + "%", z: 15, w: "semibold", c: W, x: 214, y: 25, a: "r" });
  return L;
}
function infobar({ time, five, week, listening, err, levels, timer, song, limits, date, flash, music, draft, extra }) {
  if (listening) {
    const lv = levels && levels.length ? levels : new Array(14).fill(0.1);
    const L = [{ t: "circ", x: 16, y: 25, r: 5, c: RED },
      ...(draft
        ? [{ t: "text", s: "Listening…", z: 13, w: "semibold", c: W, x: 28, y: 18, a: "l" }, { t: "text", s: "Won't send", z: 10.5, w: "regular", c: DIM, x: 28, y: 33, a: "l" }]
        : [{ t: "text", s: "Listening…", z: 15, w: "semibold", c: W, x: 28, y: 25, a: "l" }])];
    lv.forEach((v, i) => {
      const h = 4 + Math.max(0, Math.min(1, v)) * 34;
      L.push({ t: "rr", x: 116 + i * 7, y: 25 - h / 2, w: 4, h, r: 2, c: RED });
    });
    return L;
  }
  if (flash) {
    const P = [{ t: "rr", x: 3, y: 3, w: 226, h: 44, r: 22, c: "#00000033" }];
    if (flash.kind === "volume") {
      const muted = flash.muted || flash.level <= 0;
      const lv = muted ? 0 : Math.max(0, Math.min(100, flash.level)) / 100;
      P.push(flash.device ? { t: "sym", n: deviceSym(flash.device.type), s: 15, w: "semibold", c: W, x: 24, y: 25 }
           : flash.out ? { t: "sym", n: flash.out, s: flash.out === "hifispeaker" ? 21 : 16, w: flash.out === "hifispeaker" ? "medium" : "semibold", c: muted ? DIM : W, x: 24, y: 25 }
           : muted ? { t: "sym", n: "speaker.slash.fill", s: 15, w: "semibold", c: DIM, x: 24, y: 25 }
                   : { t: "sym", n: "speaker.wave.3.fill", s: 15, w: "semibold", c: W, x: 24, y: 25, v: lv });
      P.push({ t: "rr", x: 46, y: 21, w: 112, h: 8, r: 4, c: FAINT });
      if (lv > 0) P.push({ t: "rr", x: 46, y: 21, w: Math.max(8, 112 * lv), h: 8, r: 4, c: W });
      P.push({ t: "text", s: muted ? "Muted" : Math.round(lv * 100) + "%", z: 14, w: "semibold", c: W, x: 205, y: 25, a: "r" });
    } else if (flash.kind !== "lamp") {
      // generic pill: symbol, title, subtitle, optional battery bar
      const sym = flashSym(flash);
      P.push({ t: "glow", x: 26, y: 25, r: 20, c: a(sym[1], 0.28) });
      const box = sym[0] === "hifispeaker";   // tall, narrow symbol: bigger and lighter to stay readable
      P.push({ t: "sym", n: sym[0], s: box ? 22 : 17, w: box ? "medium" : "semibold", c: sym[1], x: 26, y: 25 });
      const hasBar = typeof flash.pct === "number";
      P.push({ t: "text", s: flash.title || "", z: 13, w: "semibold", c: W, x: 48, y: 18, a: "l", mw: hasBar ? 92 : 160 });
      P.push({ t: "text", s: flash.sub || "", z: 11, w: "regular", c: DIM, x: 48, y: 34, a: "l", mw: hasBar ? 92 : 160 });
      if (hasBar) {
        const p = Math.max(0, Math.min(100, flash.pct));
        const col = flash.kind === "lowbatt" || p <= 20 ? RED : flash.kind === "charge" ? GREEN : W;
        P.push({ t: "rr", x: 146, y: 21, w: 26, h: 8, r: 4, c: FAINT });
        P.push({ t: "rr", x: 146, y: 21, w: Math.max(5, 26 * p / 100), h: 8, r: 4, c: col });
        P.push({ t: "text", s: Math.round(p) + "%", z: 11, w: "semibold", c: W, x: 205, y: 25, a: "r" });
      }
    } else if (flash.kind === "lamp") {
      if (flash.on) P.push({ t: "glow", x: 26, y: 25, r: 22, c: a(YEL, 0.35) });
      P.push({ t: "sym", n: (isDesk(flash.icon) ? "lamp.desk" : "lightbulb") + (flash.on ? ".fill" : ""), s: 17, w: "semibold", c: flash.on ? YEL : DIM, x: 26, y: 25 });
      P.push({ t: "text", s: flash.name || "Light", z: 14, w: "semibold", c: W, x: 48, y: 18, a: "l" });
      P.push({ t: "text", s: flash.on ? "On" : "Off", z: 12, w: "regular", c: DIM, x: 48, y: 34, a: "l" });
    }
    return P;
  }
  if (extra) return infobarExtra(time, extra);
  if (!limits && !song && !timer && music) {
    // Now Playing next to the clock
    const M = [{ t: "text", s: time, z: 28, w: "semibold", k: -0.6, c: W, x: 12, y: 25, a: "l" }];
    let x = 98;
    if (music.art) { M.push({ t: "img", p: music.art, x, y: 10, w: 30, h: 30, r: 7, hl: true }); x += 38; }
    else { M.push({ t: "sym", n: "music.note", s: 16, w: "semibold", c: W, x: x + 12, y: 25 }); x += 30; }
    const right = music.paused ? 200 : 214;
    M.push({ t: "text", s: music.name || "", z: 12, w: "semibold", c: W, x, y: 18, a: "l", mw: right - x });
    M.push({ t: "text", s: music.artist || "", z: 10.5, w: "regular", c: DIM, x, y: 33, a: "l", mw: right - x });
    if (music.paused) M.push({ t: "sym", n: "pause.fill", s: 11, w: "semibold", c: DIM, x: 211, y: 25 });
    return M;
  }
  if (!limits && !song && !timer) {
    // nothing live: like the lock screen / StandBy, a small date line over a large clock
    const [wd, dm] = String(date || "").split("\u0000");
    return [{ t: "text", s: wd && dm ? `${wd} ${dm}` : "", z: 10.5, w: "semibold", c: DIM, x: 116, y: 11 },
      { t: "text", s: time, z: 26, w: "semibold", k: -0.6, c: W, x: 116, y: 32 }];
  }
  const L = [{ t: "text", s: time, z: 28, w: "semibold", k: -0.6, c: W, x: 12, y: 25, a: "l" }];
  if (song) {
    // Dynamic Island moment after a song change
    const L2 = [{ t: "rr", x: 3, y: 3, w: 226, h: 44, r: 22, c: "#00000033" }];
    if (song.art) L2.push({ t: "img", p: song.art, x: 9, y: 8, w: 34, h: 34, r: 8, hl: true });
    L2.push({ t: "text", s: song.name || "", z: 13, w: "semibold", c: W, x: 51, y: 18, a: "l", mw: 118, mq: song.mq });
    L2.push({ t: "text", s: song.artist || "", z: 11, w: "regular", c: DIM, x: 51, y: 34, a: "l", mw: 118 });
    (song.bars || []).forEach((v, i) => {
      const h = 6 + v * 20;
      L2.push({ t: "rr", x: 180 + i * 5.5, y: 25 - h / 2, w: 3, h, r: 1.5, c: W, ac: song.art || undefined });
    });
    return L2;
  }
  if (timer) {
    // Live Activity: timer pill instead of the usage bars while the timer is active
    const dim = timer.state === "pause";
    L.push({ t: "rr", x: 96, y: 9, w: 130, h: 32, r: 16, c: "#ffffff17" });
    if (timer.state === "done") {
      L.push({ t: "sym", n: "bell.fill", s: 13, w: "semibold", c: ORANGE, x: 114, y: 25 });
      L.push({ t: "text", s: "Timer done", z: 14, w: "semibold", c: W, x: 128, y: 25, a: "l" });
    } else {
      L.push({ t: "ring", x: 114, y: 25, r: 8, lw: 2.5, tc: "#ffffff33", f: timer.frac, c: dim ? a(ORANGE, 0.5) : ORANGE });
      L.push({ t: "text", s: timer.text, z: 18, w: "semibold", c: dim ? a(ORANGE, 0.5) : ORANGE, x: 130, y: 25, a: "l" });
      if (dim) L.push({ t: "sym", n: "pause.fill", s: 11, w: "bold", c: DIM, x: 208, y: 25 });
    }
    return L;
  }
  if (!five && !week && err) {
    L.push({ t: "text", s: String(err), z: 13, w: "semibold", c: DIM, x: 160, y: 25 });
    return L;
  }
  [[17, "5H", five], [34, "WK", week]].forEach(([y, label, w]) => {
    const { has, p, pace, col } = usageRow(label, w);
    L.push({ t: "sym", n: label === "5H" ? "clock" : "calendar", s: 10, w: "semibold", c: DIM, x: 105, y });
    L.push({ t: "rr", x: 118, y: y - 4, w: 66, h: 8, r: 4, c: FAINT });
    if (has && p > 0) L.push({ t: "rr", x: 118, y: y - 4, w: Math.max(8, 66 * p / 100), h: 8, r: 4, c: col });
    if (pace !== null) L.push({ t: "rr", x: 118 + Math.max(1, Math.min(64, 66 * pace)) - 1, y: y - 6.5, w: 2, h: 13, r: 1, c: W, sd: true });
    L.push({ t: "text", s: has ? Math.round(p) + "%" : "--", z: 11, w: "semibold", c: W, x: 214, y, a: "r" });
  });
  return L;
}

// fixed points the engine needs for transitions, scrolling titles and the camera / microphone dot
const BAR = { w: 232, h: 50, cx: 116, cy: 25, titleW: 128, titleZ: 13, dotX: 213, dotY: 12 };
module.exports = { deviceSym, dictateIdle, dictateMorph, lamp, wave, waveApp, newChat, claude, focus, usageKey, spotify, player, infobar, BAR };
