open Types

let max_players = 6

type status =
  | Waiting (* waiting for more players/setup *)
  | InProgress
  | GameOver of Player.t (* winner *)
  | Draw (* no last-standing player, dies same time *)

type round =
  | Judgment
  | Action
  | Discard

(* How the pending attack can be countered *)
type block_type =
  | ByBlock (* normal attacks — respond with a Block card *)
  | ByAttack (* Chaos — respond with an Attack card *)

type pending_attack = {
  attacker_id : int;
  target_ids : int list;
  damage : int;
  block_with : block_type;
}

(* Tracks an in-flight Dead Man's Gamble waiting for partner holders to
   respond *)
type pending_dmg = {
  dmg_actor_id : int;
  played_card : Types.card;
  waiting_on : int list;
  any_triggered : bool;
}

type pending_sayno_effect =
  | Heal of int
  | TwoToMax of Types.card
  | DeadMansGamble of Types.card * int list
  | Diplomacy of (int * Types.card) list
  | Sacrifice
  | Steal of int
  | Break of int
  | HealOrDoubleAttack of int
  | Equip of Types.equipment_type
  | GarbageDisposal of Types.card (* the card that was on top when played *)
  | Draw2
  | Reduction of int
  | LifeLock of int
  | Silencer of int
  | DoubleAgent of int

let card_of_equip (eq : Types.equipment_type) : Types.card =
  match eq with
  | Types.UnlimitedAttack ->
      { Types.rank = Types.Ace; suit = Types.Spades; color = Types.Black }
  | Types.BlockHealReverse ->
      { Types.rank = Types.Ace; suit = Types.Hearts; color = Types.Red }
  | Types.Random50 ->
      { Types.rank = Types.Ace; suit = Types.Clubs; color = Types.Black }
  | Types.Unblockable ->
      { Types.rank = Types.Ace; suit = Types.Diamonds; color = Types.Red }

let equip_name : Types.equipment_type -> string = function
  | UnlimitedAttack -> "Unlimited Attack"
  | BlockHealReverse -> "Block/Heal Reverse"
  | Unblockable -> "Unblockable"
  | Random50 -> "50/50"

type pending_sayno = {
  source_id : int;
  source_card : Types.card;
  waiting_on : int list;
  resolution : pending_sayno_effect;
}

(* The most recent judgment flip, kept so clients can show it. *)
type judgment = {
  reason : string;
  flipped : Types.card option; (* None for a coin flip *)
  passed : bool; (* heads, or an Attack card *)
}

