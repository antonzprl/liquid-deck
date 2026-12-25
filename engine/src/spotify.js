// The Spotify app on this Mac, over AppleScript. Works without any login.
const { execFile } = require("child_process");
function osa(lines) {
  const args = [];
  lines.forEach((l) => args.push("-e", l));
  return new Promise((resolve, reject) =>
    execFile("/usr/bin/osascript", args, { timeout: 8000 }, (e, out, serr) =>
      e ? reject(new Error((serr || e.message).trim())) : resolve(String(out).trim())));
}

// ---------- Spotify ----------
const SP_READ = [
  'if application "Spotify" is not running then return "off"',
  'tell application "Spotify"',
  '  set pstate to player state as text',
  '  try',
  '    set t to current track',
  '    return pstate & "\\t" & (name of t) & "\\t" & (artist of t) & "\\t" & (artwork url of t) & "\\t" & (player position as text) & "\\t" & ((duration of t) / 1000 as text)',
  '  on error',
  '    return pstate',
  '  end try',
  'end tell',
];
async function spotifyRead() {
  const out = await osa(SP_READ);
  if (out === "off") return { running: false };
  const [state, name, artist, art, pos, dur] = out.split("\t");
  const num = (v) => parseFloat(String(v || "").replace(",", "."));
  return { running: true, playing: state === "playing", name, artist, art, pos: num(pos), dur: num(dur) };
}
const spotifyCmd = (cmd) => osa(['if application "Spotify" is running then tell application "Spotify" to ' + cmd]);

// album art saved as a file for the Swift renderer
const artFiles = new Map();
async function artFile(url, dir, how) {
  if (!url) return null;
  if (artFiles.has(url)) return artFiles.get(url);
  const r = await fetch(url, how);
  if (!r.ok) throw new Error("art " + r.status);
  require("fs").mkdirSync(dir, { recursive: true });
  const file = require("path").join(dir, require("crypto").createHash("sha1").update(url).digest("hex").slice(0, 16) + ".jpg");
  require("fs").writeFileSync(file, Buffer.from(await r.arrayBuffer()));
  // new covers every day: only the newest stay. The list above never knows more than 30
  try {
    const fs = require("fs"), path = require("path");
    fs.readdirSync(dir).filter((f) => /^[0-9a-f]{16}\.jpg$/.test(f)).map((f) => [f, fs.statSync(path.join(dir, f)).mtimeMs]).sort((a, b) => b[1] - a[1]).slice(100).forEach(([f]) => fs.unlinkSync(path.join(dir, f)));
  } catch (_) {}
  if (artFiles.size > 30) artFiles.clear();
  artFiles.set(url, file);
  return file;
}

module.exports = { spotifyRead, spotifyCmd, artFile };
