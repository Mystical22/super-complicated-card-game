"use strict";
// What each card is called and does. `short` is printed on the card itself;
// `full` appears when you pick the card and in the rules.
const CARDS = (() => {
  const c = (name, short, full) => ({ name, short, full: full || short });
  const special = {
    "2C": c("Chaos", "1 damage to everyone, you too.", "Everyone takes 1 damage, including you. Each player can stop it with an Attack card."),
    "3C": c("Arrow Storm", "1 damage to everyone else.", "Every other player takes 1 damage. Each can stop it with a Block."),
    "4C": c("Garbage Disposal", "Take the top discard.", "Take the top card of the discard pile into your hand."),
    "5C": c("Life Lock", "Share lives gained and lost.", "You and another player gain and lose lives together. If either of you attacks the other, the lock snaps and you both lose 1 life."),
    "6C": c("Reduction", "Strip a player to basics.", "Another player discards everything except Attacks, Blocks and Heals. Their equips go too."),
    "7C": c("Dead Man's Gamble", "+1 life, unless someone has 8♣.", "Gain 1 life. But if another player answers with the matching 8♣, you lose 1 instead."),
    "8C": c("Dead Man's Gamble", "+1 life, unless someone has 7♣.", "Gain 1 life. But if another player answers with the matching 7♣, you lose 1 instead."),
    "9C": c("Two to Max", "With the 10♣: +1 max life.", "Play it while you also hold the 10♣. Both are used up and your maximum lives go up by 1."),
    "10C": c("Two to Max", "With the 9♣: +1 max life.", "Play it while you also hold the 9♣. Both are used up and your maximum lives go up by 1."),
    "2D": c("Say No", "Answer: cancel a card.", "Play it as an answer to cancel another player's card. It doesn't work on attacks, Jokers or lightning."),
    "3D": c("Reversify", "Answer: cancel a card and take it.", "Play it as an answer to cancel another player's card and take that card into your hand. It doesn't work on attacks, Jokers or lightning."),
    "4D": c("Diplomacy", "Swap cards, +1 life each.", "Anyone can join by playing a card. Everyone who takes part gains 1 life, and the cards played are passed around the group."),
    "5D": c("Draw 2", "Draw 2 cards."),
    "6D": c("Silencer", "Flip: blue mutes a player.", "Flip a card. If it's blue, your target can't play any cards for the rest of the round."),
    "7D": c("Double Agent", "Flip: blue shows you a hand.", "Flip a card. If it's blue, your target shows you their whole hand."),
    "8D": c("Summon Lightning", "Flip: blue costs them 3 lives.", "Flip a card. If it's blue, your target loses 3 lives. If it's pink, the lightning card moves to the player after them. It can't be cancelled."),
    "9D": c("Obtain Attacker", "Answer: lose 1 life, take their attack.", "Play it when you're attacked. You lose 1 life, but the attacking card goes into your hand. It works even if the attack can't be blocked."),
    "10D": c("Sacrifice", "Lose 3 lives. +1 max life.", "Lose 3 lives, and your maximum lives go up by 1."),
    AS: c("Unlimited Attack", "Equip: attack without limit.", "Equip. The limit of one attack per round no longer applies to you."),
    AH: c("Block/Heal Reverse", "Equip: Blocks heal, Heals block.", "Equip. You can use Blocks as Heals and Heals as Blocks."),
    AC: c("Unblockable", "Equip: attacks can't be blocked.", "Equip. Nobody can block your attacks."),
    AD: c("50/50", "Equip: a pink flip stops a hit.", "Equip. When you take an attack, flip a card. If it's pink, the attack is stopped."),
    BJ: c("Devil", "Everyone loses 1 life.", "Every player loses 1 life, including you. It can't be cancelled."),
    RJ: c("Angel", "Everyone gains 1 life.", "Every player gains 1 life. It can't be cancelled."),
  };
  const face = {
    J: c("Break", "Destroy a player's card.", "Another player loses one random card from their hand or equips."),
    Q: c("Steal", "Take a player's card.", "Take one random card from another player's hand or equips."),
    K: c("Henry VIII", "+1 life, or hit for 2.", "Gain 1 life. Or spend an Attack card as well to hit another player for 2 damage, which counts as your attack this round."),
  };
  const attack = c("Attack", "1 damage to a player.", "Deal 1 damage to another player, unless they block. You get one attack per round.");
  const block = c("Block", "Answer: stop an attack.", "Play it when you're attacked to stop the damage.");
  const heal = c("Heal", "+1 life.", "Gain 1 life, up to your maximum.");
  return (code) => {
    if (special[code]) return special[code];
    const rank = code.slice(0, -1), suit = code.slice(-1);
    if (face[rank]) return face[rank];
    if (suit === "S") return attack;
    return Number(rank) <= 5 ? block : heal;
  };
})();

