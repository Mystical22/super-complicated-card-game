"use strict";
/* Dragging a card from your hand: onto a player to play it on them, onto the
   middle to play it, or onto the discard pile to throw it away. Tapping still
   works; this is just quicker. */
const Drag = (() => {
  let active = null;    // the drag in progress
  let press = null;     // a pointer that is down but hasn't moved enough yet
  let swallowClick = false;

  // What each place on the table would do with this card right now.
  function zones(card) {
    const g = view.game;
    const out = new Map();
    if (!g.myMove) return out;
    if (g.phase === "round_end") {
      if (g.excess > 0) { out.set("play", ["Discard", { do: "discard", card: card.card }]); }
      return out;
    }
    if (card.solo) out.set("play", [card.card[0] === "K" && !g.pending ? "Heal 1 life" : "Play it", { do: "play", card: card.card }]);
    else if (card.targets.length === 1) out.set("play", [`Play on ${nameOf(card.targets[0])}`, { do: "play", card: card.card, target: card.targets[0] }]);
    for (const id of card.targets) out.set("p" + id, [card.card[0] === "K" ? "Double attack" : "Play here", { do: "play", card: card.card, target: id }]);
    if (!g.pending) out.set("discard", ["Discard", { do: "discard", card: card.card }]);
    return out;
  }

  function begin(e) {
    const { el, index, code } = press;
    const card = view && view.game && view.game.hand[index];
    if (!card || card.card !== code) return;
    const r = el.getBoundingClientRect();
    const ghost = h("div", { class: "ghost", vars: { "--card-w": el.offsetWidth + "px", "--card-h": el.offsetHeight + "px" } }, cardFace(code));
    document.body.append(ghost);
    active = { ghost, code, index, home: Motion.rectOf(el), dx: press.x - r.left, dy: press.y - r.top, lastX: e.clientX, tilt: 0, over: null, zones: zones(card) };
    press = null;
    selected = null;
    el.classList.add("aloft");
    el.classList.remove("picked");
    document.body.classList.add("dragging");
    for (const [name, [label]] of active.zones) {
      const zone = document.querySelector(`[data-drop="${name}"]`);
      if (zone) { zone.classList.add("zone"); zone.dataset.label = label; }
    }
    Sound.play("drag");
    move(e);
  }

  function move(e) {
    const a = active;
    a.tilt = a.tilt * 0.8 + Math.max(-14, Math.min(14, (e.clientX - a.lastX) * 1.2)) * 0.2;
    a.lastX = e.clientX;
    a.ghost.style.left = e.clientX - a.dx + "px";
    a.ghost.style.top = e.clientY - a.dy + "px";
    a.ghost.style.transform = `rotate(${a.tilt.toFixed(2)}deg) scale(1.06)`;
    const under = document.elementFromPoint(e.clientX, e.clientY);
    let zone = under && under.closest("[data-drop]");
    while (zone && !a.zones.has(zone.dataset.drop)) zone = zone.parentElement && zone.parentElement.closest("[data-drop]");
    if (zone !== a.over) {
      if (a.over) a.over.classList.remove("hot");
      if (zone) { zone.classList.add("hot"); Sound.play("over"); }
      a.over = zone;
    }
  }

  function end(cancelled) {
    const a = active;
    const zone = !cancelled && a.over && a.zones.get(a.over.dataset.drop);
    // The game may have moved on while the card was in the air.
    const still = view && view.game && view.game.hand.some((c) => c.card === a.code);
    active = null;
    document.body.classList.remove("dragging");
    document.querySelectorAll(".zone").forEach((el) => el.classList.remove("zone", "hot"));
    if (zone && still) {
      airborne = { code: a.code, rect: Motion.rectOf(a.ghost), ghost: a.ghost };
      render();
      send(zone[1]);
    } else {
      Sound.play("back");
      Motion.comeBack(a.ghost, a.home, () => { a.ghost.remove(); render(); });
    }
  }

  document.addEventListener("pointerdown", (e) => {
    swallowClick = false;
    const el = e.target.closest && e.target.closest(".hand .card");
    if (!el || e.button !== 0 || active || airborne || !e.isPrimary) return;
    press = { el, index: Number(el.dataset.key.slice(4)), code: el.dataset.code, x: e.clientX, y: e.clientY, touch: e.pointerType === "touch", id: e.pointerId };
  });
  addEventListener("pointermove", (e) => {
    if (active) { e.preventDefault(); move(e); return; }
    if (!press || e.pointerId !== press.id) return;
    const dx = e.clientX - press.x, dy = e.clientY - press.y;
    // On a phone, sideways scrolls the hand, so only an upward pull lifts a card.
    if (press.touch ? dy < -10 && -dy > Math.abs(dx) : Math.hypot(dx, dy) > 7) {
      swallowClick = true;
      begin(e);
    }
  }, { passive: false });
  addEventListener("pointerup", () => { press = null; if (active) end(false); });
  addEventListener("pointercancel", () => { press = null; if (active) end(true); });
  addEventListener("keydown", (e) => { if (e.key === "Escape" && active) end(true); });
  // The click that follows a drag isn't a tap.
  addEventListener("click", (e) => { if (swallowClick) { swallowClick = false; e.stopPropagation(); e.preventDefault(); } }, true);

  return { get active() { return !!active; } };
})();
