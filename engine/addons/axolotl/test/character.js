// A made-up character to test the Agent Pet with: every state is a square of its own color. t moves it, so pictures differ.
const chance = ["stand", "jump"], time = ["noon"], year = ["snow"], known = "asleep thinking writing reading command agents compact long tired needs finished trophy failed stopped hello empty testing poke dizzy petted noon snow stand jump lookL lookR lookU lookD loud hush dazzled stir selfie plane giggle highfive woken hides medal statue tunes focus listening python".split(" ");
module.exports = {
  IS: Object.fromEntries(known.map((k) => [k, [k, 0]])), GROUPS: { chance, time, year }, WEAR: "hat nightcap bandage duck sweatband glasses headphones chain crown halo hoodie".split(" "), last: null,
  fits: (d) => ({ exact: d.getHours() === 12 && d.getMinutes() === 0 ? "noon" : null, wear: d.getMonth() === 11 ? "hat" : d.getHours() >= 22 ? "nightcap" : null }),
  roll: (d, r) => chance[Math.floor(r() * 2)],
  draw(g, id, t, outfit, n) { module.exports.last = { id, t, outfit, n }; g.clearRect(0, 0, 48, 48); g.fillStyle = "#" + (known.indexOf(id) * 6 + 30).toString(16).padStart(2, "0") + "8060"; g.fillRect(6, 6, 36, 36); g.fillStyle = "#ffffff"; g.fillRect(8 + (t % 30), 20, 4, 4); },
};
