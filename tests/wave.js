// The connection to Wave Link against a simulated one. node wave.js <port>
const { spawn } = require("child_process"), assert = require("assert"), path = require("path");
const port = process.argv[2]; process.env.NEO_WAVE_PORT = port;
const wait = (ms) => new Promise((r) => setTimeout(r, ms)), asked = [];
let fake, changes = 0, lists = 0, louds = 0; const logs = [];
const start = (...a) => new Promise((ok) => { fake = spawn(process.execPath, [path.join(__dirname, "wavelink.js"), port, ...a]);
  fake.stdout.on("data", (d) => String(d).trim().split("\n").forEach((l) => l === "READY" ? ok() : asked.push(l))); fake.stderr.on("data", (d) => console.log(String(d))); });
const until = async (f, what, ms = 8000) => { const t = Date.now(); while (!f()) { if (Date.now() - t > ms) assert.fail("never: " + what); await wait(10); } };
(async () => {
  const w = require("../engine/src/wavelink")({ log: (l) => logs.push(l), changed: () => changes++, told: () => lists++, loud: () => louds++ });
  assert.equal(w.state(), "off"); assert.equal(w.step("MUSIC-1", 0.1), false); assert.equal(w.mute("MUSIC-1"), false);
  w.use(true); assert.equal(w.state(), "closed");                                     // Wave Link isn't open yet
  await wait(100); await start("slow"); await until(() => w.list().length === 3, "found after it was opened");
  assert.equal(w.state(), "on"); assert.deepEqual(w.list()[0], { id: "MUSIC-1", name: "Music" });
  assert.equal(w.channel("MUSIC-1").app, "com.apple.Music"); assert.equal(w.channel("GAME-3").app, ""); assert.equal(w.channel("MIC-2").mic, true);
  // turning: at once on the deck, few messages, and Wave Link ends up with the same volume
  for (let i = 0; i < 20; i++) { w.step("MUSIC-1", 0.02); await wait(5); }
  assert.equal(w.channel("MUSIC-1").level, 0.9); await wait(900);
  const sent = asked.filter((l) => l.includes("level")); assert.ok(sent.length < 8, "too many messages: " + sent.length); assert.equal(sent.at(-1), 'SET MUSIC-1 {"level":0.9}');
  assert.equal(w.channel("MUSIC-1").level, 0.9); w.step("MUSIC-1", 5); assert.equal(w.channel("MUSIC-1").level, 1); await wait(800);
  // mute counts only once Wave Link says so; the first one is refused
  w.mute("MIC-2"); assert.equal(w.channel("MIC-2").muted, false); await wait(150); assert.equal(w.channel("MIC-2").muted, false, "showed a mute that never happened");
  w.mute("MIC-2"); await until(() => w.channel("MIC-2").muted, "muted", 500);
  w.step("MIC-2", 0.1); await wait(900); assert.equal(w.channel("MIC-2").muted, true, "turning made a muted microphone live"); assert.equal(w.channel("MIC-2").level, 0.9);
  // sound levels: only of the channels someone shows, none while muted, and no old one stays
  const say = (l) => fake.stdin.write(l + "\n"), hear = () => asked.filter((l) => l.startsWith("HEAR")).join(", ");
  say("loud MUSIC-1 0.5"); say("loud GAME-3 0.7"); await wait(200); assert.equal(w.loudness("MUSIC-1"), 0); assert.equal(hear(), "", "asked for levels nobody shows");
  w.listen(["MUSIC-1", "MUSIC-1", "gone"]); await until(() => w.loudness("MUSIC-1") === 0.5, "a sound level", 1000); assert.equal(w.loudness("GAME-3"), 0); assert.equal(hear(), "HEAR MUSIC-1 true"); assert.ok(louds > 0);
  let q = louds; await wait(300); assert.equal(louds, q, "the same level again is no news");
  w.mute("MUSIC-1"); await until(() => w.loudness("MUSIC-1") === 0, "silent while muted", 500); w.mute("MUSIC-1"); await until(() => w.loudness("MUSIC-1") === 0.5, "loud again", 500);
  q = louds; w.listen([]); assert.equal(w.loudness("MUSIC-1"), 0); assert.ok(louds > q, "the last level stayed"); await wait(100); assert.equal(hear(), "HEAR MUSIC-1 true, HEAR MUSIC-1 false"); w.listen(["GAME-3"]);
  // the app in front: which channel it plays in, and putting it into another one. The first move is refused
  assert.equal(w.here(), ""); let done = []; assert.equal(w.move("gone", () => {}), false);
  assert.ok(w.move("MUSIC-1", (ok) => done.push(ok))); await until(() => done.length === 1, "an answer", 500); assert.deepEqual(done, [false]); assert.equal(w.here(), "", "showed a move that never happened");
  w.move("MUSIC-1", (ok) => done.push(ok)); await until(() => w.here() === "MUSIC-1", "moved", 500); assert.equal(done[1], true); assert.equal(w.channel("MUSIC-1").app, "", "two apps, no icon");
  w.move("GAME-3", (ok) => done.push(ok)); await until(() => w.here() === "GAME-3", "moved on", 500); assert.equal(w.channel("MUSIC-1").app, "com.apple.Music");
  q = asked.length; w.move("GAME-3", (ok) => done.push(ok)); await wait(100); assert.deepEqual(done, [false, true, true, true]); assert.equal(asked.length, q, "it is there already");
  say("front com.apple.Music x"); await until(() => w.here() === "MUSIC-1", "another app in front", 500); say("front dev.liquiddeck.app x"); await wait(150); assert.equal(w.here(), "MUSIC-1", "our own window must not count");
  // somebody changes it in Wave Link, removes a channel, quits and opens it again
  let n = changes; fake.stdin.write("level GAME-3 0.25\n"); await until(() => w.channel("GAME-3").level === 0.25, "a volume from Wave Link", 500); assert.ok(changes > n);
  fake.stdin.write("mute MIC-2 off\n"); await until(() => !w.channel("MIC-2").muted, "a mute from Wave Link", 500);
  n = lists; fake.stdin.write("remove GAME-3 x\n"); await until(() => w.list().length === 2, "a removed channel", 500); assert.ok(lists > n);
  fake.stdin.write("quit x x\n"); await until(() => w.state() === "closed", "closed", 1000); assert.equal(w.channel("MIC-2"), undefined); assert.equal(w.here(), ""); assert.equal(w.move("MUSIC-1", () => {}), false);
  await start(); await until(() => w.state() === "on" && w.list().length === 3, "open again"); fake.stdin.write("loud GAME-3 0.4\n"); await until(() => w.loudness("GAME-3") === 0.4, "levels after it was opened again", 1000);
  w.use(false); assert.equal(w.state(), "off"); assert.equal(w.list().length, 0); fake.stdin.write("quit x x\n");
  console.log("wave link connection: ok"); process.exit();
})().catch((e) => { console.log("wave link connection: FAILED " + e.message); if (fake) fake.kill(); process.exit(1); });
