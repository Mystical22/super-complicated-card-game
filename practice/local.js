"use strict";
/* Stands in for the server on the practice page. It answers the same requests
   as web_server.ml, but the game runs in engine.js and the others are bots. */
window.LOCAL = (() => {
  const NAMES = ["Biscuit", "Croissant", "Sir Neigh", "Bandit", "Beans", "Mochi", "Henry"];
  let listener = null;
  let playing = false;
  let myName = "Player";
  let botTimer = null;
  let changed = 0;          // when the table last changed, for the timer
  const local = { bots: 2, timer: true, post, listen };

  function push() {
    if (!listener) return;
    changed = Date.now();
    const game = JSON.parse(occgEngine.view());
    if (local.timer && game.phase !== "finished") game.secondsLeft = game.timeLimit;
    listener({ code: "", you: 1, host: 1, timer: local.timer, maxPlayers: 6, members: [], game });
  }

  setInterval(() => {
    if (!playing || !listener || !local.timer) return;
    const game = JSON.parse(occgEngine.view());
    if (!game.myMove || Date.now() < changed + (game.timeLimit + 1) * 1000) return;
    occgEngine.timeUp();
    push();
    botsThink();
  }, 1000);

  // Bots take a moment, so you can follow what they do.
  function botsThink(wait = 0) {
    clearTimeout(botTimer);
    if (!playing) return;
    const table = JSON.parse(occgEngine.view());
    const out = table && table.players[0].lives <= 0;
    const flipping = document.querySelector(".judgment");
    botTimer = setTimeout(() => {
      if (!playing || !occgEngine.botMove()) return;
      push();
      botsThink();
    }, wait || (flipping ? 2400 : out ? 250 : 1000 + Math.random() * 600));
  }

  function deal() {
    const others = NAMES.filter((n) => n.toLowerCase() !== myName.toLowerCase());
    others.sort(() => Math.random() - 0.5);
    occgEngine.start([myName, ...others.slice(0, local.bots)]);
    playing = true;
  }

  async function post(path, body) {
    if (path === "/api/create") {
      myName = body.name;
      deal();
      return { code: "", token: "local" };
    }
    if (body.do === "leave") { playing = false; listener = null; clearTimeout(botTimer); return {}; }
    const again = body.do === "again";
    if (again) deal();
    else {
      const error = occgEngine.act(body.do, body.card || "", body.target || 0);
      if (error) throw new Error(error);
    }
    // Let the client finish this command before the table changes.
    setTimeout(() => { push(); botsThink(again ? 2300 : 0); }, 0);
    return {};
  }

  function listen(fn) {
    listener = fn;
    push();
    botsThink(2300); // let the deal finish
  }

  return local;
})();
