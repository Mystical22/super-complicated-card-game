"use strict";
/* Browser client. The server owns the rules and sends each player a complete
   view of the game; this file draws that view and sends commands back. */

const app = document.getElementById("app");
const flashBox = document.getElementById("flash");
const rulesDialog = document.getElementById("rules");

// On the practice page there is no server: LOCAL runs the game right here.
const LOCAL = window.LOCAL || null;

let seat = LOCAL ? null : load();          // { code, token } once we're in a room
let view = null;            // latest view from the server
let source = null;          // the live connection
let online = true;
let selected = null;        // { code, index } of the picked card
let showLog = false;
let busy = false;           // a command is on its way
let deadline = null;        // when the timer runs out, in local time
let timeLimit = 0;          // how long the timer started with, in seconds
let airborne = null;        // a card dragged out of your hand and just played
let stale = false;          // something changed while a card was being dragged
let autoPass = store("get", "autoPass") !== "off";
let autoTimer = null;
let notice = "";            // message on the home screen
let draft = { name: store("get", "name") || "", code: codeFromLink() };

// ---------- Small helpers ----------

// Storage can be blocked (private windows), so never rely on it.
function store(op, key, value) {
  try {
    if (op === "get") return localStorage.getItem(key);
    localStorage.setItem(key, value);
  } catch { /* fine without it */ }
  return null;
}
// The seat lives in sessionStorage: a refresh keeps it, and a second tab can be
// a second player.
function load() {
  try { return JSON.parse(sessionStorage.getItem("seat")); } catch { return null; }
}
function saveSeat(s) {
  seat = s;
  try {
    if (s) sessionStorage.setItem("seat", JSON.stringify(s));
    else sessionStorage.removeItem("seat");
  } catch { /* fine without it */ }
}
function codeFromLink() {
  const m = location.hash.match(/^#([A-Za-z]{4})$/);
  return m ? m[1].toUpperCase() : "";
}

function h(tag, props, ...children) {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(props || {})) {
    if (v === undefined || v === null || v === false) continue;
    if (k === "class") el.className = v;
    else if (k.startsWith("on")) el.addEventListener(k.slice(2), v);
    else if (k === "vars") for (const [n, x] of Object.entries(v)) el.style.setProperty(n, x);
    else if (k === "value") el.value = v;
    else el.setAttribute(k, v === true ? "" : v);
  }
  el.append(...children.flat(3).filter((c) => c !== null && c !== undefined && c !== false && c !== ""));
  return el;
}
const button = (label, cls, onclick, extra) =>
  h("button", { type: "button", class: "btn " + (cls || ""), onclick, "data-key": label, ...extra }, label);

let flashTimer;
function flash(text) {
  flashBox.textContent = text;
  flashBox.classList.add("on");
  clearTimeout(flashTimer);
  flashTimer = setTimeout(() => flashBox.classList.remove("on"), 3500);
}

// ---------- Talking to the server ----------

async function post(path, body) {
  if (LOCAL) return LOCAL.post(path, body);
  let res;
  try {
    res = await fetch(path, { method: "POST", body: JSON.stringify(body) });
  } catch {
    throw new Error("Can't reach the server. Check your connection and try again.");
  }
  const data = await res.json().catch(() => ({ error: "Something went wrong. Try again." }));
  if (data.error) throw new Error(data.error);
  return data;
}

async function send(cmd) {
  if (!seat || busy) { land(); return render(); }
  busy = true;
  clearTimeout(autoTimer);
  autoTimer = null;
  try {
    fresh = [];
    if (cmd.do === "play" || cmd.do === "discard") Sound.play(cmd.do);
    await post("/api/do", { ...seat, ...cmd });
    selected = null;
  } catch (e) {
    flash(e.message);
    land();
  } finally {
    busy = false;
    render();
    planAutoPass();
  }
}

function connect() {
  if (LOCAL) return LOCAL.listen(update);
  if (source) source.close();
  source = new EventSource(`/api/events?code=${encodeURIComponent(seat.code)}&token=${encodeURIComponent(seat.token)}`);
  source.onopen = () => { if (!online) { online = true; render(); } };
  source.onmessage = (e) => update(JSON.parse(e.data));
  source.addEventListener("gone", () => goHome("That game has ended or you left it."));
  source.onerror = () => {
    online = false;
    render();
    // Most drops reconnect by themselves; a closed source never does.
    if (source.readyState === EventSource.CLOSED && seat) setTimeout(() => seat && connect(), 2000);
  };
}

function goHome(message) {
  if (source) source.close();
  source = null;
  view = null;
  selected = null;
  online = true;
  notice = message || "";
  saveSeat(null);
  render();
}

async function enter(path) {
  const name = draft.name.trim();
  if (!name) { notice = "Enter your name first."; return render(); }
  store("set", "name", name);
  try {
    const s = await post(path, { name, code: draft.code.trim() });
    notice = "";
    saveSeat(s);
    if (!LOCAL) history.replaceState(null, "", "#" + s.code);
    connect();
  } catch (e) {
    notice = e.message;
    render();
  }
}

