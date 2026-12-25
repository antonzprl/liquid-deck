// Updating, played with small made-up apps: node tests/update.js seed DIR | env DIR CASE | check DIR OUT
// good: works. broken: ruins the settings and stops. forged: right signature, wrong app. bent: the ZIP was changed. stranger: signed by someone else. old: nothing new. beta: nothing new but a beta
// alone: installed without a click, but only once it is known long enough and nobody is there. alonebroken: the same, and it does not start. pulled: taken back before it was installed. told: what you read afterwards. clicked: the same after a click, written by the new version itself
const fs = require("fs"), path = require("path"), crypto = require("crypto"), { execFileSync: run } = require("child_process");
const [what, dir, x] = process.argv.slice(2), at = (...p) => path.join(dir, ...p), cases = ["good", "broken", "forged", "bent", "stranger", "old", "beta", "alone", "alonebroken", "pulled", "told", "clicked"];
const APP = "Liquid Deck.app", ID = "dev.liquiddeck.sample";
const SETTINGS = '{"power":"low","rest":15}', LAYOUT = fs.readFileSync(path.join(__dirname, "decks.json"), "utf8");
if (what === "seed") {
  fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(at("app.c"), `#include <stdio.h>
#include <stdlib.h>
static void put(const char *n, const char *t, const char *how) { char p[4096]; snprintf(p, sizeof p, "%s/%s", getenv("NEO_FAKE"), n); FILE *f = fopen(p, how); if (f) { fputs(t, f); fclose(f); } }
int main(int n, char **a) { put("started.txt", VERSION "\\n", "a"); if (n > 1) put("args.txt", a[1], "a"); if (BROKEN) { put("settings.json", "ruined", "w"); put("layout.json", "ruined", "w"); put("new.json", "{}", "w"); return 1; } put("update/ok", VERSION, "w"); return 0; }
`);
  const make = (to, version, id, broken) => {
    const c = path.join(to, APP, "Contents"); fs.mkdirSync(path.join(c, "MacOS"), { recursive: true }); fs.mkdirSync(path.join(c, "Helpers"));
    for (const f of ["MacOS/LiquidDeck", "Helpers/node"]) run("xcrun", ["clang", `-DVERSION="${version}"`, `-DBROKEN=${broken ? 1 : 0}`, at("app.c"), "-o", path.join(c, f)]);
    fs.writeFileSync(path.join(c, "Info.plist"), `<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>${id}</string><key>CFBundleExecutable</key><string>LiquidDeck</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleShortVersionString</key><string>${version}</string></dict></plist>`);
    run("codesign", ["--force", "--sign", "-", path.join(c, "Helpers/node")], { stdio: "pipe" }); run("codesign", ["--force", "--sign", "-", path.join(to, APP)], { stdio: "pipe" });
  };
  const key = crypto.generateKeyPairSync("ed25519"), other = crypto.generateKeyPairSync("ed25519");
  fs.writeFileSync(at("key"), key.publicKey.export({ format: "der", type: "spki" }).subarray(-32).toString("base64"));
  for (const c of cases) {
    const v = c === "old" ? "1.9.9" : "2.10.0"; make(at(c, "made"), v, c === "forged" ? "dev.stranger.app" : ID, c.endsWith("broken")); make(at(c, "Applications"), "2.0.0", ID, false);
    fs.mkdirSync(at(c, "web")); const zip = at(c, "web", `Liquid-Deck-${v}.zip`); run("ditto", ["-c", "-k", "--norsrc", "--noextattr", "--keepParent", at(c, "made", APP), zip]);
    const z = fs.readFileSync(zip), about = JSON.stringify({ version: v, build: 99, size: z.length, sha256: crypto.createHash("sha256").update(z).digest("hex"), macos: "26.0", news: "Screensavers have more settings.\nThe volume no longer jumps." });
    fs.writeFileSync(at(c, "web/update.json"), JSON.stringify({ about, signature: crypto.sign(null, Buffer.from(about), (c === "stranger" ? other : key).privateKey).toString("base64") }));
    if (c === "beta") {          // the newest full release is an old one, a draft and a beta without its note must be ignored
      fs.renameSync(at(c, "web/update.json"), at(c, "web/2.10.0-update.json")); fs.copyFileSync(at("old/web/update.json"), at(c, "web/update.json"));
      const e = (v, pre, draft, ...n) => ({ tag_name: "v" + v, prerelease: pre, draft, assets: n.map((name) => ({ name })) }), n = "update.json";
      fs.writeFileSync(at(c, "web/releases.json"), JSON.stringify([e("2.12.0", true, true, n), e("2.11.0", true, false, "a.zip"), e("2.9.9", true, false, n), e("2.10.0", true, false, n), e("1.9.9", false, false, n)]));
    }
    if (c === "bent") { z[z.length >> 1] ^= 1; fs.writeFileSync(zip, z); }
    const home = at("..", "update-" + c); fs.rmSync(home, { recursive: true, force: true }); fs.mkdirSync(path.join(home, "my-icons"), { recursive: true });
    fs.writeFileSync(path.join(home, "settings.json"), c === "told" ? SETTINGS.replace("}", ',"updates":true,"alone":true,"did":{"version":"2.0.0","news":"Screensavers have more settings.\\nThe volume no longer jumps."}}') : SETTINGS); fs.writeFileSync(path.join(home, "connections.json"), '{"spotifyId":"","focusMusic":true,"usage":false}');
    if (c === "clicked") { fs.mkdirSync(path.join(home, "update")); fs.writeFileSync(path.join(home, "update/waiting"), ""); }
    fs.writeFileSync(path.join(home, "layout.json"), LAYOUT); fs.writeFileSync(path.join(home, "my-icons/x.json"), "{}"); fs.writeFileSync(path.join(home, "spotify-token.json"), "made up"); fs.writeFileSync(path.join(home, "cider-token.json"), "made up");
  }
} else if (what === "check") {
  const bad = [], need = (ok, t) => ok || bad.push(t), read = (c, f) => { try { return fs.readFileSync(at("..", "update-" + c, f), "utf8"); } catch { return ""; } };
  const version = (c) => (fs.readFileSync(at(c, "Applications", APP, "Contents/Info.plist"), "utf8").match(/VersionString<\/key><string>([\d.]+)/) || [])[1];
  const out = Object.fromEntries(cases.map((c) => [c, fs.readFileSync(path.join(x, `update-${c}.txt`), "utf8")]));
  const state = (c, n) => (out[c].match(new RegExp(`^UPDATE ${n} (.*)`, "m")) || [])[1] || "";
  const json = (t) => { try { return JSON.parse(t); } catch { return {}; } };
  need(state("good", "first").startsWith("state=found offer=2.10.0 beta=false chip=true"), "good: " + state("good", "first")); need(version("good") === "2.10.0", "good: the new version is not there"); need(read("good", "started.txt") === "2.10.0\n", "good: started " + read("good", "started.txt"));
  need(!fs.existsSync(at("..", "update-good", "update")), "good: something is left over");
  need(state("broken", "first").startsWith("state=found"), "broken: not offered"); need(version("broken") === "2.0.0", "broken: the old version is not back"); need(read("broken", "backups/after 2.10.0/started.txt") === "2.10.0\n" && read("broken", "started.txt") === "2.0.0\n", "broken: started " + JSON.stringify(read("broken", "started.txt")));
  for (const c of cases) { need(json(read(c, "settings.json")).rest === 15 && json(read(c, "settings.json")).power === "low", c + ": settings lost"); need(json(read(c, "connections.json")).focusMusic === true, c + ": connections lost");
    need(JSON.stringify((json(read(c, "layout.json")).pages || []).map((p) => p.name)) === JSON.stringify(json(LAYOUT).pages.map((p) => p.name)), c + ": pages lost"); need(read(c, "my-icons/x.json") === "{}", c + ": icons lost"); need(read(c, "spotify-token.json") === "made up" && read(c, "cider-token.json") === "made up", c + ": the login was touched"); }
  const b = at("..", "update-broken", "backups"), l = fs.readdirSync(b); need(l.length === 2 && !l.some((f) => ["spotify-token.json", "cider-token.json"].some((t) => fs.existsSync(path.join(b, f, t)))), "broken: copies " + l); need(fs.existsSync(path.join(b, "after 2.10.0/new.json")), "broken: what it left is gone");
  need(/undone=2\.10\.0/.test(state("broken", "again")) && /state=quiet offer=- beta=false chip=false/.test(state("broken", "quiet")), "broken: not told, or offered again: " + state("broken", "again") + " / " + state("broken", "quiet"));
  for (const c of ["forged", "bent"]) { need(state(c, "after").startsWith("state=failed offer=2.10.0"), c + ": " + state(c, "after")); need(version(c) === "2.0.0" && !read(c, "started.txt"), c + ": it was installed"); }
  need(state("stranger", "first").startsWith("state=failed offer=-"), "stranger: " + state("stranger", "first")); need(state("old", "first").startsWith("state=latest"), "old: " + state("old", "first"));
  need(state("beta", "first").startsWith("state=latest"), "beta: offered without being asked for: " + state("beta", "first")); need(state("beta", "both").startsWith("state=found offer=2.10.0 beta=true"), "beta: " + state("beta", "both"));
  need(state("beta", "full").startsWith("state=latest offer=- beta=false"), "beta: still offered: " + state("beta", "full")); need(version("beta") === "2.10.0", "beta: not installed");
  // without a click
  need(state("alone", "fresh").startsWith("state=found offer=2.10.0") && /due=later/.test(state("alone", "fresh")), "alone: too early: " + state("alone", "fresh"));
  need(/2\.10\.0 waits until nobody is there/.test(out.alone) && state("alone", "open").startsWith("state=found") && /due=now/.test(state("alone", "open")), "alone: did not wait for the window: " + state("alone", "open"));
  need(state("alone", "here").startsWith("state=found"), "alone: installed while someone was there: " + state("alone", "here")); need(version("alone") === "2.10.0" && read("alone", "started.txt") === "2.10.0\n", "alone: not installed");
  need(read("alone", "args.txt") === "--quiet" && !read("good", "args.txt"), "alone: the new version was not told to stay quiet, or after a click it was"); need(json(read("alone", "settings.json")).did?.version === "2.10.0" && !json(read("good", "settings.json")).did, "alone: nothing to read afterwards");
  need(version("alonebroken") === "2.0.0" && read("alonebroken", "backups/after 2.10.0/started.txt") === "2.10.0\n" && read("alonebroken", "started.txt") === "2.0.0\n", "alonebroken: not undone, or tried twice");
  need(/undone=2\.10\.0.*did=2\.10\.0 undone/.test(state("alonebroken", "again")) && /state=found.*due=- /.test(state("alonebroken", "tried")), "alonebroken: " + state("alonebroken", "again") + " / " + state("alonebroken", "tried"));
  need(state("pulled", "first").startsWith("state=found") && state("pulled", "after").startsWith("state=quiet offer=-") && version("pulled") === "2.0.0" && !read("pulled", "started.txt"), "pulled: " + state("pulled", "after"));
  need(/did=2\.0\.0 dark=true/.test(state("told", "first")) && /did=- /.test(state("told", "after")) && !json(read("told", "settings.json")).did, "told: " + state("told", "first") + " / " + state("told", "after")); need(/glass room: live again/.test(out.told), "told: started with the display asleep, and the live glass did not come back");
  need(/did=2\.0\.0 dark=\w+ news=true/.test(state("clicked", "first")) && /news=false/.test(state("clicked", "after")) && /did=2\.10\.0 undone.*news=false/.test(state("alonebroken", "again")) && /did=- /.test(state("clicked", "after")) && !json(read("clicked", "settings.json")).did, "clicked: " + state("clicked", "first") + " / " + state("clicked", "after"));
  need(/ANSWER true/.test(out.old) && json(read("old", "settings.json")).updates === true, "the question whether to check was not asked or not kept");
  need(/settings.json was unreadable, kept a copy and went back to the backup/.test(fs.readFileSync(path.join(x, "update-spare.txt"), "utf8")) && json(read("old", "settings.json")).rest === 15, "a ruined settings.json did not come back");
  // everything a file of an older version says must still be there after this one has saved it. 0.54 is what 0.52 was called before 2.17
  const lost = (a, b, w) => a && typeof a === "object" ? Object.keys(a).flatMap((k) => lost(a[k], b?.[k], w + "/" + k)) : a === b || (a === 0.54 && b === 0.52) || a === null ? [] : [w];
  for (const v of ["2.7.0", "2.15.1"]) {
    const l = lost(json(fs.readFileSync(path.join(__dirname, "past", v + ".json"), "utf8")), json(read("from-" + v, "layout.json")), ""); need(!l.length, `from ${v}: lost ${l.slice(0, 5)}`);
    const c = json(read("from-" + v, "connections.json")); need(c.spotifyId === "made-up-id" && c.focusMusic === true && c.check === true, `from ${v}: connections`);
  }
  console.log("update: " + (bad.length ? "FAILED " + bad.join("; ") : "ok")); process.exit(bad.length ? 1 : 0);
}