type t = {
  players : Player.t list;
  deck : card list;
  discard : card list;
  status : status;
  turn : int;
  round : round option;
  (* Some during Action phase when an attack has been played and the target has
     not yet responded. None means it is the active player's turn. *)
  pending : pending_attack option;
  (* Some when a Dead Man's Gamble was played and partner holders haven't
     responded yet. *)
  pending_dmg : pending_dmg option;
  (* Some when a non-attack card is waiting for Say No responses. *)
  pending_sayno : pending_sayno option;
  (* how many attacks the current player has used this round *)
  attacks_used : int;
  (* players who already spent their one attack this round *)
  attacked : int list;
  (* players silenced until the end of the round *)
  silenced : int list;
  (* life-locked pairs *)
  life_links : (int * int) list;
  (* Double Agent: (viewer, target, the target's hand when it was revealed) *)
  reveals : (int * int * card list) list;
  last_judgment : judgment option;
  (* outcomes of the latest action, newest first, for the game log *)
  notes : string list;
  (* the card behind the pending attack, until someone obtains it *)
  attacking : card option;
}

let make () =
  {
    players = [];
    deck = [];
    discard = [];
    status = Waiting;
    turn = 0;
    round = None;
    pending = None;
    pending_dmg = None;
    pending_sayno = None;
    attacks_used = 0;
    attacked = [];
    silenced = [];
    life_links = [];
    reveals = [];
    last_judgment = None;
    notes = [];
    attacking = None;
  }

let add_player (p : Player.t) (s : t) : (t, string) result =
  match s.status with
  | InProgress -> Error "game already in progress"
  | GameOver _ | Draw -> Error "game is over"
  | Waiting ->
      if List.length s.players >= max_players then Error "game is full"
      else Ok { s with players = s.players @ [ p ] }

let remove_player (id : int) (s : t) : t =
  { s with players = List.filter (fun p -> p.Player.id <> id) s.players }

let find_player (id : int) (s : t) : Player.t option =
  List.find_opt (fun p -> p.Player.id = id) s.players

let update_player (p : Player.t) (s : t) : t =
  {
    s with
    players =
      List.map (fun q -> if q.Player.id = p.Player.id then p else q) s.players;
  }

let current_player (s : t) : Player.t option = List.nth_opt s.players s.turn

(* Index of the next alive player after position [from] in turn order. Falls
   back to the plain next index if nobody is alive. *)
let next_alive_index (from : int) (s : t) : int =
  let n = List.length s.players in
  let rec go k =
    if k > n then (from + 1) mod n
    else
      let i = (from + k) mod n in
      if Player.is_alive (List.nth s.players i) then i else go (k + 1)
  in
  go 1

(* Advances turn to the next alive player and resets the per-turn attack
   counter. *)
let next_turn (s : t) : t =
  { s with turn = next_alive_index s.turn s; attacks_used = 0 }

let note (msg : string) (s : t) : t = { s with notes = msg :: s.notes }

let set_pending (attacker_id : int) (target_id : int) (damage : int)
    (block_with : block_type) (s : t) : t =
  {
    s with
    pending =
      Some { attacker_id; target_ids = [ target_id ]; damage; block_with };
  }

let set_pending_targets (attacker_id : int) (target_ids : int list)
    (damage : int) (block_with : block_type) (s : t) : t =
  { s with pending = Some { attacker_id; target_ids; damage; block_with } }

let clear_pending (s : t) : t =
  match s.pending with
  | None -> s
  | Some p -> (
      match p.target_ids with
      | [] -> { s with pending = None }
      | _ :: rest ->
          if rest = [] then { s with pending = None }
          else { s with pending = Some { p with target_ids = rest } })

(* Shuffle the deck, deal 7 cards to each player, and begin the game. *)
let start_game (s : t) : t =
  let shuffled =
    Deck.shuffle (Deck.decks_for_players (List.length s.players))
  in
  let players, remaining_deck =
    List.fold_left
      (fun (ps, deck) p ->
        let cards, deck' = Deck.deal 7 deck in
        let p' = List.fold_left (fun acc c -> Player.force_add c acc) p cards in
        (ps @ [ p' ], deck'))
      ([], shuffled) s.players
  in
  {
    (make ()) with
    players;
    deck = remaining_deck;
    discard = [];
    status = InProgress;
    round = Some Action;
  }

let check_game_over (s : t) : t =
  let alive = List.filter Player.is_alive s.players in
  match alive with
  | [ winner ] -> { s with status = GameOver winner }
  | [] -> { s with status = Draw }
  | _ -> s

(* Reshuffle the discard pile into the deck when the deck is empty. *)
let reshuffle_if_empty (s : t) : t =
  if s.deck = [] then { s with deck = Deck.shuffle s.discard; discard = [] }
  else s

(* Draw one card for [p], reshuffling first if needed. Returns the updated
   player and state. *)
let draw_one (p : Player.t) (s : t) : Player.t * t =
  let s = reshuffle_if_empty s in
  match s.deck with
  | [] -> (p, s) (* deck exhausted even after reshuffle — no cards left *)
  | card :: rest -> (Player.force_add card p, { s with deck = rest })

(* Each alive player draws up to 2 cards, cant exceed their life total. *)
let do_draw_phase (s : t) : t =
  List.fold_left
    (fun st p ->
      if not (Player.is_alive p) then st
      else
        let to_draw =
          min 2 (max 0 (p.Player.lives - List.length p.Player.hand))
        in
        let rec draw_n n (pl, state) =
          if n = 0 then (pl, state)
          else
            let pl', state' = draw_one pl state in
            draw_n (n - 1) (pl', state')
        in
        let p', st' = draw_n to_draw (p, st) in
        update_player p' st')
    s s.players

(* Clears everything that only lasts one round. *)
let begin_round (s : t) : t =
  { s with attacked = []; attacks_used = 0; silenced = []; reveals = [] }

let onto_discard (c : Types.card) (s : t) : t =
  { s with discard = c :: s.discard }

(* Removes one copy of [card] from the discard pile. *)
let remove_from_discard (card : Types.card) (s : t) : t =
  let rec aux = function
    | [] -> []
    | x :: rest -> if x = card then rest else x :: aux rest
  in
  { s with discard = aux s.discard }

(* ── Life lock and life changes ── *)

let partner_of (id : int) (s : t) : int option =
  List.find_map
    (fun (a, b) ->
      if a = id then Some b else if b = id then Some a else None)
    s.life_links

let unlink (id : int) (s : t) : t =
  {
    s with
    life_links = List.filter (fun (a, b) -> a <> id && b <> id) s.life_links;
  }

let map_player (id : int) (f : Player.t -> Player.t) (s : t) : t =
  match find_player id s with
  | None -> s
  | Some p -> update_player (f p) s

(* Changes [id]'s lives by [delta]; a life-locked partner changes equally. *)
let change_lives (id : int) (delta : int) (s : t) : t =
  let change i st =
    match find_player i st with
    | Some p when Player.is_alive p ->
        update_player (Player.modify_lives delta p) st
    | _ -> st
  in
  let s' = change id s in
  match partner_of id s with
  | None -> s'
  | Some other ->
      change other s'
      |> note
           (Printf.sprintf "Life Lock: Player %d %s %d too." other
              (if delta < 0 then "loses" else "gains")
              (abs delta))

(* A locked player attacked their partner: the lock snaps and both lose 1. *)
let break_lock (a : int) (b : int) (s : t) : t =
  unlink a s |> change_lives a (-1) |> change_lives b (-1)
  |> note
       (Printf.sprintf
          "The Life Lock between Player %d and Player %d snaps! Both lose 1 \
           life."
          a b)

(* ── Judgment ── *)

(* Heads (true) means the card works. *)
let flip_coin (reason : string) (s : t) : bool * t =
  let passed = Random.bool () in
  (passed, { s with last_judgment = Some { reason; flipped = None; passed } })

(* Turns the top card of the deck over onto the discard pile. *)
let flip_for_attack (reason : string) (s : t) : bool * t =
  let s = reshuffle_if_empty s in
  match s.deck with
  | [] -> (false, note "No cards left to flip." s)
  | card :: rest ->
      let passed =
        match (card.rank, card.suit) with
        | Num _, Spades -> true
        | _ -> false
      in
      ( passed,
        {
          s with
          deck = rest;
          discard = card :: s.discard;
          last_judgment = Some { reason; flipped = Some card; passed };
        } )

let apply_card (actor_id : int) (c : Types.card) (s : t) : t =
  match find_player actor_id s with
  | None -> s
  | Some actor ->
      let actor' = Player.remove_from_hand c actor in
      onto_discard c (update_player actor' s)

(* ── Dead Man's Gamble helpers ── *)

let set_pending_dmg (actor_id : int) (played_card : Types.card)
    (holders : int list) (s : t) : t =
  {
    s with
    pending_dmg =
      Some
        {
          dmg_actor_id = actor_id;
          played_card;
          waiting_on = holders;
          any_triggered = false;
        };
  }

let set_pending_sayno (source_id : int) (source_card : Types.card)
    (resolution : pending_sayno_effect) (waiting_on : int list) (s : t) : t =
  {
    s with
    pending_sayno = Some { source_id; source_card; waiting_on; resolution };
  }

let dmg_respond (responder_id : int) (played : bool) (s : t) : t =
  match s.pending_dmg with
  | None -> s
  | Some pdmg ->
      let waiting_on' =
        List.filter (fun id -> id <> responder_id) pdmg.waiting_on
      in
      {
        s with
        pending_dmg =
          Some
            {
              pdmg with
              waiting_on = waiting_on';
              any_triggered = pdmg.any_triggered || played;
            };
      }

let sayno_respond (responder_id : int) (_played : bool) (s : t) : t =
  match s.pending_sayno with
  | None -> s
  | Some psay ->
      let waiting_on' =
        List.filter (fun id -> id <> responder_id) psay.waiting_on
      in
      { s with pending_sayno = Some { psay with waiting_on = waiting_on' } }

let diplomacy_join (joiner_id : int) (played_card : Types.card) (s : t) : t =
  match s.pending_sayno with
  | None -> s
  | Some psay -> (
      let waiting_on' =
        List.filter (fun id -> id <> joiner_id) psay.waiting_on
      in
      match psay.resolution with
      | Diplomacy joins ->
          {
            s with
            pending_sayno =
              Some
                {
                  psay with
                  waiting_on = waiting_on';
                  resolution = Diplomacy ((joiner_id, played_card) :: joins);
                };
          }
      | _ -> s)

(* Call once waiting_on is empty to apply the +1/-1 life to the actor. *)
let resolve_dmg (s : t) : t =
  match s.pending_dmg with
  | None -> s
  | Some pdmg ->
      { s with pending_dmg = None }
      |> change_lives pdmg.dmg_actor_id (if pdmg.any_triggered then -1 else 1)
      |> check_game_over

let is_basic (c : Types.card) : bool =
  match (c.rank, c.suit) with
  | Num _, (Spades | Hearts) -> true
  | _ -> false

(* Takes one random card from [target]'s hand or equips. Hand cards and equips
   are kept apart so an Ace in hand is never confused with an equipped one. *)
let take_random (target : Player.t) (s : t) : (Types.card * t) option =
  let pool =
    List.map (fun c -> `Hand c) target.Player.hand
    @ List.map (fun e -> `Equip e) target.Player.equips
  in
  match pool with
  | [] -> None
  | _ -> (
      match List.nth pool (Random.int (List.length pool)) with
      | `Hand c -> Some (c, update_player (Player.remove_from_hand c target) s)
      | `Equip e ->
          Some
            (card_of_equip e, update_player (Player.remove_equip e target) s))

(* Everyone passes the card they played to the next participant; the last
   joiner's card comes back around to the player who started. *)
let resolve_diplomacy source_id source_card joins (s : t) : t =
  let joiners = List.rev joins in
  let participants = (source_id, source_card) :: joiners in
  let s =
    List.fold_left (fun st (id, _) -> change_lives id 1 st) s participants
  in
  if joiners = [] then s
  else
    let n = List.length participants in
    let s =
      List.fold_left
        (fun st (_, c) -> remove_from_discard c st)
        s participants
    in
    List.mapi (fun i (_, c) -> (fst (List.nth participants ((i + 1) mod n)), c))
      participants
    |> List.fold_left
         (fun st (id, c) -> map_player id (Player.force_add c) st)
         s

let resolve_sayno (s : t) : t =
  match s.pending_sayno with
  | None -> s
  | Some psay ->
      let src = psay.source_id in
      let s = { s with pending_sayno = None } in
      let s =
        match psay.resolution with
        | Heal amt ->
            change_lives src amt s
            |> note (Printf.sprintf "Player %d healed." src)
        | TwoToMax partner ->
            map_player src
              (fun p ->
                Player.remove_from_hand partner p |> Player.set_max_lives 1)
              s
            |> onto_discard partner
            |> note
                 (Printf.sprintf "Player %d's maximum lives go up by 1!" src)
        | DeadMansGamble (played_card, holders) ->
            if holders = [] then change_lives src 1 s
            else set_pending_dmg src played_card holders s
        | Sacrifice ->
            change_lives src (-3) s
            |> map_player src (Player.set_max_lives 1)
            |> note
                 (Printf.sprintf
                    "Player %d loses 3 lives; their maximum goes up by 1." src)
        | Steal target_id -> (
            match find_player target_id s with
            | None -> s
            | Some target -> (
                match take_random target s with
                | None -> note "There was nothing to steal." s
                | Some (c, s') ->
                    map_player src (Player.force_add c) s'
                    |> note
                         (Printf.sprintf "Player %d stole a card from Player %d."
                            src target_id)))
        | Break target_id -> (
            match find_player target_id s with
            | None -> s
            | Some target -> (
                match take_random target s with
                | None -> note "There was nothing to break." s
                | Some (c, s') ->
                    onto_discard c s'
                    |> note
                         (Printf.sprintf "Player %d lost a card to Break."
                            target_id)))
        | HealOrDoubleAttack target_id ->
            if partner_of src s = Some target_id then
              break_lock src target_id s
            else
              let s' = set_pending src target_id 2 ByBlock s in
              { s' with attacks_used = s'.attacks_used + 1 }
        | Diplomacy joins -> resolve_diplomacy src psay.source_card joins s
        | Equip eq ->
            (* the Ace now sits in front of the player, not in the discard *)
            remove_from_discard psay.source_card s
            |> map_player src (Player.add_equip eq)
            |> note (Printf.sprintf "Player %d equipped %s." src (equip_name eq))
        | GarbageDisposal c ->
            if List.mem c s.discard then
              remove_from_discard c s
              |> map_player src (Player.force_add c)
              |> note
                   (Printf.sprintf "Player %d took the top discard." src)
            else s
        | Draw2 -> (
            match find_player src s with
            | None -> s
            | Some p ->
                let p, s = draw_one p s in
                let p, s = draw_one p s in
                update_player p s
                |> note (Printf.sprintf "Player %d drew 2 cards." src))
        | Reduction target_id -> (
            match find_player target_id s with
            | None -> s
            | Some target ->
                let keep, lose = List.partition is_basic target.Player.hand in
                let lose = lose @ List.map card_of_equip target.Player.equips in
                update_player { target with hand = keep; equips = [] } s
                |> (fun st ->
                     List.fold_left (fun st c -> onto_discard c st) st lose)
                |> note
                     (Printf.sprintf "Player %d discarded %d non-basic card(s)."
                        target_id (List.length lose)))
        | LifeLock target_id ->
            { s with life_links = (src, target_id) :: s.life_links }
            |> note
                 (Printf.sprintf "Player %d and Player %d are now life-locked."
                    src target_id)
        | Silencer target_id ->
            let hit, s = flip_coin "Silencer" s in
            if hit then
              { s with silenced = target_id :: s.silenced }
              |> note
                   (Printf.sprintf
                      "Heads! Player %d can't play cards for the rest of the \
                       round."
                      target_id)
            else note "Tails. The Silencer has no effect." s
        | DoubleAgent target_id -> (
            let hit, s = flip_coin "Double Agent" s in
            match find_player target_id s with
            | Some target when hit ->
                {
                  s with
                  reveals = (src, target_id, target.Player.hand) :: s.reveals;
                }
                |> note
                     (Printf.sprintf
                        "Heads! Player %d reveals their hand to Player %d."
                        target_id src)
            | _ -> note "Tails. The Double Agent learns nothing." s)
      in
      check_game_over s

(* ── Settling ── *)

(* Dead players' cards go to the discard pile and their locks dissolve. *)
let bury_dead (s : t) : t =
  List.fold_left
    (fun st p ->
      if Player.is_alive p then st
      else
        let cards =
          p.Player.hand @ List.map card_of_equip p.Player.equips
        in
        if cards = [] && partner_of p.Player.id st = None then st
        else
          let st =
            List.fold_left (fun st c -> onto_discard c st) st cards
          in
          update_player { p with hand = []; equips = [] } st
          |> unlink p.Player.id)
    s s.players

let rec settle (s : t) : t =
  let s = bury_dead s in
  let alive id =
    match find_player id s with
    | Some p -> Player.is_alive p
    | None -> false
  in
  let pending =
    match s.pending with
    | None -> None
    | Some p -> (
        match List.filter alive p.target_ids with
        | [] -> None
        | target_ids -> Some { p with target_ids })
  in
  let pending_dmg =
    match s.pending_dmg with
    | Some p when alive p.dmg_actor_id ->
        Some { p with waiting_on = List.filter alive p.waiting_on }
    | _ -> None
  in
  let pending_sayno =
    match s.pending_sayno with
    | Some p when alive p.source_id ->
        Some { p with waiting_on = List.filter alive p.waiting_on }
    | _ -> None
  in
  let s = { s with pending; pending_dmg; pending_sayno } in
  match (pending_dmg, pending_sayno) with
  | Some { waiting_on = []; _ }, _ -> settle (resolve_dmg s)
  | _, Some { waiting_on = []; _ } -> settle (resolve_sayno s)
  | _ ->
      (* While an area attack is still being answered the game isn't over: later
         targets may fall too, which makes it a draw. *)
      if pending <> None then { s with status = InProgress }
      else check_game_over s
