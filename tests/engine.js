// Plays the app: shows every button, presses each one short and long, checks the engine survives.
// node engine.js <port> <wallpaper folder>     (HOME and NEO_DATA must be test folders)
const { WebSocketServer } = require("ws"), { spawn } = require("child_process"), path = require("path");
const port = +process.argv[2], settings = { theme: process.argv[3], hotkey: "2,1835008", shortcut: "Test", status: "Test Status" };
const keys = [["volup", 0, 0], ["voldown", 0, 1], ["spotify", 1, 0], ["focus", 2, 0], ["newchat", 3, 0], ["lamp", 1, 1], ["claudeapp", 2, 1], ["dictate", 3, 1]];
// a desk lamp that is on: white, with only the bulb and its light in yellow. Off, or with any other icon, a light looks as always
const { lamp } = require("../engine/src/look.js"), lit = lamp(true, "lamp.desk"), yellow = lit.filter((l) => /^#ffd60a/.test(l.c || ""));
if (yellow.length !== 2 || !yellow.every((l) => l.cut) || !lit.some((l) => l.n === "lamp.desk.fill" && l.c === "#ffffff" && !l.cut) || lamp(true)[1].n !== "lightbulb.fill"
  || lamp(true, "bolt.fill")[1].n !== "lightbulb.fill" || lamp(false, "lamp.desk")[0].n !== "lightbulb") { console.log("the desk lamp looks wrong"); process.exit(1); }
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
let pictures = 0;
new WebSocketServer({ port }).on("connection", async (ws) => {
  ws.on("message", (m) => { if (["setImage", "setFeedback", "neoMirror"].includes(JSON.parse(m).event)) pictures++; });
  const ev = (event, [a, column, row], extra = {}) => ws.send(JSON.stringify({ event, action: a, context: a, device: "D", payload: { coordinates: { column, row }, settings, ...extra } }));
  await wait(200); keys.forEach((k) => ev("willAppear", k)); ev("willAppear", ["infobar", 1, 0], { controller: "Neo" });
  await wait(400);
  for (const k of keys) { ev("keyDown", k); await wait(120); ev("keyUp", k); await wait(380); ev("keyDown", k); await wait(900); ev("keyUp", k); await wait(300); }
  await wait(1500);
  if (pictures < 9) { console.log(`only ${pictures} pictures`); process.exit(1); }
  console.log("ALL OK, still alive"); p.removeAllListeners("exit"); p.kill(); process.exit(0);
});
const p = spawn(process.execPath, [path.join(__dirname, "../.test/engine/engine.js"), "-port", port, "-engineUUID", "X", "-registerEvent", "registerEngine", "-info", "{}"]);
p.stderr.on("data", (d) => process.stdout.write("STDERR: " + d));
p.on("exit", (c) => { console.log("ENGINE EXITED", c); process.exit(1); });
