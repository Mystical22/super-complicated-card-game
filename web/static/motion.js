"use strict";
/* Cards in flight. Modelled on how react-poker deals: a spring carries each card
   from the deck to its place, it turns over on the way, and cards leave one
   after another. After each update we compare the table before and after, and
   fly whatever moved. */
const Motion = (() => {
  const calm = matchMedia("(prefers-reduced-motion: reduce)");
  const DURATION = 520;
  let holds = new Map();   // data-key of a card -> hidden until its flight lands
  let timers = [];

  // A spring's path from 0 to 1, sampled into keyframes. Slightly underdamped,
  // so cards settle rather than stop dead.
  const PATH = (() => {
    const stiffness = 210, damping = 24, steps = 26;
    const samples = [0];
    let x = 0, v = 0;
    const dt = 0.002, total = 0.42;
    for (let t = dt, next = total / steps; t <= total + dt; t += dt) {
      v += (stiffness * (1 - x) - damping * v) * dt;
      x += v * dt;
      if (t >= next) { samples.push(x); next += total / steps; }
    }
    samples[samples.length - 1] = 1;
    return samples;
  })();

  const rectOf = (el) => {
    if (!el) return null;
    const r = el.getBoundingClientRect();
    return r.width ? { x: r.left + r.width / 2, y: r.top + r.height / 2, w: r.width } : null;
  };
  const small = (r) => r && { ...r, w: 40 };
  const find = (sel) => document.querySelector(sel);

  function capture() {
    const opponents = {};
    for (const el of document.querySelectorAll("[data-player]")) opponents[el.dataset.player] = small(rectOf(el));
    return {
      deck: rectOf(find(".deck")), centre: rectOf(find(".centre-card")), opponents,
      hand: [...document.querySelectorAll(".hand .card")].map((el) => ({ code: el.dataset.code, rect: rectOf(el) })),
    };
  }

  function apply() {
    for (const key of holds.keys()) {
      const el = find(`[data-key="${key}"]`);
      if (el) el.style.visibility = "hidden";
    }
  }
  function release(key) {
    holds.delete(key);
    const el = find(`[data-key="${key}"]`);
    if (el) el.style.visibility = "";
  }
  // Finish everything at once, so a new update never fights an old flight.
  function settle() {
    timers.forEach(clearTimeout);
    timers = [];
    document.querySelectorAll(".flight").forEach((el) => el.remove());
    [...holds.keys()].forEach(release);
  }

  function fly({ code, from, to, delay = 0, turn = null, key, sound }) {
    if (!from || !to) return;
    const width = Math.max(from.w, to.w);
    const height = width * 1.394;
    const face = code ? cardFace(code) : h("div", { class: "card back" });
    const sides = turn && code ? [face, h("div", { class: "card back" })] : [face];
    const inner = h("div", { class: "turner" }, sides);
    const box = h("div", { class: "flight", "aria-hidden": "true", vars: { "--card-w": width + "px", "--card-h": height + "px" } }, inner);
    document.body.append(box);
    if (key) { holds.set(key, true); apply(); }
    const tilt = (from.x < to.x ? -1 : 1) * 9;
    const lift = Math.min(60, Math.hypot(to.x - from.x, to.y - from.y) * 0.12);
    const frames = PATH.map((p) => ({
      transform: `translate(${from.x + (to.x - from.x) * p - width / 2}px, ${from.y + (to.y - from.y) * p - height / 2 - Math.sin(Math.min(1, p) * Math.PI) * lift}px) rotate(${tilt * (1 - p)}deg) scale(${(from.w + (to.w - from.w) * p) / width})`,
    }));
    box.animate(frames, { duration: DURATION, delay, fill: "both" });
    if (sides.length === 2) {
      const [a, b] = turn === "up" ? [180, 0] : [0, 180];
      inner.animate([{ transform: `rotateY(${a}deg)` }, { transform: `rotateY(${b}deg)` }],
        { duration: 230, delay: delay + DURATION * 0.22, easing: "ease-in-out", fill: "both" });
    }
    if (sound === "deal") timers.push(setTimeout(() => Sound.play("deal"), delay));
    timers.push(setTimeout(() => {
      box.remove();
      if (key) release(key);
      if (sound && sound !== "deal") Sound.play(sound);
    }, delay + DURATION));
  }

  // The cards in `a` that aren't in `b`, with their positions. Matches from the
  // right, because new cards join a hand on the left.
  function minus(a, b) {
    const rest = [...b];
    const left = [];
    for (let i = a.length - 1; i >= 0; i--) {
      const at = rest.lastIndexOf(a[i]);
      if (at < 0) left.unshift({ code: a[i], index: i });
      else rest.splice(at, 1);
    }
    return left;
  }
  const showing = (g) => (g.pending && g.pending.kind !== "attack" ? g.pending.card : g.discard[0]);

  // `mine` is where a dragged card was let go, if that's how it was played.
  function run(before, after, was, you, mine) {
    const now = capture();
    const news = after.log.filter((l) => !before || l.n > before.log[0].n).map((l) => l.text).join(" ");
    const landing = /discarded (a card|down)/.test(news) ? "discard" : "play";
    const quiet = calm.matches;
    if (!before) {
      // A new game: deal around the table, one card at a time.
      if (quiet) return;
      const others = after.players.filter((p) => p.id !== you);
      const gap = 70;
      after.hand.forEach((c, i) => {
        fly({ code: c.card, from: now.deck, to: now.hand[i].rect, turn: "up", key: `card${i}`, delay: i * gap * 2, sound: "deal" });
        others.forEach((p) => fly({ from: now.deck, to: now.opponents[p.id], delay: i * gap * 2 + gap }));
      });
      return;
    }

    const hand = (g) => g.hand.map((c) => c.card);
    const lost = minus(hand(before), hand(after));
    const gained = minus(hand(after), hand(before));
    const change = new Map();
    for (const p of after.players) {
      const old = before.players.find((q) => q.id === p.id);
      if (p.id !== you && old) change.set(p.id, p.cards - old.cards);
    }
    const down = [...change].filter(([, n]) => n < 0).map(([id]) => id);
    const up = [...change].filter(([, n]) => n > 0).map(([id]) => id);
    const drew = after.deck < before.deck || after.round > before.round;
    const centre = showing(after);
    const arrived = centre && (centre !== showing(before) || after.discardCount > before.discardCount || (after.pending && !before.pending && after.pending.kind !== "attack"));
    let centreTaken = false;

    // Cards leaving your hand
    lost.forEach(({ code, index }, i) => {
      const from = mine && mine.code === code ? mine.rect : was.hand[index] && was.hand[index].rect;
      const stolen = up.length && !after.discard.includes(code) && centre !== code;
      if (stolen) return quiet ? null : fly({ code, from, to: now.opponents[up[0]], turn: "down", sound: "back" });
      const top = code === centre && !centreTaken;
      if (top) centreTaken = true;
      if (!quiet) fly({ code, from, to: now.centre, delay: i * 60, key: top ? "centre" : null });
    });

    // Someone else's card, or a judgment flip, landing in the middle
    if (arrived && !centreTaken) {
      const actor = after.pending && !before.pending && after.pending.source !== you ? after.pending.source : down[0];
      const from = actor ? was.opponents[actor] : after.deck < before.deck ? was.deck : null;
      if (quiet) { if (actor) Sound.play(landing); }
      else fly({ code: centre, from, to: now.centre, turn: "up", key: from ? "centre" : null, sound: landing });
    }
    if (quiet) return;

    // Cards arriving in your hand
    gained.forEach(({ code, index }, i) => {
      const from = showing(before) === code || before.discard.includes(code) ? was.centre : drew ? now.deck : down.length ? was.opponents[down[0]] : now.deck;
      fly({ code, from, to: now.hand[index] && now.hand[index].rect, turn: from === was.centre ? null : "up", key: `card${index}`, delay: 120 + i * 130, sound: "deal" });
    });

    // Cards arriving in other hands
    up.forEach((id, n) => {
      if (lost.length && !drew) return;
      const from = drew ? now.deck : was.opponents[down.find((d) => d !== id)];
      for (let i = 0; i < Math.min(3, change.get(id)); i++) fly({ from: small(from), to: now.opponents[id], delay: 160 + n * 70 + i * 130 });
    });
  }

  // A card springs back to the hand when it's dropped nowhere useful.
  function comeBack(ghost, to, done) {
    if (calm.matches || !to) return done();
    const at = rectOf(ghost);
    const base = ghost.style.transform;
    ghost.animate(PATH.map((p) => ({ transform: `translate(${(to.x - at.x) * p}px, ${(to.y - at.y) * p}px) ${base}` })), { duration: 340 }).onfinish = done;
  }

  function lift(el) {
    if (el && !calm.matches) el.animate([{ transform: "translateY(0)" }, { transform: "translateY(-19px)", offset: 0.6 }, { transform: "translateY(-14px)" }], { duration: 190, easing: "ease-out" });
  }

  return { capture, run, apply, settle, comeBack, lift, rectOf };
})();
