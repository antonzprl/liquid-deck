// A simulated Wave Link, as strict as the real 3.5 on a Mac: only for "streamdeck://", params must be an object, changes are announced to everyone.
// node wavelink.js <port>: prints what it was asked to change. "slow" as a second word: the first mute and the first move are refused; "play": there is sound
const { WebSocketServer } = require("ws");
const image = { imgData: "" }, mixes = [];
const channels = [
  { id: "MUSIC-1", name: "Music", type: "Software", level: 0.5, isMuted: false, apps: [{ id: "com.apple.Music", name: "Music" }], effects: [], image, mixes },
  { id: "MIC-2", name: "Microphone", type: "Hardware", level: 0.8, isMuted: false, effects: [], image, mixes },
  { id: "GAME-3", name: "Games and Everything Else", type: "Software", level: 1, isMuted: false, apps: [{ id: "a", name: "a" }, { id: "b", name: "b" }], effects: [], image, mixes }];
let refuse = process.argv[3] === "slow", stuck = refuse, front = { id: "com.example.browser", name: "Browser" }, step = 0;
const loud = {}, song = process.argv[3] === "play" ? { "MUSIC-1": [0.35, 0.6, 0.95, 0.7, 0.5, 0.8, 0.45], "MIC-2": [0.2, 0.3, 0.5, 0.4] } : {};
const s = new WebSocketServer({ host: "127.0.0.1", port: +process.argv[2], verifyClient: (i, done) => done(i.origin === "streamdeck://", 400) }, () => console.log("READY"));
const all = (o) => s.clients.forEach((w) => w.send(JSON.stringify({ jsonrpc: "2.0", ...o })));
const focus = () => { const c = channels.find((x) => (x.apps || []).some((a) => a.id === front.id)); return { method: "focusedAppChanged", params: { ...front, ...(c ? { channel: { id: c.id } } : {}) } }; };
// levels only for channels asked for by their own id, 20 times a second
setInterval(() => { step++; s.clients.forEach((w) => { const l = [...(w.hears || [])].map((id) => { const v = loud[id] ?? (song[id] ? song[id][step % song[id].length] : 0); return { id, levelLeftPercentage: v, levelRightPercentage: v * 0.9 }; });
  if (l.length) w.send(JSON.stringify({ jsonrpc: "2.0", method: "levelMeterChanged", params: { channels: l } })); }); }, 50);
s.on("connection", (w) => w.on("message", (d) => {
  const m = JSON.parse(d), say = (o) => w.send(JSON.stringify({ jsonrpc: "2.0", id: m.id, ...o }));
  if (m.params === null) return say({ error: { code: -32602, message: "Invalid params" } });
  if (m.method === "getApplicationInfo") return say({ result: { appID: "EWL", name: "Wave Link 3", operatingSystem: "mac", interfaceRevision: 2 } });
  if (m.method === "getChannels") return say({ result: { channels } });
  if (m.method === "setSubscription") {
    const f = m.params.focusedAppChanged, l = m.params.levelMeterChanged; w.hears = w.hears || new Set();
    if (l && !["channel", "mix", "input", "output"].includes(l.type)) return say({ error: { code: -32602, message: "Invalid params" } });
    if (l && channels.some((c) => c.id === l.id)) { w.hears[l.isEnabled ? "add" : "delete"](l.id); console.log("HEAR", l.id, l.isEnabled); }
    say({ result: null }); if (f && f.isEnabled) { w.focus = true; w.send(JSON.stringify({ jsonrpc: "2.0", ...focus() })); }
    return;
  }
  if (m.method === "addToChannel") {
    const c = channels.find((x) => x.id === m.params.channelId); console.log("MOVE", m.params.appId, m.params.channelId);
    if (!c || stuck) { stuck = false; return say({ error: { code: -32000, message: "refused" } }); }
    const old = channels.filter((x) => x !== c && (x.apps || []).some((a) => a.id === m.params.appId));
    old.forEach((o) => { o.apps = o.apps.filter((a) => a.id !== m.params.appId); });                // an app is only ever in one
    c.apps = [...(c.apps || []).filter((a) => a.id !== m.params.appId), { id: m.params.appId, name: front.name }];
    say({ result: c }); [...old, c].forEach((o) => all({ method: "channelChanged", params: o })); return;
  }
  if (m.method !== "setChannel") return say({ error: { code: -32601, message: "Method not found" } });
  const { id, ...change } = m.params, c = channels.find((x) => x.id === id);
  console.log("SET", id, JSON.stringify(change));
  if (!c || (refuse && "isMuted" in change)) { refuse = false; return say({ error: { code: -32000, message: "refused" } }); }
  Object.assign(c, change); say({ result: {} }); all({ method: "channelChanged", params: { id, ...change } });
}));
process.stdin.on("data", (d) => String(d).split("\n").forEach((l) => {      // what somebody does in Wave Link itself
  const [what, id, v] = l.split(" "), c = channels.find((x) => x.id === id);
  if (what === "level") { c.level = +v; all({ method: "channelChanged", params: { id, level: +v } }); }
  if (what === "mute") { c.isMuted = v === "on"; all({ method: "channelChanged", params: { id, isMuted: c.isMuted } }); }
  if (what === "remove") { channels.splice(channels.indexOf(c), 1); all({ method: "channelsChanged", params: { channels } }); }
  if (what === "loud") loud[id] = +v;
  if (what === "front") { front = { id, name: id }; s.clients.forEach((w) => { if (w.focus) w.send(JSON.stringify({ jsonrpc: "2.0", ...focus() })); }); }
  if (what === "quit") process.exit();
}));
