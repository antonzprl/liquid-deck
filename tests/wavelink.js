// A simulated Wave Link, as strict as the real 3.5 on a Mac: only for "streamdeck://", params must be an object, changes are announced to everyone.
// node wavelink.js <port>: prints what it was asked to change. "slow" as a second word: the first mute is refused, like a channel that can't be muted
const { WebSocketServer } = require("ws");
const image = { imgData: "" }, mixes = [];
const channels = [
  { id: "MUSIC-1", name: "Music", type: "Software", level: 0.5, isMuted: false, apps: [{ id: "com.apple.Music", name: "Music" }], effects: [], image, mixes },
  { id: "MIC-2", name: "Microphone", type: "Hardware", level: 0.8, isMuted: false, effects: [], image, mixes },
  { id: "GAME-3", name: "Games and Everything Else", type: "Software", level: 1, isMuted: false, apps: [{ id: "a", name: "a" }, { id: "b", name: "b" }], effects: [], image, mixes }];
let refuse = process.argv[3] === "slow";
const s = new WebSocketServer({ host: "127.0.0.1", port: +process.argv[2], verifyClient: (i, done) => done(i.origin === "streamdeck://", 400) }, () => console.log("READY"));
const all = (o) => s.clients.forEach((w) => w.send(JSON.stringify({ jsonrpc: "2.0", ...o })));
s.on("connection", (w) => w.on("message", (d) => {
  const m = JSON.parse(d), say = (o) => w.send(JSON.stringify({ jsonrpc: "2.0", id: m.id, ...o }));
  if (m.params === null) return say({ error: { code: -32602, message: "Invalid params" } });
  if (m.method === "getApplicationInfo") return say({ result: { appID: "EWL", name: "Wave Link 3", operatingSystem: "mac", interfaceRevision: 2 } });
  if (m.method === "getChannels") return say({ result: { channels } });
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
  if (what === "quit") process.exit();
}));