async function leave() {
  const playing = view && view.game && view.game.phase !== "finished" && me(view.game) && me(view.game).lives > 0;
  if (playing && !leave.sure) {
    leave.sure = true;
    flash("Leaving forfeits the game. Press Leave again to confirm.");
    setTimeout(() => { leave.sure = false; }, 3500);
    return;
  }
  leave.sure = false;
  const s = seat;
  if (!LOCAL) history.replaceState(null, "", location.pathname);
  draft.code = "";
  goHome();
  if (s) post("/api/do", { ...s, do: "leave" }).catch(() => {});
}

// ---------- Reacting to a new view ----------

const me = (g) => g.players.find((p) => p.id === view.you);
const nameOf = (id) => {
  if (id === view.you) return "you";
  const p = (view.game ? view.game.players : view.members).find((x) => x.id === id);
  return p ? p.name : "someone";
};
const Name = (id) => { const n = nameOf(id); return n === "you" ? "You" : n; };

// Put down a dragged card: it was accepted, refused, or took too long.
function land() {
  if (airborne) airborne.ghost.remove();
  airborne = null;
}

let fresh = [];             // codes of cards that just arrived in your hand
let hurt = new Map();       // player id -> "hurt" | "healed" for one render
function update(next) {
  let before = view && view.game;
  const was = Motion.capture();
  const dropped = airborne;
  Motion.settle();
  land();
  view = next;
  online = true;
  const g = view.game;
  hurt = new Map();
  let flipped = false;
  // "Play again" can go straight from one game to the next.
  if (g && before && (before.phase === "finished" && g.phase !== "finished")) before = null;
  if (g) {
    timeLimit = g.timeLimit;
    deadline = g.secondsLeft === null ? null : Date.now() + g.secondsLeft * 1000;
    if (before) {
      // Matching from the right, since new cards are added on the left.
      const old = before.hand.map((c) => c.card);
      const gained = g.hand.map((c) => c.card).reverse().filter((c) => {
        const at = old.indexOf(c);
        if (at < 0) return true;
        old.splice(at, 1);
        return false;
      });
      if (gained.length) fresh = gained;
      fresh = fresh.filter((c) => g.hand.some((x) => x.card === c));
      if (g.log[0] && gained.length === 1 && g.log[0].n > before.log[0].n && g.log[0].text === `${me(g).name} reversed the action and took the card!`) {
        flash(`Cancelled! You took ${CARDS(gained[0]).name} (${rankOf(gained[0])}${suitOf(gained[0])}).`);
      }
      for (const p of g.players) {
        const old = before.players.find((x) => x.id === p.id);
        if (old && p.lives < old.lives) hurt.set(p.id, "hurt");
        if (old && p.lives > old.lives) hurt.set(p.id, "healed");
      }
      const seen = before.log.length ? before.log[0].n : 0;
      if (g.judgment && g.log.length && g.log[0].n > seen) {
        showJudgment(g.judgment);
        flipped = true;
      }
    }
    // Keep the picked card only while it's still in the same place.
    if (selected && (!g.hand[selected.index] || g.hand[selected.index].card !== selected.code)) selected = null;
    if (!before) fresh = [];
  } else {
    selected = null;
    showLog = false;
  }
  render();
  // Reloading the page shouldn't deal the cards again, only a new game should.
  if (g && !stale && (before || (g.round === 1 && g.log.length === 1))) Motion.run(before, g, was, view.you, dropped);
  // A coin or a flipped card has to land before anyone hears what it did.
  const outcome = [...hurt.values()].includes("hurt") ? "hit" : hurt.size ? "heal" : null;
  if (outcome) setTimeout(() => Sound.play(outcome), flipped ? 1500 : 0);
  hurt = new Map();
  planAutoPass();
}

// With nothing to answer a Say No window, pass after a short random pause so
// the pause itself doesn't give much away.
function planAutoPass() {
  clearTimeout(autoTimer);
  autoTimer = null;
  const g = view && view.game;
  if (!autoPass || !g || !g.myMove || !g.pending || g.pending.kind !== "sayno") return;
  if (g.hand.some((c) => c.solo)) return;
  autoTimer = setTimeout(() => send({ do: "pass" }), 700 + Math.random() * 1300);
}

const OUTCOMES = {
  "Silencer": ["Heads: silenced!", "Tails: no effect."],
  "Double Agent": ["Heads: hand revealed!", "Tails: no effect."],
  "50/50": ["Heads: attack blocked!", "Tails: the attack lands."],
  "Summon Lightning": ["An Attack: it strikes!", "Not an Attack: it moves on."],
};

