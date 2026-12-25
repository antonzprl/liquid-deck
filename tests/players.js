// Apple Music and Cider in the engine: who gets asked and when, whose song counts, what a press does, and that no log holds a song or the token. node players.js <port> (and the one after it)
const { WebSocketServer } = require("ws"), { spawn } = require("child_process"), assert = require("assert"), fs = require("fs"), path = require("path");
const port = +process.argv[2], T = path.join(__dirname, "../.test"), dir = path.join(T, "players-engine"), asked = path.join(dir, "asked.txt"), secret = "madeupCiderPhrase";
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir + "/data", { recursive: true }); fs.writeFileSync(asked, "");
process.env.NEO_CIDER_PORT = port + 1;
const { ciderCover } = require("../engine/src/players"), kids = [];
let engine, cider = [], state = {}, strip = {}, images = 0;
const log = () => fs.readFileSync(asked, "utf8").trim().split("\n"), count = (w) => log().filter((l) => l.startsWith(w)).length + cider.filter((l) => l.startsWith(w)).length;
const until = async (f, what, ms = 5000) => { const t = Date.now(); while (!f()) { if (Date.now() - t > ms) assert.fail("never: " + what); await wait(20); } };
const done = (e) => { kids.forEach((k) => { k.removeAllListeners("exit"); k.kill(); }); console.log("players:", e ? "FAILED " + e.message : "ok"); process.exit(e ? 1 : 0); };
new WebSocketServer({ port, host: "127.0.0.1" }).on("connection", async (ws) => { try {
  ws.on("message", (d) => { const m = JSON.parse(d); if (m.event === "neoState") state = m.payload; if (m.event === "neoStrip" && !m.payload.loud) strip = m.payload; if (m.event === "setImage") images++; });
  const say = (event, context, payload = {}) => ws.send(JSON.stringify({ event, action: context.split(" ")[0], context, payload }));
  const conf = (o) => say("neoConfig", "x", { music: false, cider: false, dark: false, ...o });
  const show = (c, settings = {}) => say("willAppear", c, { coordinates: { column: 1, row: 0 }, settings }), hide = (c) => say("willDisappear", c);
  const tap = async (c, ms = 60) => { say("keyDown", c); await wait(ms); say("keyUp", c); };
  // only Spotify, as always: nobody else gets asked, not even with an Infobar and a song dial there
  await wait(300); conf({}); show("infobar"); show("strip", { dials: ["vol", "spotify"] });
  await until(() => strip.spotify && strip.spotify.name === "Green Hills", "Spotify on the dial"); await wait(2300);
  assert.equal(count("ASK music"), 0, "asked Music without a reason"); assert.deepEqual(Object.keys(strip.spotify), ["running", "playing", "name", "artist", "art"]);
  // both switched on: Spotify stays in front while it plays; paused with the dial, the song of Music comes, and the dial controls that one
  conf({ music: true, cider: true }); await until(() => state.music === "on" && state.cider === "closed", "Music on, Cider closed"); await wait(300); assert.equal(strip.spotify.name, "Green Hills");
  say("neoDial", "strip", { kind: "spotify", ticks: 0 }); await until(() => strip.spotify.app === "Apple Music" && strip.spotify.name === "Paper Lanterns", "Music on the dial"); assert.ok(fs.statSync(strip.spotify.art).size > 1000, "no cover");
  say("neoDial", "strip", { kind: "spotify", ticks: 2 }); await until(() => strip.spotify.name === "Streamed Song", "the next song"); assert.equal(strip.spotify.art, "", "an old cover stayed"); assert.equal(count("DO spotify"), 1);
  say("neoDial", "strip", { kind: "spotify", ticks: 0 }); await until(() => strip.spotify.playing === false, "paused"); await wait(700); assert.equal(strip.spotify.app, "Apple Music", "a paused song jumped back to another app");
  // in the dark nobody asks
  conf({ music: true, cider: true, dark: true }); await wait(400); let n = count("ASK music"); await wait(4300); assert.equal(count("ASK music"), n, "asked in the dark");
  // Cider is opened. It wants a token; a refused one is shown and never logged
  const c = spawn(process.execPath, [path.join(__dirname, "cider.js"), port + 1, secret]); kids.push(c); c.stdout.on("data", (d) => cider.push(...String(d).trim().split("\n"))); await until(() => cider.includes("READY"), "a simulated Cider");
  const token = (t) => fs.writeFileSync(dir + "/data/cider-token.json", JSON.stringify({ token: t }));
  conf({}); show("cider"); await until(() => state.cider === "token", "asks for a token"); token("wrong" + secret); conf({}); await wait(500); assert.equal(state.cider, "token"); n = images; await tap("cider"); await wait(300);
  token("not a header\n" + secret); conf({}); await wait(300); assert.equal(state.cider, "token");
  token(secret); conf({}); await until(() => state.cider === "on", "the right token"); await until(() => strip.spotify.app === "Cider" && strip.spotify.name === "Violet Hours", "Cider on the dial because its button is there"); assert.ok(strip.spotify.art);
  await tap("cider"); await until(() => cider.includes("DO cider playpause"), "a press"); await until(() => !strip.spotify.playing, "paused in Cider"); await tap("cider"); await until(() => strip.spotify.playing, "plays again"); await wait(2700);
  await tap("cider", 700); await until(() => strip.spotify.name === "Golden Afternoon", "a hold is the next song"); assert.equal(cider.filter((l) => l === "DO cider playpause").length, 2, "the hold also paused");
  await tap("cider", 700); await until(() => strip.spotify.name === "Elsewhere", "one more"); await wait(400); assert.equal(strip.spotify.art, ""); assert.ok(!log().some((l) => l.includes("covers.example.com")), "a cover from anywhere was fetched");
  // quieter while you dictate, and back
  show("dictate", { hotkey: "2,1835008" }); await wait(200); await tap("dictate"); await until(() => cider.includes("VOLUME cider 0.1"), "quieter"); await until(() => cider.filter((l) => l.startsWith("VOLUME")).at(-1) === "VOLUME cider 0.5", "loud again", 9000);
  // again while it still gets louder: it must end as loud as it was
  const vols = () => cider.filter((l) => l.startsWith("VOLUME")).map((l) => +l.split(" ")[2]), low = vols().length; await tap("dictate"); await until(() => vols().length >= low + 5 && vols().at(-1) === 0.1, "quieter again"); const up = vols().length;
  await until(() => vols().length >= up + 2, "it rises", 9000); await tap("dictate"); await until(() => vols().slice(up + 2).includes(0.1), "quieter while it rose", 9000); await until(() => vols().at(-1) === 0.5, "as loud as before", 9000); await wait(700); assert.equal(vols().at(-1), 0.5);
  hide("cider"); await wait(400); n = count("ASK cider"); await wait(2500); assert.equal(count("ASK cider"), n, "asked although its button is gone");
  // closed again
  show("cider"); c.kill(); await until(() => state.cider === "closed", "closed", 12000); await tap("cider"); await until(() => log().some((l) => l === "OPEN -g -a Cider"), "a press opens it"); assert.equal(count("UNGUARDED"), 0);
  // something else on that port is not Cider
  const http = require("http").createServer((q, a) => { a.writeHead(404); a.end("{}"); }); await new Promise((ok) => http.listen(port + 1, "127.0.0.1", ok)); conf({}); await until(() => state.cider === "error", "another program there", 12000); http.close(); http.closeAllConnections();
  assert.equal(ciderCover("https://is1-ssl.mzstatic.com/a/{w}x{h}bb.jpg"), "https://is1-ssl.mzstatic.com/a/320x320bb.jpg");
  for (const u of ["http://is1-ssl.mzstatic.com/a", "https://mzstatic.com.example.com/a", "https://example.com/a", "file:///etc/hosts", "https://u:p@is1-ssl.mzstatic.com/a", "https://is1-ssl.mzstatic.com:8443/a", "", null, 5]) assert.equal(ciderCover(u), "", "allowed " + u);
  const l = fs.readFileSync(dir + "/data/engine.log", "utf8"); for (const s of [secret, "Violet", "Lanterns", "Sample", "Band", "Golden"]) assert.ok(!l.includes(s), s + " is in the log: " + l.split("\n").find((x) => x.includes(s))); assert.match(l, /cider: token/);
  done();
} catch (e) { done(e); } });
engine = spawn(process.execPath, [T + "/engine/engine.js", "-port", port, "-engineUUID", "X", "-registerEvent", "registerEngine", "-info", "{}"], { env: { ...process.env, HOME: dir, NEO_DATA: dir + "/data", NEO_PX: "96", NEO_PLAYERS: "spotify:play,music:play", NEO_ASKED: asked, NODE_OPTIONS: `--require="${__dirname}/safe-nodraw.js"` } });
kids.push(engine); engine.stderr.on("data", (d) => process.stdout.write("STDERR: " + d)); engine.on("exit", (c) => done(new Error("the engine stopped: " + c)));
