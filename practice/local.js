"use strict";
/* Stands in for the server on the practice page. It answers the same requests
   as web_server.ml, but the game runs in engine.js and the others are bots. */
window.LOCAL = (() => {
  const NAMES = ["Biscuit", "Croissant", "Sir Neigh", "Bandit", "Beans", "Mochi", "Henry"];
  let listener = null;
  let playing = false;
  let myName = "You";
  let botTimer = null;
  const local = { bots: 2, post, listen };

  function push() {
    if (!listener) return;
    listener({ code: "", you: 1, host: 1, timer: false, maxPlayers: 5, members: [], game: JSON.parse(occgEngine.view()) });
  }

  // Bots take a moment, so you can follow what they do.
  function botsThink() {
    clearTimeout(botTimer);
    if (!playing) return;
    const table = JSON.parse(occgEngine.view());
    const out = table && table.players[0].lives <= 0;
    const flipping = document.querySelector(".judgment");
    botTimer = setTimeout(() => {
      if (!playing || !occgEngine.botMove()) return;
      push();
      botsThink();
    }, flipping ? 2400 : out ? 250 : 900 + Math.random() * 600);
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
    if (body.do === "again") deal();
    else {
      const error = occgEngine.act(body.do, body.card || "", body.target || 0);
      if (error) throw new Error(error);
    }
    // Let the client finish this command before the table changes.
    setTimeout(() => { push(); botsThink(); }, 0);
    return {};
  }

  function listen(fn) {
    listener = fn;
    push();
    botsThink();
  }

  return local;
})();
