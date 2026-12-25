// Claude Code, only if you switch it on under Connections. Nothing here touches your Claude login:
// Claude Code itself hands its usage numbers to a status line script, and tells a hook when it is done.
// https://code.claude.com/docs/en/statusline   https://code.claude.com/docs/en/hooks
const fs = require("fs"), path = require("path");
const PORT = 47811;               // where the hook reports to, only on this Mac
const EVENTS = [["Stop", "stop"], ["Notification", "notify"]];

module.exports = (DATA, log) => {
  const DIR = path.join(DATA, "claude"), HOME = path.join(require("os").homedir(), ".claude"), FILE = path.join(HOME, "settings.json");
  const LINE = path.join(DIR, "statusline.sh"), HOOK = path.join(DIR, "hook.sh"), USAGE = path.join(DIR, "usage.json"), BEFORE = path.join(DIR, "statusline-before.json");
  const quoted = (p) => `'${p.replace(/'/g, `'\\''`)}'`;
  const installed = () => fs.existsSync(HOME);
  function read() {
    if (!fs.existsSync(FILE)) return {};
    try { const c = JSON.parse(fs.readFileSync(FILE, "utf8")); if (c && typeof c === "object" && !Array.isArray(c)) return c; } catch {}
    throw new Error("Claude Code's settings.json can't be read, so nothing was changed");
  }
  function write(c) {
    const keep = FILE + ".before-liquid-deck";
    if (fs.existsSync(FILE) && !fs.existsSync(keep)) fs.copyFileSync(FILE, keep);
    fs.writeFileSync(FILE, JSON.stringify(c, null, 2) + "\n");
  }
  function script(file, text) { fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file + ".new", text); fs.chmodSync(file + ".new", 0o755); fs.renameSync(file + ".new", file); }      // Claude Code may be running the old one
  const hasLine = (c) => !!c.statusLine && c.statusLine.command === quoted(LINE);
  const hookOf = (arg, file = HOOK) => `${quoted(file)} ${arg}`;
  const hasHook = (c, [ev, arg], file) => ((c.hooks || {})[ev] || []).some((g) => (g.hooks || []).some((h) => h.command === hookOf(arg, file)));

  function status() {
    try { const c = read(); return { found: installed(), usage: hasLine(c), messages: EVENTS.every((e) => hasHook(c, e)) }; }
    catch (e) { return { found: installed(), usage: false, messages: false, error: e.message }; }
  }
  function setUsage(on) {
    const c = read();
    if (on === hasLine(c)) return;
    if (on) {
      // a status line you already have keeps working: ours passes everything on to it
      const own = c.statusLine && typeof c.statusLine.command === "string" ? c.statusLine : null;
      script(LINE, `#!/bin/sh
# Liquid Deck: saves the usage numbers Claude Code passes to its status line. Switch it off in Liquid Deck under Connections.
input=$(cat)
dir=${quoted(DIR)}
if usage=$(printf '%s' "$input" | /usr/bin/plutil -extract rate_limits json -o - - 2>/dev/null); then
  printf '%s' "$usage" > "$dir/usage.$$" && mv -f "$dir/usage.$$" "$dir/usage.json"
fi
${own ? `printf '%s' "$input" | /bin/sh -c ${quoted(own.command)}\n` : ""}exit 0
`);
      fs.writeFileSync(BEFORE, JSON.stringify(c.statusLine || null));
      c.statusLine = { ...(own || { type: "command" }), command: quoted(LINE) };
    } else {
      let was = null; try { was = JSON.parse(fs.readFileSync(BEFORE, "utf8")); } catch {}
      if (was) c.statusLine = was; else delete c.statusLine;
    }
    write(c);
    if (!on) try { fs.unlinkSync(USAGE); } catch {}
    log("claude usage: " + (on ? "on" : "off"));
  }
  function setMessages(on) {
    const c = read();
    if (on) script(HOOK, `#!/bin/sh
# Liquid Deck: tells the Infobar that Claude Code finished or needs you. Switch it off in Liquid Deck under Connections.
input=$(cat)
msg=$(printf '%s' "$input" | /usr/bin/plutil -extract message raw -o - - 2>/dev/null | /usr/bin/tr '\\t\\n' '  ' | /usr/bin/head -c 90)
( printf 'cc\\t%s\\t%s\\t%s' "$1" "$(basename "$PWD")" "$msg" | /usr/bin/nc -u -w0 127.0.0.1 ${PORT} >/dev/null 2>&1 & )
exit 0
`);
    setHooks(c, EVENTS, HOOK, on, "messages");
  }
  function setHooks(c, events, file, on, name, more = {}) {
    c.hooks = c.hooks || {};
    let changed = false;
    for (const e of events) {
      if (hasHook(c, e, file) === on) continue;
      changed = true;
      const list = c.hooks[e[0]] || [], own = hookOf(e[1], file);
      if (on) c.hooks[e[0]] = [...list, { hooks: [{ type: "command", command: own, ...more }] }];
      else {
        const ours = (g) => (g.hooks || []).some((h) => h.command === own);          // everything else stays as it is, also an empty group
        c.hooks[e[0]] = list.map((g) => (ours(g) ? { ...g, hooks: g.hooks.filter((h) => h.command !== own) } : g)).filter((g, i) => !ours(list[i]) || g.hooks.length);
        if (!c.hooks[e[0]].length) delete c.hooks[e[0]];
      }
    }
    if (!Object.keys(c.hooks).length) delete c.hooks;
    if (changed) { write(c); log("claude " + name + ": " + (on ? "on" : "off")); }
  }
  /// for add-ons: hooks of their own, with the same care. events: [[Claude Code's name, argument]], file and text: the script it starts
  const hooked = (events, file) => { try { const c = read(); return events.every((e) => hasHook(c, e, file)); } catch { return false; } };
  function hook({ name, events, file, text, more }, on) { const c = read(); if (on) script(file, text); setHooks(c, events, file, on, name, more); }
  /// a new version of its script, without touching Claude Code's settings
  const rehook = ({ file, text }) => script(file, text);
  /// the newest numbers; a window that is over has none until Claude Code reports again
  function usage() {
    try {
      const u = JSON.parse(fs.readFileSync(USAGE, "utf8")), at = fs.statSync(USAGE).mtimeMs;
      const w = (x) => x && typeof x.used_percentage === "number" && !(x.resets_at * 1000 < Date.now()) ? { utilization: x.used_percentage, resets_at: x.resets_at ? new Date(x.resets_at * 1000).toISOString() : null } : null;
      return { at, five_hour: w(u.five_hour), seven_day: w(u.seven_day) };
    } catch { return null; }
  }

  // ---------- the optional check, for the Claude desktop app, which runs no status line ----------
  // Asks Claude Code itself for a one-word answer; it reports the limits along with it. Uses a little of the limit (about 600 tokens on Haiku).
  function programs() {
    const home = path.dirname(HOME), app = path.join(home, "Library", "Application Support", "Claude", "claude-code");
    let inApp = [];      // the copy inside the desktop app, newest version first
    try { inApp = fs.readdirSync(app).sort((a, b) => b.localeCompare(a, "en", { numeric: true })).map((v) => path.join(app, v, "claude.app", "Contents", "MacOS", "claude")); } catch {}
    return [path.join(home, ".local", "bin", "claude"), "/opt/homebrew/bin/claude", "/usr/local/bin/claude", inApp.find(runs)].filter((p) => p && runs(p));
  }
  const runs = (p) => { try { fs.accessSync(p, fs.constants.X_OK); return true; } catch { return false; } }, program = () => programs()[0];
  /// the oldest Claude Code on this Mac ("2.1.341"), null if one of them doesn't say or there is none. Read from where it lies, never started for it
  function version() {
    const home = path.dirname(HOME), nvm = path.join(home, ".nvm", "versions", "node"); let nodes = []; try { nodes = fs.readdirSync(nvm).map((n) => path.join(nvm, n, "bin")); } catch {}
    const more = [path.join(HOME, "local"), ...[".npm-global", ".bun", ".volta"].map((d) => path.join(home, d, "bin")), ...nodes].map((d) => path.join(d, "claude")).filter(runs);
    const l = [...programs(), ...more].map((p) => {
      try {
        const real = fs.realpathSync(p), m = real.match(/\/(?:claude\/versions|claude-code(?:@[^/]*)?)\/(\d+\.\d+\.\d+)(?:\/|$)/); if (m) return m[1];          // other numbers in the path belong to Node
        for (let d = path.dirname(real), i = 0; i < 3; i++, d = path.dirname(d)) for (const f of [path.join(d, "node_modules", "@anthropic-ai", "claude-code", "package.json"), path.join(d, "package.json")]) if (fs.existsSync(f)) {
          const j = JSON.parse(fs.readFileSync(f, "utf8")); return /claude-code/.test(j.name) && /^\d+\.\d+\.\d+/.test(j.version) ? j.version : null; }
      } catch {} return null;
    });
    return l.length && l.every(Boolean) ? l.sort((a, b) => a.localeCompare(b, "en", { numeric: true }))[0] : null;
  }
  function ask(done) {           // done(error text or "")
    const bin = program();
    if (!bin) return done("Claude Code was not found");
    const env = { ...process.env }; for (const k of Object.keys(env)) if (/^(ANTHROPIC|CLAUDE)/.test(k) || k === "NODE_OPTIONS") delete env[k];      // your plan, never an API key
    fs.mkdirSync(DIR, { recursive: true });
    // no tools, settings, hooks or saved chat
    const p = require("child_process").execFile(bin, ["-p", "ok", "--model", "haiku", "--system-prompt", "Reply only: ok", "--tools", "", "--strict-mcp-config", "--setting-sources", "",
      "--no-session-persistence", "--output-format", "stream-json", "--verbose"], { cwd: DIR, env, timeout: 60000, maxBuffer: 4 << 20 }, (e, out) => {
      let w = null;
      for (const l of String(out || "").split("\n")) try { const d = JSON.parse(l); if (d.type === "rate_limit_event") w = d.rate_limit_info.unifiedWindows || w; } catch {}
      if (!w) { log("claude check: no limits" + (e ? ", " + String(e.code || e.signal || "failed") : "")); return done("The last check got no numbers"); }
      const u = {}; for (const k of ["five_hour", "seven_day"]) if (w[k] && typeof w[k].utilization === "number") u[k] = { used_percentage: Math.round(w[k].utilization * 1000) / 10, resets_at: w[k].resetsAt };
      fs.writeFileSync(USAGE + ".new", JSON.stringify(u)); fs.renameSync(USAGE + ".new", USAGE);
      done("");
    });
    p.stdin.end();
  }
  /// calls back when a Claude Code session writes something. Only notices that a file changed, never reads it
  function watch(f) { try { const w = fs.watch(path.join(HOME, "projects"), { recursive: true }, f); w.on("error", () => {}); return w; } catch { return null; } }
  return { ask, watch, PORT, USAGE, status, setUsage, setMessages, hooked, hook, rehook, installed, usage, version };
};
