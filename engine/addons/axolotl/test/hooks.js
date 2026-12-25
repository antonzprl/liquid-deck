// What his hook tells Liquid Deck. node test/hooks.js <test folder>
const fs = require("fs"), path = require("path"), { execFileSync } = require("child_process"), assert = require("assert");
const T = path.join(process.argv[2], "pet-hook"); fs.mkdirSync(T, { recursive: true });
/// what the pet's hook says about a step. It must be quick, silent, and never pass on what the step was about
async function heard() {
  const sock = require("dgram").createSocket("udp4"); await new Promise((r) => sock.bind(0, "127.0.0.1", r));
  const file = path.join(T, "pet.sh"), code = require("../hooks").text;
  fs.writeFileSync(file, code.replace("/47811\n", `/${sock.address().port}\n`)); assert(fs.readFileSync(file, "utf8") !== code);
  const base = { session_id: "8e8afb48-1f1c-4871", transcript_path: "/x/PRIVATE.jsonl", cwd: "/x/PRIVATE", permission_mode: "default" };
  const say = (ev, more) => new Promise((r) => { const t = setTimeout(() => { sock.removeAllListeners("message"); r(null); }, 400); sock.once("message", (m) => { clearTimeout(t); r(m.toString()); });
    assert.equal(execFileSync("/bin/bash", [file, ev], { input: JSON.stringify({ ...base, ...more }), env: { ...process.env, __CFBundleIdentifier: "com.example.term" } }).toString(), "", "says nothing to Claude Code"); });
  const bash = (command) => ["tool", { hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: { command, description: "PRIVATE" } }], tool = (n) => ["tool", { tool_name: n, tool_input: { file_path: "/PRIVATE", command: "PRIVATE git push" } }];
  for (const [[ev, more], want] of [[["prompt", { prompt: 'PRIVATE "tool_name":"Bash"' }], "prompt||"], [bash("cd /PRIVATE && npm test"), "tool|testing|"], [bash("ls PRIVATE"), "tool|command|"], [bash('git commit -m "PRIVATE"'), "tool|commit|"], [bash("git push origin PRIVATE"), "tool|push|"],
    [bash("npm install PRIVATE"), "tool|install|"], [bash("./neo build"), "tool|build|"], [bash("cat latest.txt"), "tool|command|"], [bash("curl https://PRIVATE"), "tool|web|"], [tool("Edit"), "tool|writing|"], [tool("Read"), "tool|reading|"], [tool("Grep"), "tool|searching|"], [tool("mcp__PRIVATE__x"), "tool|plug|"],
    [bash("ssh PRIVATE ls"), "tool|remote|"], [bash("docker compose up"), "tool|server|"], [bash("npm run dev"), "tool|server|"], [bash("python3 PRIVATE.py"), "tool|python|"], [bash("git diff PRIVATE"), "tool|branches|"], [bash("rm PRIVATE"), "tool|cleanup|"], [bash("sleep 5"), "tool|waiting|"], [tool("mcp__PRIVATE_Browser__click"), "tool|browser|"], [tool("Monitor"), "tool|waiting|"],
    [tool("AskUserQuestion"), "tool|asks|"], [tool("Agent"), "tool|agents|"], [["tool", { agent_id: "a1", tool_name: "Write", tool_input: { content: "x".repeat(3e6) + "PRIVATE" } }], "tool|writing|a1"], [["done", { tool_name: "Bash", tool_response: { stdout: "PRIVATE" } }], "done|command|"], [["asks", { tool_name: "WebFetch", tool_input: { url: "PRIVATE" } }], "asks|web|"], [["broke", { agent_id: "a1", tool_name: "Read", error: "PRIVATE" }], "broke|reading|a1"],
    [["note", { message: "PRIVATE", notification_type: "permission_prompt" }], "asks|note|"], [["note", { message: "PRIVATE", notification_type: "idle_prompt" }], null], [["fail", { error: "rate_limit" }], "fail|limit|"], [["fail", { error: "server_error" }], "fail||"], [["hello", { source: "compact" }], "hello|compact|"], [["hello", { source: "startup" }], "hello||"]]) {
    const m = await say(ev, more), p = m && m.split("\t"); assert(!/PRIVATE/.test(m || ""), "passes on nothing private");
    assert.equal(p && [p[1], p[3], p[5]].join("|"), want, JSON.stringify(more).slice(0, 90)); if (p) assert.deepEqual([p[0], p[2], p[4]], ["axolotl", base.session_id, "com.example.term"]);
  }
  const t0 = Date.now(); for (let i = 0; i < 20; i++) execFileSync("/bin/bash", [file, "done"], { input: "{}" }); console.log(`pet hook: ${((Date.now() - t0) / 20).toFixed(0)} ms each`);
  sock.close();
}
{ const { known, events } = require("../hooks"), n = (v) => known(v).map((e) => e[0]), has = (v, e) => n(v).includes(e);
  assert(!has(null, "Interrupt") && !has(null, "StopFailure") && has(null, "Stop")); assert(!has("2.0.30", "SubagentStart") && has("2.0.43", "SubagentStart") && !has("2.0.44", "PermissionRequest") && has("2.1.77", "PermissionRequest")); assert(!has("2.1.77", "StopFailure") && has("2.1.78", "StopFailure") && !has("2.1.334", "Interrupt")); assert.equal(n("2.1.335").length, events.length); assert.equal(n("2.10.0").length, events.length); }
heard().then(() => { console.log("pet hook: ok"); process.exit(0); });
