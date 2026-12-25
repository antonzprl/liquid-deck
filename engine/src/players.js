// Apple Music over AppleScript, and Cider over the HTTP interface it offers on this Mac (https://cider.sh/docs). Both without a login.
// Errors only carry a number or a short code: what these apps answer can name a song, and a refused header even repeats the token.
const { execFile } = require("child_process");
const fs = require("fs"), path = require("path"), crypto = require("crypto");
const { artFile } = require("./spotify");
const fail = (code) => Object.assign(new Error(String(code)), { code });
const text = (v) => String(v == null ? "" : v).replace(/[\u0000-\u001f]/g, " ").trim().slice(0, 200);

// ---------- Apple Music ----------
const osa = (script, ...args) => new Promise((resolve, reject) =>
  execFile("/usr/bin/osascript", ["-e", script, ...args], { timeout: 8000 }, (e, out, serr) =>
    e ? reject(fail((/\((-\d+)\)\s*$/.exec(String(serr || "")) || [])[1] || (e.killed ? "timeout" : "failed"))) : resolve(String(out).trim())));
// "is not running" asks macOS and not the app, so it never starts it
const M_READ = `if application "Music" is not running then return "off"
tell application "Music"
  set pstate to player state as text
  try
    set t to current track
    return pstate & "\\t" & (persistent ID of t) & "\\t" & (name of t) & "\\t" & (artist of t)
  on error
    return pstate
  end try
end tell`;
const M_ART = `on run argv
  if application "Music" is not running then return "off"
  tell application "Music"
    try
      set t to current track
      if (persistent ID of t) is not (item 1 of argv) then return "other"
      if (count of artworks of t) is 0 then return "none"
      set d to raw data of artwork 1 of t
    on error
      return "none"
    end try
  end tell
  set f to open for access (POSIX file (item 2 of argv)) with write permission
  try
    set eof f to 0
    write d to f
  end try
  close access f
  return "ok"
end run`;
async function musicRead() {
  const out = await osa(M_READ);
  if (out === "off") return { running: false };
  const [state, id, name, artist] = out.split("\t");
  return { running: true, playing: state === "playing", id: text(id), name: text(name), artist: text(artist) };
}
const musicCmd = (cmd) => osa(`if application "Music" is running then tell application "Music" to ${{ play: "playpause", next: "next track", prev: "previous track" }[cmd]}`);
// the cover of a song, as a file for the helper. Songs that are streamed can have none, or get it a moment later: asked a few times, then left alone
let cover = { id: "", tries: 0, file: null };
const KEEP = 40;
async function musicArt({ id }, dir) {
  if (!id) return null;
  if (cover.id !== id) cover = { id, tries: 0, file: null };
  const mine = cover;
  if (mine.file || mine.tries >= 4) return mine.file;
  mine.tries++;
  const file = path.join(dir, "music-" + crypto.createHash("sha1").update(id).digest("hex").slice(0, 16)), part = file + ".part";
  fs.mkdirSync(dir, { recursive: true });
  try {
    if (await osa(M_ART, id, part) !== "ok") return null;
    const d = fs.readFileSync(part), kind = d.length < 1000 ? "" : d.readUInt16BE(0) === 0xffd8 ? ".jpg" : d.readUInt32BE(0) === 0x89504e47 ? ".png" : "";
    if (!kind) return null;
    // covers of your own files can be huge, and the helper would unpack them whole
    await new Promise((ok) => execFile("/usr/bin/sips", ["-Z", "320", part, "--out", file + kind], { timeout: 8000 }, () => ok()));
    if (!fs.existsSync(file + kind)) fs.renameSync(part, file + kind);
    mine.file = file + kind;
    const old = fs.readdirSync(dir).filter((f) => f.startsWith("music-")).map((f) => [f, fs.statSync(path.join(dir, f)).mtimeMs]).sort((a, b) => b[1] - a[1]).slice(KEEP);
    old.forEach(([f]) => fs.unlinkSync(path.join(dir, f)));
  } catch (_) {} finally { try { fs.unlinkSync(part); } catch (_) {} }
  return mine.file;
}

// quieter while you dictate, for any app with a "sound volume"
const fadeDown = (app) => `if application "${app}" is not running then return "-1"
tell application "${app}"
  if player state is not playing then return "-1"
  set v to sound volume
  set t to round (v * 0.2)
  if t < 4 then set t to 4
  if t >= v then return "-1"
  repeat with i from 1 to 5
    set sound volume to (v - ((v - t) * i / 5)) as integer
    delay 0.05
  end repeat
  return v as text
end tell`;
const fadeUp = (app, to) => `if application "${app}" is not running then return
tell application "${app}"
  set v to sound volume
  repeat with i from 1 to 8
    set sound volume to (v + ((${to} - v) * i / 8)) as integer
    delay 0.06
  end repeat
end tell`;