// Silencer, Double Agent and 50/50 toss a coin. Lightning turns over a card.
function showJudgment(j) {
  const old = document.querySelector(".judgment");
  if (old) old.remove();
  const box = h("div", { class: "judgment", role: "status" },
    h("p", { class: "judge-title" }, j.reason),
    j.card
      ? h("div", { class: "flipper" }, cardFace(j.card), h("div", { class: "card back" }))
      : h("div", { class: "toss" }, h("div", { class: "coin " + (j.passed ? "heads" : "tails") }, art("coin-heads"), art("coin-tails"))),
    h("p", { class: "judge-result" }, (OUTCOMES[j.reason] || ["It works!", "No effect."])[j.passed ? 0 : 1]));
  document.body.append(box);
  if (!j.card) Sound.play("toss");
  setTimeout(() => box.remove(), 2600);
}

// ---------- Cards ----------

const art = (code, cls) => h("img", { class: "art " + (cls || ""), src: (window.ART && ART[code]) || `art/${code}.svg`, alt: "", draggable: "false" });
const dots = (code) => h("span", { class: "dots", "aria-hidden": "true" },
  h("i", { class: isBasic(code) ? "green" : "yellow" }), h("i", { class: isPink(code) ? "pink" : "blue" }));

function cardFace(code, opts = {}) {
  const info = CARDS(code);
  const title = titleOf(code);
  return h(opts.onclick ? "button" : "div", {
    type: opts.onclick ? "button" : null,
    class: `card ${isPink(code) ? "pinkish" : "bluish"} ${opts.cls || ""}`,
    onclick: opts.onclick,
    "data-key": opts.key,
    "aria-pressed": opts.onclick ? String(!!opts.pressed) : null,
    "data-code": code,
    "aria-label": `${info.name}, ${rankOf(code)} ${suitOf(code)}. ${info.full}`,
  },
  h("span", { class: "paper" },
    h("span", { class: "title " + (title.length > 12 ? "long" : title.length > 8 ? "mid" : "") }, h("span", {}, title), dots(code)),
    h("span", { class: "panel-art" }, art(code),
      h("span", { class: "corner" }, isJoker(code) ? null : h("b", {}, rankOf(code)), suitIcon(code))),
    h("span", { class: "card-text" }, h("span", {}, info.short))));
}

function lives(p) {
  const row = h("span", { class: "lives", role: "img", "aria-label": `${p.lives} of ${p.max} lives` });
  for (let i = 0; i < p.max; i++) row.append(h("img", { src: i < p.lives ? "heart.png" : "emptyheart.png", alt: "", width: 20, height: 20 }));
  return row;
}

function badges(p) {
  const out = p.equips.map((e) => h("span", { class: "badge equip", title: CARDS(e).full }, art(e), CARDS(e).name));
  if (p.silenced) out.push(h("span", { class: "badge bad", title: "Can't play cards for the rest of this round" }, "Silenced"));
  if (p.lock) out.push(h("span", { class: "badge lock", title: "They gain and lose lives together" }, `Locked with ${nameOf(p.lock)}`));
  return out.length ? h("span", { class: "badges" }, out) : null;
}

// ---------- Screens ----------

function render() {
  // Redrawing would pull the table out from under a dragged card.
  if (Drag.active) { stale = true; return; }
  stale = false;
  const active = document.activeElement;
  const key = active && active.dataset ? active.dataset.key : null;
  const caret = active && active.tagName === "INPUT" ? active.selectionStart : null;
  const scroll = document.querySelector(".hand") ? document.querySelector(".hand").scrollLeft : 0;

  const screen = !seat ? home() : !view ? loading() : view.game ? table() : lobby();
  app.replaceChildren(screen);
  document.title = view && view.game && view.game.myMove
    ? "Your move: Super Complicated Card Game" : "Super Complicated Card Game";

  const hand = document.querySelector(".hand");
  if (hand) hand.scrollLeft = scroll;
  if (key) {
    const again = [...app.querySelectorAll("[data-key]")].find((e) => e.dataset.key === key);
    if (again) {
      again.focus({ preventScroll: true });
      if (caret !== null && again.setSelectionRange) again.setSelectionRange(caret, caret);
    }
  }
  Motion.apply();
  tickClock();
}

const loading = () => h("main", { class: "home" }, h("img", { class: "logo", src: "sccg.png", alt: "SCCG" }),
  h("p", {}, online ? "Taking your seat..." : "Can't reach the table. Trying again..."),
  button("Leave", "quiet", leave));

