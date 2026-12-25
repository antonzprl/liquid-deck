// He leaves his key: where he walks, and what he does with the buttons he meets. Only pictures: no button is ever pressed by him.
// The deck is one world. Every key is 48 wide, between two of them are 12 where nobody can see him.
//   an act is (t, me) => false when it is over. me: x, y (his 48 x 48 box in the world), pose, moves (key -> how its icon moves), under
const U = 60, GAP = U - 48, WALK = 34, RUN = 95, FPS = 15;

module.exports = ({ api, guy, canvas, wear, random = Math.random, now = Date.now, log = () => {} }) => {
  let home = "", me = null, acts = [], since = 0, shown = new Set(), stop = null, fleeing = false, ended = null, met = null, calls = 0, called = 0;
  const pick = (l) => l[Math.floor(random() * l.length)], ease = (p) => p < .5 ? 2 * p * p : 1 - 2 * (1 - p) ** 2, arc = (p) => Math.sin(p * Math.PI);
  const at = (k) => [k.c * U, k.r * U];

  // ---------- moving ----------
  /// to a place in the same row, on foot
  const walk = (x, fast) => { let x0; return (t, m) => { x0 ??= m.x; const d = x - x0, T = Math.abs(d) / (fast ? RUN : WALK); m.pose = (fast ? "run" : "stroll") + (d < 0 ? "L" : "R"); m.x = t >= T ? x : x0 + d * t / T; return t < T; }; };
  const leap = (x, y, sec = .55, high = 14, pose = "leap") => { let a; return (t, m) => { a ??= [m.x, m.y]; const p = Math.min(1, t / sec); m.pose = pose; m.x = a[0] + (x - a[0]) * ease(p); m.y = a[1] + (y - a[1]) * ease(p) - arc(p) * high; if (p >= 1) { m.x = x; m.y = y; } return p < 1; }; };
  const stay = (sec, pose, f) => (t, m) => { m.pose = typeof pose === "function" ? pose(t) : pose; if (f) f(t, m); return t < sec; };
  const once = (f) => (t, m) => { f(m); return false; };
  /// to a key: up or down first, then along the row
  function go(from, k, fast) {
    const l = [], [x, y] = at(k); let r = from.r; const X = from.c * U;
    while (r !== k.r) { r += Math.sign(k.r - r); l.push(stay(fast ? .05 : .25, "wave"), leap(X, r * U, fast ? .3 : .6, r * U < y || r > from.r ? 8 : 16)); }
    if (x !== X) l.push(walk(x, fast));
    return l;
  }

  // ---------- what he does with a button ----------
  const move = (m, k, o) => { if (k.movable) m.moves.set(k.ctx, o); }, spring = (t, a = 1) => Math.exp(-t * 5) * Math.cos(t * 16) * a;
  const scene = (id, sec) => (k) => [stay(sec, id, (t, m) => move(m, k, { a: Math.max(.12, 1 - t * 4) })), stay(.25, "wave", (t, m) => move(m, k, { a: Math.min(1, .12 + t * 4) }))];
  const top = -14, DOWN = 30;                 // standing on an icon: it sinks a little
  const onto = (k) => [leap(at(k)[0], at(k)[1] + top, .4, 12), once(() => api.press(k.ctx))];
  const off = (k) => [leap(at(k)[0], at(k)[1], .35, 8)];
  const TRICKS = {
    push: { fits: (k) => k.movable, run: (k) => { const [x] = at(k); return [walk(x - 24), stay(.4, "strollR"), (t, m) => { const p = Math.min(1, t / 1.8); m.pose = "push"; m.x = x - 24 + 26 * ease(p); move(m, k, { dx: Math.max(0, (m.x - x + 38 + 9 - 24) * 3) }); return p < 1; },
      stay(.5, "push", (t, m) => move(m, k, { dx: 75 + (Math.floor(t * 15) % 2) * 3 })), (t, m) => { const p = Math.min(1, t / .25); m.pose = "leap"; m.x = x + 2 - 20 * p; move(m, k, { dx: 75 * (1 - p) }); return p < 1; }, once(() => api.nudge(k.ctx)),
      stay(1.6, "fallen", (t, m) => move(m, k, { dx: spring(t, -14) })), stay(.4, "wave"), walk(x)]; } },
    bounce: { fits: (k) => k.kind !== "empty" && !k.tall, run: (k) => { const [x, y] = at(k), l = [leap(x, y + top, .4, 12)];
      for (const h of [12, 18, 24]) l.push(once(() => api.press(k.ctx)), (t, m) => { const p = Math.min(1, t / .55); m.pose = p < .15 ? "liftDown" : "leap"; m.x = x; m.y = y + top - arc(p) * h; move(m, k, { dy: DOWN + spring(t, 14), sx: 1 + spring(t, .12), sy: 1 - spring(t, .22) }); return p < 1; });
      return [...l, stay(.7, "wave", (t, m) => move(m, k, { dy: DOWN })), ...off(k)]; } },
    nap: { fits: (k) => k.movable, run: (k) => [...onto(k), stay(1.2, "sit", (t, m) => move(m, k, { dy: DOWN + spring(t, 8) })), stay(5, "asleep", (t, m) => move(m, k, { dy: DOWN + Math.sin(t * 2) * 1.5 })), stay(.8, "woken", (t, m) => move(m, k, { dy: DOWN })), ...off(k)] },
    sit: { fits: (k) => k.kind !== "empty" && !k.tall, run: (k) => [...onto(k), stay(3.5, "sit", (t, m) => move(m, k, { dy: DOWN + spring(t, 8) })), ...off(k)] },
    lift: { fits: (k) => k.movable, run: (k) => [stay(.4, "liftDown"), (t, m) => { const n = t / 1.1, p = Math.max(0, Math.sin(n * Math.PI * 2 - 1.57) * .5 + .5); m.pose = p > .5 ? "liftUp" : "liftDown"; move(m, k, { dy: -24 - 20 * p, sx: .8, sy: .8 }); return n < 3; }, stay(1, "wave", (t, m) => move(m, k, { dy: -spring(t, 20) }))] },
    hide: { fits: (k) => k.movable, run: (k) => { const [x, y] = at(k); return [(t, m) => { m.under = true; m.pose = t < 1 || t % 2 < .3 ? "ready_" : "peek_"; m.y = y - 6; m.x = x + (t < .4 ? 0 : Math.sin((t - .4) * 1.5) * 17); move(m, k, { sx: 1.35, sy: 1.35 }); return t < 5; }, once((m) => { m.under = false; m.y = y; }), stay(.7, "wave")]; } },
    dive: { fits: (k, all) => k.movable && all.length > 3, run: (k, all) => { const o = pick(all.filter((n) => n.ctx !== k.ctx && n.ctx !== home && !n.tall)), [x, y] = at(o); return [stay(.4, "wave"), leap(at(k)[0], at(k)[1] - 6, .35, 16), once(() => api.nudge(k.ctx)), stay(.4, "shrink"), stay(.9, "none_"), once((m) => { m.x = x; m.y = y + 6; m.on = o; api.nudge(o.ctx); }), leap(x, y, .5, 22), stay(1, "wave")]; } },
    listen: { fits: (k) => /spotify|play|music|skip|wave/.test(k.kind + k.icon), run: (k) => [stay(5.5, "tunes", (t, m) => { const b = Math.abs(Math.sin(t * 6)); move(m, k, { sx: 1 + b * .1, sy: 1 + b * .1 }); })] },
    sing: { fits: (k) => k.movable && /dictate|mic|voice/.test(k.kind + k.icon), run: (k) => { const [x] = at(k); return [walk(x - 9), stay(5, "sing", (t, m) => move(m, k, { dx: Math.min(33, t * 200), sx: .85, sy: .85 })), walk(x)]; } },
    letter: { fits: (k) => /newchat|pencil|bubble|message/.test(k.kind + k.icon), run: scene("plane", 5.5) },
    wait: { fits: (k) => /focus|timer|clock/.test(k.kind + k.icon), run: scene("waiting", 5) },
    photo: { fits: (k) => /camera|photo/.test(k.icon), run: scene("selfie", 5) },
    bask: { fits: (k) => k.movable && /lamp|light|sun/.test(k.kind + k.icon), run: (k) => [stay(5, "bask", (t, m) => move(m, k, { dy: -Math.min(34, t * 150), sx: .8, sy: .8 }))] },
    slide: { fits: (k, all) => k.kind === "volup" && all.some((n) => n.kind === "voldown" && n.c === k.c), run: (k) => { const [x, y] = at(k); return [leap(x, y - 12, .4, 6), stay(.7, "wave"), (t, m) => { const p = Math.min(1, t / 1.1); m.pose = "whee"; m.x = x; m.y = y - 12 + (U + 12) * p * p; return p < 1; }, once((m) => { m.on = { ...k, r: k.r + 1 }; }), stay(.9, "fallen")]; } },
    camp: { fits: (k) => k.kind === "empty", run: () => [stay(6.5, pick(["campfire", "fishing", "juggle", "painter", "hula", "guitar", "rope", "trampoline"]))] },
    ring: { fits: (k) => /^usage/.test(k.kind), run: (k) => { const [, y] = at(k); return [(t, m) => { m.pose = "runR"; m.y = y - 5; move(m, k, { a: .55 }); return t < 4; }, once((m) => { m.y = y; }), stay(1.3, "fallen")]; } },
  };
  /// something made for this button if there is it, but not always
  function trick(k, all) {
    const l = Object.keys(TRICKS).filter((n) => TRICKS[n].fits(k, all)), own = l.filter((n) => !["push", "bounce", "nap", "sit", "lift", "hide", "dive"].includes(n));
    return own.length && random() < .7 ? pick(own) : pick(l.length ? l : ["sit"]);
  }

  // ---------- one trip ----------
  const list = () => api.keys(), of = (l, ctx) => l.find((k) => k.ctx === ctx);
  /// long: someone let him out, so he visits more of them
  function start(ctx, over, want, long) {
    const all = list(), h = of(all, ctx), others = all.filter((k) => k.ctx !== ctx && k.kind !== "voldown"); if (me || !h || !others.length) return false;
    home = ctx; ended = over; fleeing = false; calls = called = 0; me = { x: h.c * U, y: h.r * U, pose: "wave", moves: new Map(), on: h, under: false };
    acts = [stay(1.2, "bonk", (t, m) => { m.x = h.c * U + Math.abs(Math.sin(t * 5.2)) * 5; }), once(() => api.nudge(ctx)), stay(.5, "wave", (t, m) => { m.x = h.c * U; }), leap(h.c * U, h.r * U, .45, 12)];
    const near = (k) => Math.abs(k.c - h.c) + Math.abs(k.r - h.r), left = others.slice().sort((a, b) => near(a) + random() * 2.5 - near(b) - random() * 2.5), n = Math.min(left.length, (long ? 4 : 2) + Math.floor(random() * 2));
    for (let i = 0; i < n; i++) visit(want && !i ? left.find((k) => TRICKS[want] && TRICKS[want].fits(k, all)) || left[i] : left[i], want && !i ? want : null);
    acts.push(...homeward(h));
    since = now(); stop = api.every(1000 / FPS, frame); frame(); return true;
  }
  const homeward = (h) => [(t, m) => { acts.splice(1, 0, ...go(m.on, h)); return false; }, stay(.6, "wave")];
  function visit(k, want) {
    acts.push((t, m) => { const all = list(), kk = of(all, k.ctx); if (!kk) return false; const n = want && TRICKS[want] && TRICKS[want].fits(kk, all) ? want : trick(kk, all); if (met) met(n);
      acts.splice(1, 0, ...go(m.on, kk), once((q) => { q.on = kk; }), ...TRICKS[n].run(kk, all), once((q) => { q.under = false; })); return false; });
  }
  function clear() { shown.forEach((c) => api.visit(c, null)); shown.clear(); }
  /// he is home again. quick: something else is going on, so only a little cloud stays where he was. gone: his button is no longer there, so not even that
  function finish(quick, gone) {
    if (!me) return; const m = me, over = ended; me = null; acts = []; if (stop) stop(); stop = null; clear();
    if (quick && !gone && !(m.on.ctx === home && !m.away)) { const t0 = now(), end = api.every(1000 / FPS, () => { const t = now() - t0; if (t > 420) { end(); clear(); } else draw({ ...m, pose: "poof", moves: new Map(), under: false }, t / 1000); }); }
    if (over) over();
  }
  function frame() {
    if (!me) return; const all = list(), h = of(all, home); if (!h) return finish(true);
    for (let i = 0; i < 40; i++) { if (!acts.length) return finish(false); me.moves = new Map(); if (acts[0]((now() - since) / 1000, me) !== false) break; acts.shift(); since = now(); }
    if (!me) return; draw(me, (now() - since) / 1000, all);
  }
  function draw(m, t, all = list()) {
    const seen = new Set();
    for (const k of all) {
      const ox = m.x - k.c * U, oy = m.y - k.r * U, here = Math.abs(ox) < 46 && Math.abs(oy) < 46 && m.pose !== "none_", mv = m.moves.get(k.ctx); if (!here && !mv) continue;
      let l = [];
      if (here) { const c = canvas(), id = m.pose === "ready_" ? "strollR" : m.pose === "peek_" ? "wave" : m.pose; c.translate(Math.round(ox), Math.round(oy)); guy.draw(c, id, Math.floor(t * 8), wear(), 3); if (!c.px.some((v) => v)) { if (!mv) continue; } else l = [{ t: "px", n: 48, d: Buffer.from(c.px).toString("base64"), x: 0, y: 0, w: 144, h: 144, sd: true }]; }
      seen.add(k.ctx); shown.add(k.ctx); api.visit(k.ctx, l, { move: mv, under: m.under });
    }
    shown.forEach((c) => { if (!seen.has(c)) { shown.delete(c); api.visit(c, null); } });
  }
  const on = (k) => Math.abs(me.x - k.c * U) <= 30 && Math.abs(me.y - k.r * U) <= 34;
  function flee(k, h) { fleeing = true; me.under = false; me.on = k; since = now(); acts = [leap(k.c * U, k.r * U, .4, 20), ...go(k, h, true), stay(.8, "wave")]; }
  /// the key he is at, or nearest to
  const nearest = (all) => all.reduce((a, k) => { const d = Math.hypot(me.x - k.c * U, me.y - k.r * U); return !a || d < a.d ? { k, d } : a; }, null).k;
  /// called home: he runs
  function back() { if (!me || fleeing) return; const all = list(), h = of(all, home); if (h) flee(nearest(all), h); }
  /// someone pressed a button, which does its job as always. If he is on it, he runs home as fast as he can. Any other one makes him curious:
  /// he looks up, runs over and does something there. Not with every press, or he would never get home
  function touched(ctx) {
    if (!me || fleeing || ctx === home) return; const all = list(), k = of(all, ctx), h = of(all, home); if (!k || !h) return;
    if (on(k)) return flee(k, h);
    if (calls >= 5 || now() - called < 1500) return; calls++; called = now();
    const to = k.kind === "voldown" ? all.find((n) => n.kind === "volup" && n.c === k.c) || k : k, n = nearest(all), dx = k.c * U - me.x, dy = k.r * U - me.y;
    me.under = false; me.on = n; since = now(); acts = [stay(.7, Math.abs(dx) >= Math.abs(dy) ? (dx < 0 ? "lookL" : "lookR") : dy < 0 ? "lookU" : "lookD"), leap(n.c * U, n.r * U, .25, 6), ...go(n, to, true), once((m) => { m.on = to; })];
    visit(to); acts.push(...homeward(h));
  }
  return { start, finish, touched, back, TRICKS, FPS, get out() { return !!me; }, get home() { return home; }, where: () => me && { x: me.x, y: me.y, pose: me.pose, on: me.on.ctx }, onTrick(f) { met = f; } };
};
