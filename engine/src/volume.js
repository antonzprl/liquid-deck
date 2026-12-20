// The Mac's volume
const { execFile } = require("child_process");


function osa(script) {
  return new Promise((resolve, reject) =>
    execFile("/usr/bin/osascript", ["-e", script], { timeout: 5000 }, (e, out, serr) =>
      e ? reject(new Error((serr || e.message).trim())) : resolve(String(out).trim())));
}
async function readVolume() {
  const out = await osa('set s to get volume settings\nreturn ((output volume of s) as text) & "|" & ((output muted of s) as text)');
  const [v, m] = out.split("|");
  const vol = parseInt(v, 10);
  return { vol: isFinite(vol) ? vol : null, muted: m === "true" };
}
const setVolume = (v) => osa(`set volume output volume ${Math.max(0, Math.min(100, Math.round(v)))} without output muted`);

const setMuted = (on) => osa(`set volume output muted ${on ? "true" : "false"}`);

module.exports = { readVolume, setVolume, setMuted };