function home() {
  if (LOCAL) return practiceHome();
  const invited = codeFromLink() && draft.code === codeFromLink();
  const joinIt = (e) => { e.preventDefault(); enter("/api/join"); };
  const nameField = h("label", { class: "field" }, "Your name",
    h("input", { type: "text", maxlength: 16, autocomplete: "nickname", value: draft.name, "data-key": "name",
      oninput: (e) => { draft.name = e.target.value; } }));
  const codeField = h("label", { class: "field code" }, "Room code",
    h("input", { type: "text", maxlength: 4, autocomplete: "off", autocapitalize: "characters", spellcheck: "false", value: draft.code, "data-key": "code",
      oninput: (e) => { draft.code = e.target.value; } }));
  return h("main", { class: "home" },
    h("img", { class: "logo", src: "sccg.png", alt: "SCCG" }),
    h("div", { class: "fan", "aria-hidden": "true" }, ["QH", "2D", "AD"].map((c) => cardFace(c))),
    h("h1", {}, "Super Complicated Card Game"),
    h("p", { class: "tagline" }, "Every card does something different. Outlast everyone else. 2 to 6 players."),
    h("form", { class: "panel", onsubmit: joinIt },
      nameField,
      invited
        ? h("button", { class: "btn main", type: "submit" }, `Join room ${draft.code}`)
        : [button("Create a room", "main", () => enter("/api/create")),
           h("div", { class: "or" }, "or join a friend"),
           h("div", { class: "join" }, codeField, h("button", { class: "btn", type: "submit" }, "Join"))],
      notice && h("p", { class: "notice", role: "alert" }, notice)),
    invited && button("Create your own room instead", "quiet", () => {
      history.replaceState(null, "", location.pathname); draft.code = ""; render();
    }),
    button("How to play", "quiet", openRules));
}

function practiceHome() {
  const bots = Number(draft.bots || 2);
  return h("main", { class: "home" },
    h("img", { class: "logo", src: "sccg.png", alt: "SCCG" }),
    h("div", { class: "fan", "aria-hidden": "true" }, ["QH", "2D", "AD"].map((c) => cardFace(c))),
    h("h1", {}, "Super Complicated Card Game"),
    h("p", { class: "tagline" }, "Practice table. Every card does something different. Outlast the bots."),
    h("form", { class: "panel", onsubmit: (e) => { e.preventDefault(); if (!draft.name.trim()) draft.name = "Player"; enter("/api/create"); } },
      h("label", { class: "field" }, "Your name",
        h("input", { type: "text", id: "name", maxlength: 16, autocomplete: "nickname", value: draft.name, "data-key": "name", oninput: (e) => { draft.name = e.target.value; } })),
      h("fieldset", { class: "pick" }, h("legend", {}, "Opponents"),
        [1, 2, 3, 4, 5].map((n) => button(String(n), n === bots ? "main" : "", () => { draft.bots = n; LOCAL.bots = n; render(); }, { "aria-pressed": String(n === bots) }))),
      h("label", { class: "check" }, h("input", { type: "checkbox", id: "timed", checked: LOCAL.timer, "data-key": "timed", onchange: (e) => { LOCAL.timer = e.target.checked; } }), "Turn timer (75 seconds a turn, 30 to respond)"),
      h("button", { class: "btn main", type: "submit" }, "Deal me in"),
      notice && h("p", { class: "notice", role: "alert" }, notice)),
    button("How to play", "quiet", openRules));
}

async function copyLink() {
  const link = `${location.origin}/#${view.code}`;
  try { await navigator.clipboard.writeText(link); flash("Invite link copied."); }
  catch { flash(link); }
}

function lobby() {
  const isHost = view.host === view.you;
  const seats = [];
  for (let i = 0; i < view.maxPlayers; i++) {
    const m = view.members[i];
    seats.push(h("li", { class: m ? (m.connected ? "" : "away") : "empty" },
      m ? [m.name, m.id === view.you && h("small", {}, "you"), m.id === view.host && h("small", {}, "host"), !m.connected && h("small", {}, "away")]
        : "Open seat"));
  }
  const enough = view.members.length >= 2;
  return h("main", { class: "home" },
    h("img", { class: "logo small", src: "sccg.png", alt: "SCCG" }),
    h("div", { class: "panel" },
      h("p", { class: "label" }, "Room code"),
      h("p", { class: "bigcode" }, view.code),
      button("Copy invite link", "", copyLink),
      h("ul", { class: "seats" }, seats),
      h("label", { class: "check" },
        h("input", { type: "checkbox", checked: view.timer, disabled: !isHost, onchange: () => send({ do: "timer" }), "data-key": "timer" }),
        "Turn timer (75 seconds a turn, 30 to respond)"),
      isHost
        ? button(enough ? "Start the game" : "Waiting for one more player", "main", () => send({ do: "start" }), { disabled: !enough })
        : h("p", { class: "wait" }, `Waiting for ${nameOf(view.host)} to start the game.`)),
    h("div", { class: "row" }, button("How to play", "quiet", openRules), button("Leave", "quiet", leave)),
    !online && offline());
}

const offline = () => h("div", { class: "offline", role: "alert" }, "Connection lost. Reconnecting...");

// ---------- The table ----------

