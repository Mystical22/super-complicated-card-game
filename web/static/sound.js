"use strict";
/* Sound effects, made on the spot with the Web Audio API, so there are no audio
   files to load. Browsers only allow sound after the first tap or key press. */
const Sound = (() => {
  let ctx = null, out = null, noise = null;
  let on = true;
  try { on = localStorage.getItem("sound") !== "off"; } catch { /* default on */ }

  function start() {
    if (!ctx) {
      const Ctx = window.AudioContext || window.webkitAudioContext;
      if (!Ctx) return;
      ctx = new Ctx();
      out = ctx.createGain();
      out.gain.value = 0.5;
      out.connect(ctx.destination);
      noise = ctx.createBuffer(1, ctx.sampleRate * 0.5, ctx.sampleRate);
      const data = noise.getChannelData(0);
      for (let i = 0; i < data.length; i++) data[i] = Math.random() * 2 - 1;
    }
    if (ctx.state === "suspended") ctx.resume();
  }
  for (const type of ["pointerdown", "keydown"]) addEventListener(type, start, { capture: true });

  // Quick rise, then a fade: the shape of every sound here.
  function envelope(at, length, loud) {
    const g = ctx.createGain();
    g.gain.setValueAtTime(0.0001, at);
    g.gain.exponentialRampToValueAtTime(loud, at + Math.min(0.012, length / 4));
    g.gain.exponentialRampToValueAtTime(0.0001, at + length);
    g.connect(out);
    return g;
  }
  function tone(from, to, length, loud, { after = 0, type = "sine" } = {}) {
    const at = ctx.currentTime + after;
    const o = ctx.createOscillator();
    o.type = type;
    o.frequency.setValueAtTime(from, at);
    o.frequency.exponentialRampToValueAtTime(to, at + length);
    o.connect(envelope(at, length, loud));
    o.start(at);
    o.stop(at + length + 0.02);
  }
  // Filtered noise sounds like paper: `from` and `to` sweep its brightness.
  function paper(from, to, length, loud, after = 0) {
    const at = ctx.currentTime + after;
    const s = ctx.createBufferSource();
    s.buffer = noise;
    const f = ctx.createBiquadFilter();
    f.type = "bandpass";
    f.Q.value = 0.9;
    f.frequency.setValueAtTime(from, at);
    f.frequency.exponentialRampToValueAtTime(to, at + length);
    s.connect(f).connect(envelope(at, length, loud));
    s.start(at, Math.random() * 0.2, length + 0.02);
  }

  const effects = {
    click() { tone(720, 480, 0.05, 0.22, { type: "triangle" }); paper(3200, 2000, 0.025, 0.2); },
    pick() { paper(2200, 4200, 0.07, 0.45); },
    drag() { paper(900, 2600, 0.16, 0.4); },
    over() { tone(520, 560, 0.05, 0.14, { type: "triangle" }); },
    back() { paper(2400, 900, 0.14, 0.3); },
    play() { paper(3000, 1200, 0.06, 0.55); tone(170, 85, 0.12, 0.6); },
    discard() { paper(4200, 500, 0.24, 0.6); tone(120, 70, 0.1, 0.3, { after: 0.16 }); },
    deal() { paper(2600, 3600, 0.05, 0.3); },
    hit() { tone(150, 48, 0.24, 0.85); paper(900, 200, 0.12, 0.5); },
    toss() {
      tone(1900, 2500, 0.3, 0.22);
      for (let i = 0; i < 6; i++) paper(3800, 5200, 0.03, 0.16, 0.12 + i * 0.16);
      tone(1500, 1400, 0.09, 0.3, { after: 1.22, type: "triangle" });
      tone(2300, 2200, 0.16, 0.16, { after: 1.36, type: "triangle" });
    },
    heal() { tone(523, 527, 0.18, 0.2); tone(784, 790, 0.26, 0.2, { after: 0.09 }); },
  };

  return {
    get on() { return on; },
    toggle() {
      on = !on;
      try { localStorage.setItem("sound", on ? "on" : "off"); } catch { /* fine */ }
      if (on) this.play("click");
    },
    play(name) {
      if (!on || !ctx || ctx.state === "closed" || document.hidden) return;
      effects[name]();
    },
  };
})();

// Every button and checkbox clicks. Cards make their own sounds.
document.addEventListener("click", (e) => {
  const el = e.target.closest(".btn, input[type=checkbox], summary, .opponent.target");
  if (el && !el.disabled && !el.dataset.quiet) Sound.play("click");
}, true);