const SUITS = { H: "♥\uFE0E", D: "♦\uFE0E", C: "♣\uFE0E", S: "♠\uFE0E" };
const isJoker = (code) => code === "BJ" || code === "RJ";
// The two dots on every card: green basics or yellow specials, then the
// judgment colour. Blue flips pass, pink flips fail.
const isPink = (code) => code === "RJ" || /[HD]$/.test(code);
const isBasic = (code) => /^\d+[SH]$/.test(code);
const rankOf = (code) => (isJoker(code) ? "Joker" : code.slice(0, -1));
const suitOf = (code) => (isJoker(code) ? "" : SUITS[code.slice(-1)]);

// Lettering across the top, where it's shorter than the card's full name.
const titleOf = (code) =>
  ({ "4C": "garbage", "9C": "2 to max", "10C": "2 to max", "8D": "lightning", AH: "block/heal" })[code]
  || (code[0] === "K" ? "Henry VIII" : CARDS(code).name.toLowerCase());
// Drawn rather than typed, so suits look the same on every device.
const SUIT_PATHS = {
  H: "M10 18C4 13 1 10 1 6.2 1 3.4 3 1.5 5.5 1.5 7.4 1.5 9 2.6 10 4.3 11 2.6 12.600 1.5 14.500 1.5 17 1.500 19 3.400 19 6.200 19 10 16 13 10 18Z",
  D: "M10 .8 17.500 10 10 19.200 2.500 10Z",
  S: "M10 1C14 5.500 18.500 8 18.500 11.800 18.500 14.400 16.600 16 14.500 16 13 16 11.800 15.300 11 14.200 11.100 16.300 11.700 17.900 12.800 19H7.200C8.300 17.900 8.900 16.300 9 14.200 8.200 15.300 7 16 5.500 16 3.400 16 1.500 14.400 1.500 11.800 1.500 8 6 5.500 10 1Z",
  C: "M10 1A4.200 4.200 0 0 1 13.300 7.800 4.300 4.300 0 1 1 11 13.500C11.100 16 11.700 17.800 12.800 19H7.200C8.300 17.800 8.900 16 9 13.500A4.300 4.300 0 1 1 6.700 7.800 4.200 4.200 0 0 1 10 1Z",
  J: "M10 .8 12.700 7 19.400 7.600 14.300 12 15.900 18.600 10 15.100 4.100 18.600 5.700 12 .6 7.600 7.300 7Z",
};
function suitIcon(code) {
  const ns = "http://www.w3.org/2000/svg";
  const svg = document.createElementNS(ns, "svg");
  svg.setAttribute("viewBox", "0 0 20 20");
  svg.setAttribute("class", "suit");
  svg.setAttribute("aria-hidden", "true");
  const path = document.createElementNS(ns, "path");
  path.setAttribute("d", SUIT_PATHS[isJoker(code) ? "J" : code.slice(-1)]);
  svg.append(path);
  return svg;
}