function table() {
  const g = view.game;
  const mine = me(g);
  // Seat opponents clockwise from you.
  const at = g.players.findIndex((p) => p.id === view.you);
  const others = [...g.players.slice(at + 1), ...g.players.slice(0, Math.max(at, 0))];
  const pick = selected ? g.hand[selected.index] : null;
  const targets = pick ? pick.targets : [];

  return h("main", { class: "table" + (hurt.get(view.you) === "hurt" ? " struck" : "") },
    h("header", { class: "bar" },
      h("img", { src: "sccg.png", alt: "SCCG", class: "mark" }),
      h("span", { class: "round" }, `Round ${g.round}`),
      h("span", { class: "spacer" }),
      h("button", { type: "button", class: "btn quiet icon", "data-key": "sound", "aria-pressed": String(Sound.on), "aria-label": "Sound", title: Sound.on ? "Sound is on" : "Sound is off", onclick: () => { Sound.toggle(); render(); } }, speaker(Sound.on)),
      button("Log", "quiet logbtn", () => { showLog = !showLog; render(); }, { "aria-expanded": String(showLog) }),
      button("Rules", "quiet", openRules),
      button("Leave", "quiet", leave),
      deadline !== null && g.phase !== "finished" && h("div", { class: "timer" + (g.myMove ? " yours" : ""), id: "timer", role: "progressbar", "aria-label": "Time left", "aria-valuemin": 0, "aria-valuemax": timeLimit }, h("i"))),
    h("section", { class: "arena seats-" + others.length, "aria-label": "Table", "data-drop": "play" },
      h("div", { class: "ring" },
        h("div", { class: "tabletop" }),
        centre(g),
        // In turn order, clockwise from your left.
        others.map((p, i) => h("div", { class: "seat seat-" + (i + 1) }, opponent(g, p, targets, pick)))),
      h("p", { class: "headline" + (!g.pending && g.turn === view.you ? " plain" : "") }, headline(g))),
    h("section", { class: "mine", "aria-label": "You" },
      actionPanel(g, mine, pick),
      h("div", { class: "me " + (hurt.get(view.you) || "") + (g.turn === view.you ? " turn" : "") },
        avatar(mine), h("strong", {}, mine.name), lives(mine), badges(mine),
        h("label", { class: "check auto", title: "Passes for you when you hold no card that could answer" },
          h("input", { type: "checkbox", checked: autoPass, "data-key": "auto", onchange: (e) => {
            autoPass = e.target.checked; store("set", "autoPass", autoPass ? "on" : "off"); planAutoPass();
          } }), h("span", { class: "wide" }, "Skip windows I can't answer"), h("span", { class: "narrow" }, "Auto-skip"))),
      handRow(g, mine)),
    h("aside", { class: "log" + (showLog ? " open" : ""), "aria-label": "Game log" },
      h("h2", {}, "Game log"),
      h("ol", {}, g.log.map((l) => h("li", { class: /^Round \d+\./.test(l.text) ? "round-line" : "" }, l.text)))),
    g.phase === "finished" && gameOver(g),
    !online && offline());
}

// Everyone gets a face from the cards: drawing, centre of the face, and zoom.
const FACES = {
  "6H": [0.5, 0.42, 1.9], "2D": [0.37, 0.36, 2.1], QH: [0.5, 0.34, 1.75], "7H": [0.31, 0.44, 2.1], JD: [0.5, 0.35, 1.8],
  "8H": [0.53, 0.42, 1.4], KS: [0.5, 0.7, 2.3], AD: [0.5, 0.36, 1.7], "10D": [0.5, 0.48, 1.6], QC: [0.5, 0.42, 1.55], "7D": [0.5, 0.42, 1.6], "10H": [0.5, 0.52, 1.75],
};
const BY_NAME = { Croissant: "6H", "Sir Neigh": "2D", Bandit: "QH", Mochi: "7H", Biscuit: "JD", Beans: "8H", Henry: "KS" };
const FOR_PEOPLE = ["AD", "10D", "QC", "7D", "10H", "QH", "7H", "JD", "2D", "6H"];
function faceOf(p) {
  if (LOCAL && BY_NAME[p.name] && p.id !== view.you) return BY_NAME[p.name];
  return FOR_PEOPLE[(p.id - 1) % FOR_PEOPLE.length];
}
function avatar(p, extra) {
  const code = faceOf(p);
  const [x, y, zoom] = FACES[code];
  const face = art(code);
  face.style.width = zoom * 100 + "%";
  face.style.left = 50 - x * zoom * 100 + "%";
  face.style.top = 50 - y * zoom * 90 + "%";
  return h("span", { class: "avatar", "data-player": p.id === view.you ? null : p.id }, extra, h("span", { class: "face" }, face));
}

// The backs of a player's cards, fanned out behind them.
function heldCards(n) {
  const shown = Math.min(n, 9);
  return h("span", { class: "held", "aria-hidden": "true" },
    Array.from({ length: shown }, (_, i) => h("i", { vars: { "--turn": (i - (shown - 1) / 2) * Math.min(15, 90 / shown) + "deg" } })));
}

