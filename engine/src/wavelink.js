// Elgato Wave Link: volume, mute and sound level of its channels, and which one the app in front belongs to. Speaks to the app on this Mac the way Elgato's own Stream Deck plugin does: JSON-RPC over a
// WebSocket, written down at github.com/Agash/WaveLink.Client. Nothing official, an update of Wave Link can change it. Only runs while switched on.
const WebSocket = require("ws");
const PORTS = process.env.NEO_WAVE_PORT ? [+process.env.NEO_WAVE_PORT] : Array.from({ length: 10 }, (_, i) => 1884 + i);
const US = "dev.liquiddeck.app";                         // in front while you click in our window: the app before it counts
const RETRY = 5000, EVERY = 40, SETTLE = 700;      // ms: look for the app again, between two volumes while turning, until its own number counts again

/// changed: a volume, a mute or the app in front; told: the list of channels or the connection; loud: how loud channels are right now
module.exports = ({ log, changed, told, loud = () => {} }) => {
  let on = false, ws = null, open = false, again = null, seq = 10, said = "", sender = null, settle = null;
  const all = new Map(), mine = new Map(), next = new Map();      // channels; until when our own volume counts; volumes still to send
  const levels = new Map(), hears = new Set(), moves = new Map();      // how loud; channels that report it; moves Wave Link has not answered
  let wanted = [], front = "";                                          // channels whose level someone shows; the app in front
  const ask = (id, method, params = {}) => { if (ws && ws.readyState === 1) ws.send(JSON.stringify({ id, jsonrpc: "2.0", method, params })); };
  const reload = () => ask(2, "getChannels");
  const tell = () => { const s = JSON.stringify([state(), list()]); if (s !== said) { said = s; told(); } };
  const state = () => (!on ? "off" : open ? "on" : "closed");
  const list = () => [...all.values()].map(({ id, name }) => ({ id, name }));

  function take(c) {                  // sometimes only what changed
    if (!c || typeof c.id !== "string") return;
    const o = all.get(c.id) || { id: c.id, name: "", level: 0, muted: false, mic: false, app: "", apps: [] };
    if (typeof c.name === "string") o.name = c.name;
    if (typeof c.type === "string") o.mic = c.type === "Hardware";
    if (Array.isArray(c.apps)) { o.apps = c.apps.map((a) => String((a && a.id) || "")); o.app = o.apps.length === 1 ? o.apps[0] : ""; }
    if (typeof c.isMuted === "boolean") o.muted = c.isMuted;
    if (typeof c.level === "number" && Date.now() >= (mine.get(c.id) || 0)) o.level = Math.max(0, Math.min(1, c.level));
    all.set(c.id, o);
  }
  function whole(l) {
    if (!Array.isArray(l)) return;
    const ids = new Set(l.map((c) => c && c.id)); for (const id of all.keys()) if (!ids.has(id)) all.delete(id);
    l.forEach(take); hear(); tell(); changed();
  }
  /// Every channel has to be asked for by its own id: "all", as the notes say, is accepted but reports nothing (3.5 on a Mac)
  function hear() {
    if (!open) return;
    const sub = (id, isEnabled) => ask(3, "setSubscription", { levelMeterChanged: { isEnabled, type: "channel", id } });
    let was = false;                  // one that is no longer reported must not keep its last level
    for (const id of hears) if (!wanted.includes(id) || !all.has(id)) { was = was || levels.get(id) > 0; hears.delete(id); levels.delete(id); sub(id, false); }
    for (const id of wanted) if (all.has(id) && !hears.has(id)) { hears.add(id); sub(id, true); }
    if (was) loud();
  }
  function meter(l) {                 // about 20 times a second while something plays, 0 to 1 and already smooth
    let news = false;
    for (const c of Array.isArray(l) ? l : []) {
      if (!c || c.subId || !hears.has(c.id)) continue;
      let v = Math.max(+c.levelLeftPercentage || 0, +c.levelRightPercentage || 0); if (v > 1) v /= 100;      // the notes speak of 0 to 100
      v = Math.round(Math.min(1, v) * 50) / 50;
      if (v !== (levels.get(c.id) || 0)) { levels.set(c.id, v); news = true; }
    }
    if (news) loud();
  }
  function heard(m) {
    const moved = moves.get(m.id); moves.delete(m.id); if (moved) moved(!m.error);
    if (m.id && m.error) { log("wave link: " + (m.error.message || "error")); if (m.id > 10) reload(); return; }
    if (m.id === 2) whole(m.result && m.result.channels);
    else if (m.id > 10) { if (!mine.size) reload(); }                          // what it really is now
    else if (m.method === "channelsChanged") whole(m.params && m.params.channels);
    else if (m.method === "channelChanged") { take(m.params); tell(); changed(); }
    else if (m.method === "levelMeterChanged") meter(m.params && m.params.channels);
    else if (m.method === "focusedAppChanged") { const id = m.params && m.params.id; if (typeof id === "string" && id !== US && id !== front) { front = id; changed(); } }
  }
  function connect(i = 0) {
    clearTimeout(again);
    if (!on || ws) return;
    if (i >= PORTS.length) { again = setTimeout(connect, RETRY); return; }
    const s = ws = new WebSocket("ws://127.0.0.1:" + PORTS[i], { origin: "streamdeck://", handshakeTimeout: 1500 });
    const slow = setTimeout(() => s.terminate(), 3000);                       // something else that never answers
    s.on("error", () => {});
    s.on("open", () => ask(1, "getApplicationInfo"));
    s.on("message", (d) => {
      let m; try { m = JSON.parse(d); } catch { return; }
      if (open) return heard(m);
      if (m.id !== 1) return;
      if (!(m.result && m.result.appID === "EWL" && m.result.interfaceRevision >= 1)) return s.terminate();
      clearTimeout(slow); open = true; log("wave link: connected"); reload(); ask(3, "setSubscription", { focusedAppChanged: { isEnabled: true } });      // says at once which one it is
    });
    s.on("close", () => {
      clearTimeout(slow); if (ws !== s) return;
      const was = open; gone();
      if (was) { log("wave link: closed"); tell(); changed(); again = setTimeout(connect, 1000); } else connect(i + 1);
    });
  }
  function gone() {
    const was = [...levels.values()].some((v) => v > 0);
    ws = null; open = false; front = ""; for (const m of [all, mine, next, levels, hears]) m.clear();
    for (const f of [...moves.values()]) f(false); moves.clear();
    if (was) loud();
  }
  function flush() {
    sender = null;
    if (!next.size) return;
    next.forEach((level, id) => ask(++seq, "setChannel", { id, level })); next.clear();
    sender = setTimeout(flush, EVERY);
  }
  return {
    state, list, channel: (id) => all.get(id),
    use(v) {
      if (v === on) return;
      on = v;
      if (on) connect(); else { clearTimeout(again); const s = ws; gone(); if (s) s.terminate(); }
      tell(); changed();
    },
    /// turning a muted channel leaves it muted: a microphone must never go live by accident
    step(id, d) {
      const c = all.get(id); if (!c) return false;
      c.level = Math.round(Math.max(0, Math.min(1, c.level + d)) * 100) / 100;
      mine.set(id, Date.now() + SETTLE); next.set(id, c.level); if (!sender) flush();
      clearTimeout(settle); settle = setTimeout(() => { mine.clear(); reload(); }, SETTLE + 20);
      changed(); return true;
    },
    /// shows nothing by itself: the new state counts when Wave Link says so
    mute(id) { const c = all.get(id); if (!c) return false; ask(++seq, "setChannel", { id, isMuted: !c.muted }); return true; },
    /// how loud a channel is right now, 0 to 1. Only for those someone listens to
    listen(ids) { wanted = [...new Set(ids)]; hear(); },
    loudness: (id) => { const c = all.get(id); return !c || c.muted ? 0 : levels.get(id) || 0; },
    /// the channel of the app in front, "" if it has none
    here: () => { if (front) for (const c of all.values()) if (c.apps.includes(front)) return c.id; return ""; },
    /// puts the app in front into a channel; Wave Link takes it out of its old one. done: whether it worked
    move(id, done) {
      if (!front || !all.has(id)) return false;
      if (all.get(id).apps.includes(front)) { done(true); return true; }
      moves.set(++seq, done); ask(seq, "addToChannel", { appId: front, channelId: id }); return true;
    },
  };
};