// ---------- Cider ----------
const PORT = +process.env.NEO_CIDER_PORT || 10767, BASE = `http://127.0.0.1:${PORT}/api/v1/playback/`;      // only this Mac, never another address
let token = "";
/// the token somebody made in Cider's settings, from a file only this user can read
function ciderToken(file) {
  let t = "";
  try { t = String(JSON.parse(fs.readFileSync(file, "utf8")).token || "").trim(); } catch (_) {}
  token = /^[\x21-\x7e]{1,300}$/.test(t) ? t : "";
}
async function cider(route, body) {
  const post = body !== undefined;
  let r;
  try {
    r = await fetch(BASE + route, { method: post ? "POST" : "GET", redirect: "error", signal: AbortSignal.timeout(2500),
      headers: { ...(token ? { apptoken: token } : {}), ...(post && body ? { "content-type": "application/json" } : {}) }, body: post && body ? JSON.stringify(body) : undefined });
  } catch (e) { throw fail((e.cause && /^E[A-Z_]+$/.test(e.cause.code || "") && e.cause.code) || (e.name === "TimeoutError" ? "timeout" : "failed")); }
  if (r.status === 401 || r.status === 403) throw fail("token");
  if (r.status === 204 || (r.status === 404 && route === "now-playing")) return {};          // nothing is playing. Any other 404: that is no Cider we know
  if (!r.ok) throw fail(r.status);
  return await r.json().catch(() => ({})) || {};
}
async function ciderRead() {
  let on;
  try { on = await cider("is-playing"); } catch (e) { if (String(e.code).startsWith("ECONN")) return { running: false }; throw e; }
  if (typeof on.is_playing !== "boolean") throw fail("version");
  const i = (await cider("now-playing")).info || {}, name = text(i.name), artist = text(i.artistName);
  return { running: true, playing: on.is_playing === true, id: name + "\t" + artist, name, artist, art: ciderCover(i.artwork && i.artwork.url) };
}
/// covers come from Apple's servers. Anything else is not asked for: this address is only as good as whoever answered on that port
function ciderCover(url) {
  try {
    const u = new URL(String(url || "").replace("{w}", "320").replace("{h}", "320").replace("{c}", "bb").replace("{f}", "jpg"));
    return u.protocol === "https:" && !u.port && !u.username && /\.(mzstatic|apple)\.com$/.test(u.hostname) ? u.href : "";
  } catch (_) { return ""; }
}
let refused = { url: "", at: 0 };
async function ciderArt({ art }, dir) {
  if (!art || (refused.url === art && Date.now() - refused.at < 60000)) return null;
  try { return await artFile(art, dir, { redirect: "error", signal: AbortSignal.timeout(6000) }); } catch (_) { refused = { url: art, at: Date.now() }; return null; }
}
const ciderCmd = (cmd) => cider({ play: "playpause", next: "next", prev: "previous" }[cmd], null);
const ciderVolume = async () => { const v = (await cider("volume")).volume; return typeof v === "number" && v >= 0 && v <= 1 ? v : null; };
async function ciderFade(from, to) { for (let i = 1; i <= 5; i++) { await cider("volume", { volume: +(from + (to - from) * i / 5).toFixed(3) }); await new Promise((r) => setTimeout(r, 50)); } }

// down() answers how loud it was, null if there is nothing to turn down
const music = { read: musicRead, cmd: musicCmd, art: musicArt, open: ["-g", "-b", "com.apple.Music"],
  down: async () => { const v = parseInt(await osa(fadeDown("Music")), 10); return v > 0 ? v : null; }, up: (v) => osa(fadeUp("Music", v)) };
const ciderApp = { read: ciderRead, cmd: ciderCmd, art: ciderArt, open: ["-g", "-a", "Cider"],
  down: async () => { const v = await ciderVolume(); if (!(v > 0.05)) return null; try { await ciderFade(v, Math.max(0.04, v * 0.2)); } catch (_) {} return v; },          // half way down is down too: it must come back up
  up: async (v) => { try { const now = await ciderVolume(); await ciderFade(now == null ? v : now, v); } catch (_) { await cider("volume", { volume: v }); } } };
module.exports = { music, cider: ciderApp, ciderToken, ciderCover, fadeDown, fadeUp };