const unfolded = new Map(); // revealed hands you've opened or closed yourself
function opponent(g, p, targets, pick) {
  const can = targets.includes(p.id);
  const dead = p.lives <= 0;
  const acting = g.waiting.includes(p.id);
  const cls = ["opponent", hurt.get(p.id), dead && "dead", g.turn === p.id && "turn", acting && "acting", can && "target"].filter(Boolean).join(" ");
  const status = dead ? "out" : !p.connected ? "away" : g.phase === "round_end" && p.ready ? "ready" : acting ? (g.turn === p.id && !g.pending ? "their turn" : "deciding") : "";
  const body = [
    avatar(p, dead ? null : heldCards(p.cards)),
    !dead && h("span", { class: "tally", title: `${p.cards} card${p.cards === 1 ? "" : "s"} in hand`, "aria-label": `${p.cards} cards` }, String(p.cards)),
    h("span", { class: "plate" }, h("strong", {}, p.name), dead ? null : lives(p), h("small", {}, can ? "tap to choose" : status)),
    badges(p),
  ];
  const box = can
    ? h("button", { type: "button", class: cls, "data-drop": "p" + p.id, "data-key": "opp" + p.id, "aria-label": `Play ${CARDS(pick.card).name} on ${p.name}`, onclick: () => play(pick, p.id) }, body)
    : h("div", { class: cls, "data-drop": "p" + p.id }, body);
  if (!p.revealed) return box;
  return [box, h("details", { class: "revealed", open: unfolded.has(p.id) ? unfolded.get(p.id) : innerWidth > 700 },
    h("summary", { onclick: (e) => unfolded.set(p.id, !e.currentTarget.parentElement.open) }, `${p.name}'s hand`),
    p.revealed.length ? h("ul", {}, p.revealed.map((c) => h("li", {}, art(c), `${rankOf(c)}${suitOf(c)} ${CARDS(c).name}`))) : "No cards")];
}

function centre(g) {
  const p = g.pending;
  const piles = h("div", { class: "piles" },
    h("div", { class: "pile" }, h("div", { class: "card back deck" }), h("span", {}, `${g.deck} in deck`)),
    h("div", { class: "pile", "data-drop": "discard" },
      // The card underneath shows while the top one is still flying in.
      h("div", { class: "heap" },
        g.discard.length > 1 ? cardFace(g.discard[1]) : h("div", { class: "card none" }),
        g.discard.length ? cardFace(g.discard[0], { cls: "centre-card", key: "centre" }) : h("div", { class: "centre-card slot" })),
      h("span", {}, `${g.discardCount} discarded`)));
  if (!p || p.kind === "attack") return piles;
  return h("div", { class: "piles" }, h("div", { class: "pile" }, cardFace(p.card, { cls: "spot centre-card", key: "centre" }), h("span", {}, `${Name(p.source)} played this`)));
}

// One sentence on what is happening right now.
function headline(g) {
  const p = g.pending;
  const list = (ids) => ids.map(nameOf).join(", ");
  if (g.phase === "round_end") return "The round is over. Discard down to your lives, then ready up.";
  if (g.phase === "finished") return "";
  if (!p) return g.turn === view.you ? "It's your turn." : `It's ${nameOf(g.turn)}'s turn.`;
  if (p.kind === "attack") {
    const how = p.unblockable ? "It can't be blocked." : p.counter === "attack" ? "Only an Attack card stops it." : "A Block stops it.";
    const who = p.source === p.target ? `Chaos hits ${nameOf(p.target)} too` : `${Name(p.source)} ${p.source === view.you ? "are" : "is"} attacking ${nameOf(p.target)}`;
    return `${who} for ${p.damage}. ${how}`;
  }
  if (p.kind === "gamble") return "Dead Man's Gamble: does anyone hold the matching card?";
  const onto = p.target ? ` on ${nameOf(p.target)}` : "";
  const joined = p.joined && p.joined.length ? ` ${list(p.joined)} joined.` : "";
  return `${Name(p.source)} played ${CARDS(p.card).name}${onto}.${joined} Waiting for ${list(g.waiting)}.`;
}

function play(pick, target) {
  send({ do: "play", card: pick.card, ...(target ? { target } : {}) });
}

