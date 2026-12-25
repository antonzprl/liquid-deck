// Made-up songs for the tests: plays the Spotify app and Music as osascript would find them, and the servers covers come from. Nothing real is ever asked.
// NEO_PLAYERS="spotify:play,music:pause": which are open (play, pause, closed, denied). Without it none answers. NEO_ASKED: a file that gets a line for everything asked for
const fs = require("fs"), zlib = require("zlib");
const open = Object.fromEntries((process.env.NEO_PLAYERS || "").split(",").filter(Boolean).map((p) => p.split(":")));
const note = (l) => { if (process.env.NEO_ASKED) fs.appendFileSync(process.env.NEO_ASKED, l + "\n"); };
/// a cover: two colors and a circle, as a PNG
function cover(a, b, S = 320) {
  const rows = Buffer.alloc((S * 3 + 1) * S);
  for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) {
    const k = (x + y) / (2 * S), d = Math.hypot(x - S * 0.5, y - S * 0.52) / S, on = Math.max(0, Math.min(1, (0.27 - d) * 90));
    for (let i = 0; i < 3; i++) { const v = a[i] + (b[i] - a[i]) * k; rows[y * (S * 3 + 1) + 1 + x * 3 + i] = v + (255 - v) * 0.82 * on; }
  }
  const crc = (d) => { let c = ~0; for (const v of d) { c ^= v; for (let i = 0; i < 8; i++) c = c & 1 ? (c >>> 1) ^ 0xedb88320 : c >>> 1; } return ~c >>> 0; };
  const part = (t, d) => { const o = Buffer.alloc(12 + d.length); o.writeUInt32BE(d.length); o.write(t, 4); d.copy(o, 8); o.writeUInt32BE(crc(o.subarray(4, 8 + d.length)), 8 + d.length); return o; };
  const head = Buffer.alloc(13); head.writeUInt32BE(S); head.writeUInt32BE(S, 4); head[8] = 8; head[9] = 2;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), part("IHDR", head), part("IDAT", zlib.deflateSync(rows)), part("IEND", Buffer.alloc(0))]);
}
const apps = {
  Spotify: { state: open.spotify, at: 0, vol: 60, songs: [["Green Hills", "The Examples"], ["Second Green", "The Examples"]] },
  Music: { state: open.music, at: 0, vol: 80, tries: 0, songs: [["Paper Lanterns", "Sample Quartet"], ["Streamed Song", "Nobody Special"], ["Late Cover", "Sample Quartet"]] } };
/// what osascript would say: { out } or { err }; null: not about these two
function run(args) {
  const script = args.filter((x, i) => args[i - 1] === "-e").join("\n"), m = /application "(Spotify|Music)"/.exec(script);
  if (!m) return null;
  const a = apps[m[1]], n = m[1].toLowerCase(), [name, artist] = a.songs[a.at];
  if (!a.state) return { err: "" };
  if (!/is (not )?running then/.test(script.split("\n").slice(0, 2).join(" "))) { note(`UNGUARDED ${n}`); return { err: "" }; }
  if (a.state === "closed") { note(`ASK ${n} closed`); return { out: script.startsWith("on run") || /return "off"/.test(script) ? "off" : /return "-1"/.test(script) ? "-1" : "" }; }
  if (a.state === "denied") { note(`ASK ${n} denied`); return { err: "0:10: execution error: Not authorized to send Apple events to Music. (-1743)" }; }
  if (/raw data of artwork/.test(script)) {
    const [id, file] = args.slice(-2); note(`ART ${n}`);
    if (id !== "ID" + a.at) return { out: "other" };
    if (a.at === 1 || (a.at === 2 && a.tries++ < 1)) return { out: "none" };          // streamed: no cover, or a moment later
    fs.writeFileSync(file, a.at ? cover([20, 90, 160], [10, 30, 60]) : cover([255, 120, 60], [170, 30, 90])); return { out: "ok" };
  }
  if (/repeat with/.test(script)) {
    const to = /set sound volume to \(v \+ \(\((\d+)/.exec(script), was = a.vol;
    if (!to && a.state !== "play") return { out: "-1" };
    a.vol = to ? +to[1] : Math.round(a.vol * 0.2); note(`VOLUME ${n} ${a.vol}`); return { out: String(was) };
  }
  if (/to playpause/.test(script)) { a.state = a.state === "play" ? "pause" : "play"; note(`DO ${n} playpause`); return { out: "" }; }
  if (/to next track/.test(script)) { a.at = (a.at + 1) % a.songs.length; note(`DO ${n} next`); return { out: "" }; }
  if (/to previous track/.test(script)) { a.at = (a.at + a.songs.length - 1) % a.songs.length; note(`DO ${n} previous`); return { out: "" }; }
  note(`ASK ${n}`);
  const state = a.state === "play" ? "playing" : "paused";
  return { out: n === "spotify" ? [state, name, artist, "https://i.scdn.co/image/made-up-" + a.at, "12,5", "180"].join("\t") : [state, "ID" + a.at, name, artist].join("\t") };
}
// covers from the net are made up too, and nothing else gets out of this Mac
const real = globalThis.fetch;
globalThis.fetch = async (url, how) => {
  const u = new URL(String(url));
  if (["127.0.0.1", "localhost"].includes(u.hostname)) return real(url, how);
  note(`FETCH ${u.protocol}//${u.hostname}${u.pathname}`);
  if (u.hostname === "i.scdn.co") return new Response(cover(/1$/.test(u.pathname) ? [90, 200, 60] : [60, 190, 120], [10, 70, 60]));
  if (u.hostname === "is1-ssl.mzstatic.com") return new Response(cover(/two/.test(u.pathname) ? [250, 190, 40] : [150, 90, 250], [60, 30, 120]));
  throw new TypeError("fetch failed");
};
module.exports = { run, note };
