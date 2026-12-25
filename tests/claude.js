// Switching the Claude connections on and off must leave Claude Code's settings exactly as they were.
// node claude.js <test folder>
const fs = require("fs"), path = require("path"), { execFileSync } = require("child_process"), assert = require("assert");
const T = path.join(process.argv[2], "connect"); fs.rmSync(T, { recursive: true, force: true });
const own = { model: "opus", statusLine: { type: "command", command: "echo \"mine: $(wc -c | tr -d ' ')\"", padding: 1 }, hooks: { Stop: [{ hooks: [{ type: "command", command: "say done" }] }], PreToolUse: [{ matcher: "Bash", hooks: [] }] } };
let n = 0;
function home(settings) {
  const H = path.join(T, "it's home " + ++n), D = path.join(H, "Application Support/Liquid Deck"); fs.mkdirSync(path.join(H, ".claude"), { recursive: true });
  const file = path.join(H, ".claude/settings.json"); if (settings !== undefined) fs.writeFileSync(file, settings);
  process.env.HOME = H; const c = require("../engine/src/claude")(D, () => {});
  return { c, D, get: () => JSON.parse(fs.readFileSync(file, "utf8")), raw: () => fs.readFileSync(file, "utf8") };
}
const input = JSON.stringify({ session_id: "secret", cwd: "/x", rate_limits: { five_hour: { used_percentage: 42.5, resets_at: Math.floor(Date.now() / 1000) + 3600 }, seven_day: { used_percentage: 7, resets_at: 1000 } } });
for (const before of [undefined, "{}", JSON.stringify(own)]) {
  const { c, D, get, raw } = home(before), old = before ? JSON.parse(before) : {};
  assert.deepEqual([c.status().usage, c.status().messages], [false, false]);
  c.setUsage(true); c.setUsage(true); c.setMessages(true); c.setMessages(true);
  assert.deepEqual([c.status().usage, c.status().messages], [true, true]);
  assert.equal(get().hooks.Stop.length, before && old.hooks ? 2 : 1);
  const addon = { name: "sample", events: [["Stop", "stop"], ["PreToolUse", "tool"]], file: path.join(D, "claude/it's one.sh"), text: "#!/bin/sh\n# one\n", more: { timeout: 5 } }, on = () => c.hooked(addon.events, addon.file);
  assert(!on()); c.hook(addon, true); c.hook(addon, true); assert.equal(get().hooks.Stop.length, before && old.hooks ? 3 : 2); assert(on());
  { const same = raw(); c.rehook({ ...addon, text: "two" }); assert.equal(fs.readFileSync(addon.file, "utf8"), "two"); assert.equal(raw(), same, "a new script, the settings stay as they are"); }
  const out = execFileSync("/bin/sh", ["-c", get().statusLine.command], { input }).toString();
  assert.equal(out.trim(), old.statusLine ? "mine: " + input.length : "", "your own status line");
  const saved = fs.readFileSync(path.join(D, "claude/usage.json"), "utf8");
  assert(!saved.includes("secret"), "only the limits are saved");
  assert.equal(c.usage().five_hour.utilization, 42.5); assert.equal(c.usage().seven_day, null, "a window that is over");
  execFileSync("/bin/sh", ["-c", get().statusLine.command], { input: "{}" }); assert.equal(c.usage().five_hour.utilization, 42.5, "no limits reported: keep the last ones");
  c.setMessages(false); assert(on(), "an add-on has its own switch"); c.hook(addon, false); assert(!on()); c.setUsage(false);
  assert.deepEqual(get(), old, "everything as before");
}
const b = home("{ broken"); assert.throws(() => b.c.setUsage(true)); assert.throws(() => b.c.setMessages(true)); assert.equal(b.raw(), "{ broken"); assert(b.c.status().error);
// the optional check, with a pretend Claude Code
const k = home("{}"), bin = path.join(process.env.HOME, ".local/bin"), prog = path.join(bin, "claude"); fs.mkdirSync(bin, { recursive: true });
const pretend = (s) => { fs.writeFileSync(prog, "#!/bin/sh\n" + s); fs.chmodSync(prog, 0o755); };
const ask = () => new Promise((r) => k.c.ask(r));
(async () => {
  process.env.ANTHROPIC_API_KEY = "secret";
  pretend(`[ -z "$ANTHROPIC_API_KEY" ] || exit 1\ncase "$*" in *--no-session-persistence*) ;; *) exit 1;; esac\necho '{"type":"system"}'\necho '{"type":"rate_limit_event","rate_limit_info":{"unifiedWindows":{"five_hour":{"utilization":0.87,"resetsAt":${Math.floor(Date.now() / 1000) + 900}},"seven_day":{"utilization":0.36,"resetsAt":${Math.floor(Date.now() / 1000) + 9000}}}}}'\n`);
  assert.equal(await ask(), ""); assert.deepEqual([k.c.usage().five_hour.utilization, k.c.usage().seven_day.utilization], [87, 36]);
  pretend("exit 1\n"); assert(await ask()); assert.equal(k.c.usage().five_hour.utilization, 87, "a failed check keeps the last numbers");
  // which Claude Code is there: the oldest one counts, and Node's number in the path is not its own
  { const v = home("{}"), H = process.env.HOME, pack = (d, ver) => { const f = path.join(H, d, "node_modules/@anthropic-ai/claude-code"); fs.mkdirSync(f, { recursive: true }); fs.writeFileSync(path.join(f, "package.json"), JSON.stringify({ name: "@anthropic-ai/claude-code", version: ver })); fs.writeFileSync(path.join(f, "cli.js"), ""); fs.chmodSync(path.join(f, "cli.js"), 0o755); return path.join(f, "cli.js"); };
    const at = (d, to) => { fs.mkdirSync(path.join(H, d), { recursive: true }); fs.symlinkSync(to, path.join(H, d, "claude")); };
    fs.mkdirSync(path.join(H, ".local/share/claude/versions"), { recursive: true }); const now = path.join(H, ".local/share/claude/versions/1.0.90"); fs.writeFileSync(now, ""); fs.chmodSync(now, 0o755); at(".local/bin", now); assert.equal(v.c.version(), "1.0.90");
    at(".nvm/versions/node/v22.3.0/bin", pack(".nvm/versions/node/v22.3.0/lib", "1.0.50")); assert.equal(v.c.version(), "1.0.50");
    pack(".claude/local", "1.0.9"); fs.writeFileSync(path.join(H, ".claude/local/claude"), "#!/bin/sh\n"); fs.chmodSync(path.join(H, ".claude/local/claude"), 0o755); assert.equal(v.c.version(), "1.0.9");
    fs.writeFileSync(path.join(T, "claude.js"), ""); fs.chmodSync(path.join(T, "claude.js"), 0o755); at(".volta/bin", path.join(T, "claude.js")); assert.equal(v.c.version(), null, "one that doesn't say"); }
console.log("claude connection: ok, settings restored exactly");
})().catch((e) => { console.log("claude connection: FAILED " + e.message); process.exit(1); });