// What you can do right now, with the picked card or without.
function actionPanel(g, mine, pick) {
  const box = (cls, ...kids) => h("div", { class: "actions " + cls }, kids);
  if (mine.lives <= 0 && LOCAL && g.phase !== "finished") {
    return box("", h("p", {}, "You're out. Watch the bots finish, or start over."), h("div", { class: "row" }, button("Deal again", "main", () => send({ do: "again" }))));
  }
  if (mine.lives <= 0) return box("", h("p", {}, "You're out. You can keep watching."));
  if (g.phase === "finished") return null;

  if (g.phase === "round_end") {
    if (!g.myMove) return box("", h("p", {}, "Ready. Waiting for the others."));
    if (g.excess > 0) {
      return box("urgent",
        h("p", {}, h("b", {}, `Discard ${g.excess} more card${g.excess === 1 ? "" : "s"}. `), `You can keep ${mine.lives}, one per life.`),
        h("div", { class: "row" }, pick ? button(`Discard ${CARDS(pick.card).name}`, "main", () => send({ do: "discard", card: pick.card })) : h("span", { class: "hint" }, "Pick a card below.")));
    }
    return box("urgent", h("p", {}, "You're within your hand limit."), h("div", { class: "row" }, button(`Ready for round ${g.round + 1}`, "main", () => send({ do: "ready" }))));
  }

  const row = [];
  if (pick) {
    const info = CARDS(pick.card);
    if (g.myMove) {
      const isKing = pick.card[0] === "K" && !g.pending;
      const deadly = pick.card === "10D" && !g.pending && mine.lives <= 3;
      if (pick.solo) row.push(button(isKing ? "Heal 1 life" : playLabel(g, pick, info) + (deadly ? " (knocks you out)" : ""), "main", () => play(pick)));
      for (const t of pick.targets) row.push(button(`${isKing ? "Double attack" : info.name === "Attack" ? "Attack" : "Play on"} ${nameOf(t)}`, "main", () => play(pick, t)));
      if (!g.pending) row.push(button("Discard it", "", () => send({ do: "discard", card: pick.card })));
    }
    row.push(button("Put back", "quiet", () => { selected = null; render(); }));
    return box("picking" + (g.myMove ? " urgent" : ""), art(pick.card),
      h("p", {}, h("b", {}, info.name + ". "), info.full, g.myMove && pick.why && h("em", {}, " " + pick.why)),
      h("div", { class: "row" }, row));
  }

  if (!g.myMove) return box("", h("p", { class: "hint" }, "Tap a card to read what it does."));
  const p = g.pending;
  if (!p) {
    return box("urgent", h("p", {}, h("b", {}, "Your turn. "), mine.silenced ? "You're silenced, so you can only discard or pass." : "Tap a card or drag it to the table, or pass."),
      h("div", { class: "row" }, button("Pass", "main", () => send({ do: "pass" }))));
  }
  const pass = (label) => h("div", { class: "row" }, button(label, "main", () => send({ do: "pass" })));
  const answers = g.hand.filter((c) => c.solo).length;
  if (p.kind === "attack") {
    const luck = mine.equips.includes("AC") ? "Flip the coin" : `Take ${p.damage} damage`;
    return box("danger", h("p", {}, h("b", {}, p.source === view.you ? "Your Chaos hits you too. " : "You're under attack! "),
      answers ? "Answer with a highlighted card, or take the hit." : "You have nothing that can stop this."), pass(luck));
  }
  if (p.kind === "gamble") return box("urgent", h("p", {}, h("b", {}, "You hold the matching card. "), `Play it and ${nameOf(p.source)} loses 1 life. Pass and they gain 1.`), pass("Keep it hidden"));
  if (p.joined) return box("urgent", h("p", {}, h("b", {}, "Join the Diplomacy? "), "Play any card to join: gain 1 life and swap cards. Say No and Reversify do their usual job instead."), pass("Stay out"));
  return box("urgent", h("p", {}, h("b", {}, "Respond? "), answers ? "Play a highlighted card, or let it happen." : "You have no card that can answer this."), pass("Let it happen"));
}

function playLabel(g, pick, info) {
  if (g.pending && g.pending.joined && !["2D", "3D"].includes(pick.card)) return `Join with ${info.name}`;
  if (g.pending && g.pending.kind === "attack" && pick.card === "9D") return "Lose 1 life, take the card" + (me(g).lives <= 1 ? " (knocks you out)" : "");
  if (g.pending && g.pending.kind === "attack") return `Stop it with ${info.name}`;
  return `Play ${info.name}`;
}

function handRow(g, mine) {
  if (mine.lives <= 0) return null;
  const n = g.hand.length;
  const choosing = g.myMove;
  const discarding = g.phase === "round_end" && g.excess > 0;
  const gone = airborne ? g.hand.findIndex((c) => c.card === airborne.code) : -1;
  const unmarked = [...fresh];
  const isNew = (code) => { const i = unmarked.indexOf(code); if (i >= 0) unmarked.splice(i, 1); return i >= 0; };
  return h("div", { class: "hand", vars: { "--n": n }, role: "group", "aria-label": "Your hand" },
    n ? g.hand.map((c, index) => {
      const usable = choosing && (discarding || c.solo || c.targets.length > 0);
      const on = selected && selected.index === index;
      return cardFace(c.card, {
        key: `card${index}`, pressed: on,
        cls: [usable && "usable", choosing ? !usable && "idle" : "resting", on && "picked", isNew(c.card) && "fresh", index === gone && "aloft"].filter(Boolean).join(" "),
        onclick: () => {
          selected = on ? null : { code: c.card, index };
          Sound.play(on ? "back" : "pick");
          render();
          if (!on) Motion.lift(document.querySelector(".hand .picked"));
        },
      });
    }) : h("p", { class: "hint" }, "Your hand is empty. You'll draw at the start of the next round."));
}

