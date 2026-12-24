// Downloads and visitors of the project on GitHub, as GitHub itself counts them. The app has nothing to do with it.
// GitHub forgets visitors after 14 days, so every run adds the new days to a file on this Mac. Only who owns the project may read visitors.
//   node stats.js save|show OWNER/NAME     (./neo stats does both, ./neo stats daily on saves once a day)
const { execFileSync } = require("child_process"), fs = require("fs"), path = require("path"), os = require("os");
const [, , what, repo] = process.argv, FOLDER = process.env.NEO_STATS || path.join(os.homedir(), "Library/Application Support/Liquid Deck Stats"), FILE = path.join(FOLDER, "history.json");
const GH = process.env.NEO_GH || ["/opt/homebrew/bin/gh", "/usr/local/bin/gh"].find(fs.existsSync) || "gh";
const ask = p => JSON.parse(execFileSync(GH, ["api", `repos/${repo}${p}`], { encoding: "utf8", timeout: 30000, stdio: ["ignore", "pipe", "pipe"] }));
const read = () => fs.existsSync(FILE) ? JSON.parse(fs.readFileSync(FILE, "utf8")) : { files: {}, days: {}, from: {}, stars: {} };      // a broken file stops here instead of being replaced

function save() {
  const all = read(), today = new Date().toISOString().slice(0, 10);      // GitHub counts days in UTC
  const files = {};
  for (let page = 1, list; (list = ask(`/releases?per_page=100&page=${page}`)).length; page++) for (const r of list) if (!r.draft) for (const a of r.assets) files[`${r.tag_name}/${a.name}`] = a.download_count;
  all.files[today] = files;
  all.stars[today] = ask("").stargazers_count;
  for (const kind of ["views", "clones"]) for (const d of ask("/traffic/" + kind)[kind]) {
    const day = all.days[d.timestamp.slice(0, 10)] ??= {}, old = day[kind] || [0, 0];
    day[kind] = [Math.max(old[0], d.count), Math.max(old[1], d.uniques)];      // the newest day still grows
  }
  all.from[today] = ask("/traffic/popular/referrers").map(r => [r.referrer, r.uniques]);      // of the last 14 days
  fs.mkdirSync(FOLDER, { recursive: true }); fs.writeFileSync(FILE + ".new", JSON.stringify(all, null, 1)); fs.renameSync(FILE + ".new", FILE);
}

// New people take Liquid-Deck.zip (the button in the README), the updater takes the one with the version in its name.
// Before 2.28.0 there was only that one, for both.
function sort(files) {
  const n = { fresh: 0, updates: 0, mixed: 0, checks: 0 };
  for (const [k, c] of Object.entries(files)) {
    const [tag, name] = k.split("/");
    if (name === "update.json") n.checks += c;
    else if (name === "Liquid-Deck.zip") n.fresh += c;
    else if (name.endsWith(".zip")) n[`${tag}/Liquid-Deck.zip` in files ? "updates" : "mixed"] += c;
  }
  return n;
}

function show() {
  const all = read(), saved = Object.keys(all.files).sort(), last = saved.at(-1);
  if (!last) return console.log("Nothing saved yet");
  const n = sort(all.files[last]), row = (a, ...b) => console.log(String(a).padEnd(12) + b.map(x => String(x).padStart(11)).join(""));
  console.log(`Until ${last}\n\n  ${String(n.fresh).padStart(6)}  downloads of Liquid-Deck.zip: mostly new people\n  ${String(n.updates).padStart(6)}  downloads of the ZIP with a version: mostly updates\n  ${String(n.mixed).padStart(6)}  downloads before 2.28.0, new people and updates together\n  ${String(all.stars[last]).padStart(6)}  stars\n`);
  row("Day (UTC)", "Visitors", "New", "Updates", "Checks");
  const days = [...new Set([...saved, ...Object.keys(all.days)])].sort().filter(d => all.files[d] || all.days[d].views?.[0]).slice(-21);
  for (const d of days) {
    const i = saved.indexOf(d), now = i > 0 && sort(all.files[d]), old = i > 0 && sort(all.files[saved[i - 1]]);
    const more = k => now ? Math.max(0, now[k] - old[k]) : "-";
    row(d, all.days[d]?.views?.[1] ?? "-", more("fresh"), more("updates"), more("checks"));
  }
  console.log("\nNew, Updates and Checks: since the last time the numbers were saved. Checks are apps that asked for a new version,\nabout one a day for each copy that may ask. GitHub is a day or two late with visitors.");
  if (all.from[last]?.length) console.log("\nVisitors of the last 14 days came from: " + all.from[last].map(([f, c]) => `${f} ${c}`).join(", "));
}

if (!["save", "show"].includes(what) || !/^[\w.-]+\/[\w.-]+$/.test(repo || "")) { console.error("node stats.js save|show OWNER/NAME"); process.exit(1); }
try { what === "save" ? save() : show(); }
catch (e) { console.error(`${new Date().toISOString()} ${String(e.stderr || e.message).trim()}`); process.exit(1); }
