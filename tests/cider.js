// A simulated Cider: the part of its interface Liquid Deck uses, as described on https://cider.sh/docs. node cider.js <port> [token]: prints what it was asked to do
const http = require("http"), [port, token] = process.argv.slice(2);
const art = (n) => ({ width: 3000, height: 3000, url: `https://is1-ssl.mzstatic.com/image/thumb/${n}/{w}x{h}bb.jpg` });
const songs = [{ name: "Violet Hours", artistName: "Made Up Band", albumName: "One", durationInMillis: 200000, artwork: art("one") }, { name: "Golden Afternoon", artistName: "Made Up Band", albumName: "Two", durationInMillis: 180000, artwork: art("two") },
  { name: "Elsewhere", artistName: "Stranger", artwork: { url: "http://covers.example.com/{w}x{h}.jpg" } }];
let at = 0, playing = true, volume = 0.5, asked = 0;
http.createServer((q, a) => {
  const say = (code, o) => { a.writeHead(code, { "content-type": "application/json" }); a.end(o ? JSON.stringify(o) : ""); };
  let body = ""; q.on("data", (d) => body += d).on("end", () => {
    const r = q.method + " " + q.url.replace("/api/v1/playback/", "");
    if (token && q.headers.apptoken !== token) { console.log("REFUSED " + r); return say(403, { error: "UNAUTHORIZED_APP_TOKEN" }); }
    if (r === "GET is-playing") { asked++; console.log("ASK cider"); return say(200, { status: "ok", is_playing: playing }); }
    if (r === "GET now-playing") return say(200, { status: "ok", info: { ...songs[at], currentPlaybackTime: 12.5, remainingTime: 100 } });
    if (r === "GET volume") return say(200, { status: "ok", volume });
    if (r === "POST volume") { volume = JSON.parse(body).volume; console.log("VOLUME cider " + volume); return say(200, { status: "ok" }); }
    if (r === "POST playpause") playing = !playing; else if (r === "POST next") at = (at + 1) % songs.length; else if (r === "POST previous") at = (at + songs.length - 1) % songs.length;
    else { console.log("UNKNOWN " + r); return say(404, {}); }
    console.log("DO cider " + r.slice(5)); say(200, { status: "ok" });
  });
}).listen(+port, "127.0.0.1", () => console.log("READY"));
