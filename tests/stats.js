// tools/stats.js with a made-up GitHub: node tests/stats.js FOLDER
const { execFileSync } = require("child_process"), fs = require("fs"), path = require("path"), D = path.join(process.argv[2], "stats");
fs.rmSync(D, { recursive: true, force: true }); fs.mkdirSync(D, { recursive: true });
const gh = path.join(D, "gh"), web = path.join(D, "web.json");
fs.writeFileSync(gh, `#!${process.execPath}\nconst w = JSON.parse(require("fs").readFileSync(${JSON.stringify(web)})), p = process.argv[3].replace("repos/some/thing", "");\nif (!(p in w)) { console.error("HTTP 404"); process.exit(1); }\nconsole.log(JSON.stringify(w[p]));\n`, { mode: 0o755 });
const run = what => execFileSync(process.execPath, [path.join(__dirname, "../tools/stats.js"), what, "some/thing"], { encoding: "utf8", stdio: "pipe", env: { ...process.env, NEO_GH: gh, NEO_STATS: D } });
const day = n => new Date(Date.now() - n * 864e5).toISOString().slice(0, 10), a = (name, download_count) => ({ name, download_count });
const put = (fresh, up, checks, views) => fs.writeFileSync(web, JSON.stringify({
  "": { stargazers_count: 5 }, "/releases?per_page=100&page=2": [], "/traffic/clones": { clones: [] }, "/traffic/popular/referrers": [{ referrer: "somewhere", uniques: 3 }],
  "/releases?per_page=100&page=1": [{ tag_name: "v3.0.0", assets: [a("Liquid-Deck.zip", fresh), a("Liquid-Deck-3.0.0.zip", up), a("update.json", checks)] }, { tag_name: "v1.0.0", assets: [a("Liquid-Deck-1.0.0.zip", 7)] }],
  "/traffic/views": { views: views.map(([n, uniques]) => ({ timestamp: day(n) + "T00:00:00Z", count: uniques * 2, uniques })) } }));
const file = path.join(D, "history.json"), bad = [], ok = (what, x) => { if (!x) bad.push(what); };
put(10, 4, 20, [[2, 6], [1, 9]]); run("save");
let h = JSON.parse(fs.readFileSync(file)); h.files[day(1)] = h.files[day(0)]; delete h.files[day(0)]; fs.writeFileSync(file, JSON.stringify(h));      // as if that was yesterday
put(13, 5, 26, [[1, 11]]); run("save"); const s = run("show");
ok("new people and updates are counted apart", /13 {2}downloads of Liquid-Deck/.test(s) && / 5 {2}downloads of the ZIP/.test(s) && / 7 {2}downloads before/.test(s));
ok("what came since yesterday", new RegExp(day(0) + " +- +3 +1 +6\\b").test(s));
ok("days GitHub has forgotten stay, newer ones grow", new RegExp(day(2) + " +6").test(s) && new RegExp(day(1) + " +11").test(s));
const before = fs.readFileSync(file, "utf8"); fs.writeFileSync(web, "{}"); let failed = false; try { run("save"); } catch { failed = true; }
ok("no answer changes nothing", failed && fs.readFileSync(file, "utf8") === before);
fs.writeFileSync(file, "broken"); put(1, 1, 1, []); failed = false; try { run("save"); } catch { failed = true; }
ok("a broken file is not replaced", failed && fs.readFileSync(file, "utf8") === "broken");
console.log(bad.length ? "stats: FAILED " + bad.join("; ") : "stats: OK"); process.exit(bad.length ? 1 : 0);