function gameOver(g) {
  const isHost = view.host === view.you;
  const title = g.winner === null ? "It's a draw!" : g.winner === view.you ? "You win!" : `${nameOf(g.winner)} wins!`;
  return h("div", { class: "over", role: "dialog", "aria-label": "Game over" }, h("div", { class: "panel" },
    h("h2", {}, title),
    h("p", {}, g.winner === null ? "Nobody was left standing." : `Last one standing after ${g.round} round${g.round === 1 ? "" : "s"}.`),
    isHost ? button("Play again", "main", () => send({ do: "again" })) : h("p", { class: "wait" }, `${Name(view.host)} can start another game.`),
    button("Leave", "quiet", leave)));
}

// ---------- Timer ----------

function tickClock() {
  const bar = document.getElementById("timer");
  if (!bar || deadline === null) return;
  const left = Math.max(0, (deadline - Date.now()) / 1000);
  bar.firstChild.style.transform = `scaleX(${Math.min(1, left / timeLimit)})`;
  bar.classList.toggle("low", left <= 10);
  bar.setAttribute("aria-valuenow", Math.ceil(left));
}
setInterval(tickClock, 200);

function speaker(on) {
  const ns = "http://www.w3.org/2000/svg";
  const svg = document.createElementNS(ns, "svg");
  svg.setAttribute("viewBox", "0 0 24 24");
  svg.setAttribute("aria-hidden", "true");
  const path = document.createElementNS(ns, "path");
  path.setAttribute("d", "M4 9.500H8L13 5V19L8 14.500H4Z" + (on ? "M16.500 9C18 10.700 18 13.300 16.500 15M19 6.500C22 9.700 22 14.300 19 17.500" : "M17 9.500L22 14.500M22 9.500L17 14.500"));
  svg.append(path);
  return svg;
}

// ---------- Rules ----------

function openRules() {
  const line = (code, label) => {
    const info = CARDS(code);
    return h("li", {}, art(code), h("span", {}, h("strong", {}, info.name), h("small", {}, label || rankOf(code) + suitOf(code)), dots(code), h("br"), info.full));
  };
  const group = (title, items) => [h("h3", {}, title), h("ul", { class: "cardlist" }, items)];
  rulesDialog.replaceChildren(
    h("div", { class: "rules-head" }, h("h2", {}, "How to play"), button("Close", "", () => rulesDialog.close())),
    h("p", {}, "Everyone starts with 7 lives and 7 cards. Run out of lives and you're out. The last player standing wins."),
    h("ol", {},
      h("li", {}, h("strong", {}, "Draw. "), "Everyone draws up to 2 cards. Your hand limit is your number of lives."),
      h("li", {}, h("strong", {}, "Play. "), "Tap a card, or drag it onto a player, the table or the discard pile. Take turns playing a card, discarding one, or passing. You can attack once per round. The round ends when everyone passes in a row."),
      h("li", {}, h("strong", {}, "Discard. "), "Discard down to your number of lives. A new player opens the next round.")),
    h("p", {}, h("strong", {}, "Answering cards. "), "When someone plays a card other than an attack, a Joker or lightning, everyone else can answer with Say No or Reversify before it takes effect."),
    h("p", {}, h("strong", {}, "Coin flips. "), "Silencer, Double Agent and 50/50 flip a coin. Heads means it works. Tails means it doesn't. Summon Lightning turns over the top card of the deck instead, and only strikes if it's an Attack."),
    h("p", { class: "legend" }, h("strong", {}, "The two dots. "), "The first is the kind of card: ", h("i", { class: "dot green" }), " basic or ", h("i", { class: "dot yellow" }), " special. The second is its suit colour: ", h("i", { class: "dot blue" }), " for \u2660\uFE0E and \u2663\uFE0E, ", h("i", { class: "dot pink" }), " for \u2665\uFE0E and \u2666\uFE0E."),
    ...group("Basics", [line("2S", "2–10♠\uFE0E"), line("2H", "2–5♥\uFE0E"), line("6H", "6–10♥\uFE0E")]),
    ...group("Face cards, any suit", [line("JS", "J"), line("QS", "Q"), line("KS", "K")]),
    ...group("Equips: they stay in front of you", ["AS", "AH", "AC", "AD"].map((c) => line(c))),
    ...group("Clubs", [2, 3, 4, 5, 6, 7, 8, 9, 10].map((n) => line(n + "C"))),
    ...group("Diamonds", [2, 3, 4, 5, 6, 7, 8, 9, 10].map((n) => line(n + "D"))),
    ...group("Jokers", [line("BJ", "Joker"), line("RJ", "Joker")]));
  rulesDialog.showModal();
  rulesDialog.scrollTop = 0;
}
rulesDialog.addEventListener("click", (e) => { if (e.target === rulesDialog) rulesDialog.close(); });

window.addEventListener("hashchange", () => { if (!seat) { draft.code = codeFromLink(); render(); } });

render();
if (seat) connect();
