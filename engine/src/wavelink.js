// Elgato Wave Link: volume and mute of its channels. Speaks to the app on this Mac the way Elgato's own Stream Deck plugin does: JSON-RPC over a
// WebSocket, written down at github.com/Agash/WaveLink.Client. Nothing official, an update of Wave Link can change it. Only runs while switched on.
const WebSocket = require("ws");
const PORTS = process.env.NEO_WAVE_PORT ? [+process.env.NEO_WAVE_PORT] : Array.from({ length: 10 }, (_, i) => 1884 + i);
const RETRY = 5000, EVERY = 40, SETTLE = 700;      // ms: look for the app again, between two volumes while turning, until its own number counts again

/// changed: a volume or mute; told: the list of channels or the connection
module.exports = ({ log, changed, told }) => {
  let on = false, ws = null, open = false, again = null, seq = 10, said = "", sender = null, settle = null;
  const all = new Map(), mine = new Map(), next = new Map();      // channels; until when our own volume counts; volumes still to send
  const ask = (id, method, params = {}) => { if (ws && ws.readyState === 1) ws.send(JSON.stringify({ id, jsonrpc: "2.0", method, params })); };
  const reload = () => ask(2, "getChannels");
  const tell = () => { const s = JSON.stringify([state(), list()]); if (s !== said) { said = s; told(); } };
  const state = () => (!on ? "off" : open ? "on" : "closed");
  const list = () => [...all.values()].map(({ id, name }) => ({ id, name }));

  function take(c) {                  // sometimes only what changed
    if (!c || typeof c.id !== "string") return;
    const o = all.get(c.id) || { id: c.id, name: "", level: 0, muted: false, mic: false, app: "" };
    if (typeof c.name === "string") o.name = c.name;
    if (typeof c.type === "string") o.mic = c.type === "Hardware";
    if (Array.isArray(c.apps)) o.app = c.apps.length === 1 ? String(c.apps[0].id || "") : "";
    if (typeof c.isMuted === "boolean") o.muted = c.isMuted;
    if (typeof c.level === "number" && Date.now() >= (mine.get(c.id) || 0)) o.level = Math.max(0, Math.min(1, c.level));
    all.set(c.id, o);
  }
  function whole(l) {
    if (!Array.isArray(l)) return;
    const ids = new Set(l.map((c) => c && c.id)); for (const id of all.keys()) if (!ids.has(id)) all.delete(id);
    l.forEach(take); tell(); changed();
  }
  function heard(m) {
    if (m.id && m.error) { log("wave link: " + (m.error.message || "error")); if (m.id > 10) reload(); return; }
    if (m.id === 2) whole(m.result && m.result.channels);
    else if (m.id > 10) { if (!mine.size) reload(); }                          // what it really is now
    else if (m.method === "channelsChanged") whole(m.params && m.params.channels);
    else if (m.method === "channelChanged") { take(m.params); tell(); changed(); }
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
      clearTimeout(slow); open = true; log("wave link: connected"); reload();
    });
    s.on("close", () => {
      clearTimeout(slow); if (ws !== s) return;
      const was = open; ws = null; open = false; all.clear(); mine.clear(); next.clear();
      if (was) { log("wave link: closed"); tell(); changed(); again = setTimeout(connect, 1000); } else connect(i + 1);
    });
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
      if (on) connect(); else { clearTimeout(again); const s = ws; ws = null; open = false; all.clear(); mine.clear(); next.clear(); if (s) s.terminate(); }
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
  };
};
