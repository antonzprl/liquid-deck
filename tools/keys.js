// The two secrets of a release: the certificate every download is signed with (so macOS keeps the permissions after an update)
// and the key that signs updates (so the app only installs what comes from you). Both live in the keychain, never in the project.
//   node tools/keys.js make            creates what is missing, never replaces anything
//   node tools/keys.js sign APP...     signs apps and programs with the certificate, in this order
//   node tools/keys.js update ZIP VERSION BUILD NEWS OUT.json      writes the signed note the app looks for
//   node tools/keys.js backup FOLDER   writes both into a file. Put it into a password manager, then delete it
const { execFileSync: run } = require("child_process"), crypto = require("crypto"), fs = require("fs"), os = require("os"), path = require("path");
const CHAIN = path.join(os.homedir(), "Library/Keychains/liquid-deck-release.keychain-db"), NAME = "Liquid Deck";
const sec = (...a) => run("/usr/bin/security", a, { encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] }).trim();
const get = (what) => { try { return sec("find-generic-password", "-s", "Liquid Deck release", "-a", what, "-w"); } catch { return null; } };
// through stdin, so the secret never shows up in the list of processes
const put = (what, v) => { run("/usr/bin/security", ["-i"], { input: `add-generic-password -s "Liquid Deck release" -a "${what}" -w "${v}"\n`, stdio: ["pipe", "ignore", "pipe"] }); if (get(what) !== v) throw Error("could not save " + what); };
const secret = () => { const k = get("update key"); if (!k) throw Error("No update key in this keychain: node tools/keys.js make"); return crypto.createPrivateKey({ key: Buffer.from(k, "base64"), format: "der", type: "pkcs8" }); };
const open = (k) => crypto.createPublicKey(k).export({ format: "der", type: "spki" }).subarray(-32).toString("base64");
// security -i says nothing in its exit code, so whoever calls this has to look at the result
const say = (lines) => { const r = require("child_process").spawnSync("/usr/bin/security", ["-i"], { input: lines.join("\n") + "\n", encoding: "utf8" }); return (r.stderr || "").trim(); };
const unlock = () => { const p = get("certificate"); if (!p || !fs.existsSync(CHAIN)) throw Error("No certificate for releases: node tools/keys.js make"); const e = say([`unlock-keychain -p "${p}" "${CHAIN}"`]); if (e) throw Error(e); return p; };
const leaf = () => sec("find-certificate", "-c", NAME, "-Z", CHAIN).match(/SHA-1 hash: (\w+)/)[1];

const [what, ...a] = process.argv.slice(2);
const jobs = {
  make() {
    if (!get("update key")) put("update key", crypto.generateKeyPairSync("ed25519").privateKey.export({ format: "der", type: "pkcs8" }).toString("base64"));
    if (!fs.existsSync(CHAIN)) {
      if (get("certificate")) throw Error("The password is there, but the keychain is gone: restore it from your backup");
      const t = fs.mkdtempSync(path.join(os.tmpdir(), "ld-")), f = (n) => path.join(t, n), pw = crypto.randomBytes(24).toString("hex");
      try {
        fs.chmodSync(t, 0o700);
        fs.writeFileSync(f("c"), `[req]\ndistinguished_name=d\nx509_extensions=x\nprompt=no\n[d]\nCN=${NAME}\n[x]\nbasicConstraints=critical,CA:false\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=critical,codeSigning\n`);
        fs.writeFileSync(f("p"), pw, { mode: 0o600 });
        const ssl = (...x) => run("/usr/bin/openssl", x, { stdio: "pipe" });
        ssl("req", "-x509", "-newkey", "rsa:3072", "-nodes", "-days", "10950", "-config", f("c"), "-keyout", f("k"), "-out", f("crt"));
        ssl("pkcs12", "-export", "-inkey", f("k"), "-in", f("crt"), "-out", f("cert.p12"), "-passout", "file:" + f("p"), "-name", NAME);
        put("certificate", pw);
        const told = say([`create-keychain -p "${pw}" "${CHAIN}"`, `unlock-keychain -p "${pw}" "${CHAIN}"`, `import "${f("cert.p12")}" -k "${CHAIN}" -P "${pw}" -T /usr/bin/codesign`, `set-key-partition-list -S apple-tool:,apple: -s -k "${pw}" "${CHAIN}"`]);
        try { leaf(); } catch { try { sec("delete-keychain", CHAIN); } catch {} sec("delete-generic-password", "-s", "Liquid Deck release", "-a", "certificate"); throw Error("The certificate could not be saved: " + told.replaceAll(pw, "…")); }
      } finally { fs.rmSync(t, { recursive: true, force: true }); }
    }
    unlock();
    console.log("update key (public): " + open(secret()) + "\ncertificate: " + leaf()); sec("lock-keychain", CHAIN);
  },
  sign() { unlock(); try { const h = leaf(); for (const x of a) run("/usr/bin/codesign", ["--force", "--sign", h, "--keychain", CHAIN, "--timestamp=none", x], { stdio: "pipe" }); } finally { sec("lock-keychain", CHAIN); } },
  update() {
    const [zip, version, build, news, out] = a, z = fs.readFileSync(zip), key = secret();
    const about = JSON.stringify({ version, build: Number(build), size: z.length, sha256: crypto.createHash("sha256").update(z).digest("hex"), macos: "26.0", news: fs.readFileSync(news, "utf8").trim() });
    fs.writeFileSync(out, JSON.stringify({ about, signature: crypto.sign(null, Buffer.from(about), key).toString("base64") }) + "\n");
    console.log(open(key));
  },
  backup() {
    const f = path.join(a[0], "Liquid Deck release keys.json"); if (fs.existsSync(f)) throw Error(f + " is already there");
    const p = unlock(); sec("lock-keychain", CHAIN);
    fs.writeFileSync(f, JSON.stringify({ updateKey: get("update key"), certificatePassword: p, certificateKeychain: fs.readFileSync(CHAIN).toString("base64") }, null, 1), { mode: 0o600 });
    console.log("Written: " + f + "\nWhoever has it can sign updates in your name. Put it into a password manager, then delete the file.");
  },
};
try { if (!jobs[what]) throw Error("make, sign, update or backup"); jobs[what](); } catch (e) { console.error(String(e.stderr || "").trim() || e.message); process.exit(1); }
