(* What one player is allowed to see of the game, as JSON for the browser. *)
open Cs_3110_project

let card c = `String (Session.code_of_card c)
let ids l = `List (List.map (fun i -> `Int i) l)

let equip_code = function
  | Types.UnlimitedAttack -> "AS"
  | BlockHealReverse -> "AH"
  | Unblockable -> "AD"
  | Random50 -> "AC"

(* What could this player do with a card right now? Rather than repeat the rules
   here, try the move on the (immutable) game and see if it is accepted. *)
let options_for id (s : Session.t) (c : Types.card) : Yojson.Safe.t =
  let attempt target = Session.act id (Session.Play (c, target)) s in
  let targets =
    List.filter_map
      (fun (p : Player.t) ->
        if p.id <> id && Player.is_alive p && Result.is_ok (attempt (Some p.id))
        then Some p.id
        else None)
      s.game.players
  in
  let solo = attempt None in
  let why =
    match solo with
    | Ok _ -> ""
    | Error m when targets <> [] -> ignore m; ""
    | Error m -> (
        (* prefer the reason a targeted attempt failed: it is more specific *)
        let other =
          List.find_opt
            (fun (p : Player.t) -> p.id <> id && Player.is_alive p)
            s.game.players
        in
        match (Rules.card_type_of_card c, other) with
        | (Types.BasicAttack | Special (LifeLock | HealOrDoubleAttack)), Some p
          when s.phase = Playing -> (
            match attempt (Some p.id) with
            | Error m -> m
            | Ok _ -> m)
        | _ -> m)
  in
  `Assoc
    [
      ("card", card c);
      ("solo", `Bool (Result.is_ok solo));
      (* responses ignore targets, so never ask for one *)
      ( "targets",
        if
          s.game.pending <> None || s.game.pending_dmg <> None
          || s.game.pending_sayno <> None
          (* a card that works alone ignores a target; only a King has both *)
          || (Result.is_ok solo
             && Rules.card_type_of_card c <> Special HealOrDoubleAttack)
        then ids []
        else ids targets );
      ("why", `String why);
    ]

let target_of_effect : State.pending_sayno_effect -> int option = function
  | Steal t | Break t | HealOrDoubleAttack t | Reduction t | LifeLock t
  | Silencer t | DoubleAgent t ->
      Some t
  | Heal _ | TwoToMax _ | DeadMansGamble _ | Diplomacy _ | Sacrifice | Equip _
  | GarbageDisposal _ | Draw2 ->
      None

let opt f = function None -> `Null | Some x -> f x

(* The window everyone is looking at, if any. *)
let pending_view (g : State.t) : Yojson.Safe.t =
  match (g.pending_dmg, g.pending_sayno, g.pending) with
  | Some p, _, _ ->
      `Assoc
        [
          ("kind", `String "gamble");
          ("source", `Int p.dmg_actor_id);
          ("card", card p.played_card);
        ]
  | None, Some p, _ ->
      `Assoc
        [
          ("kind", `String "sayno");
          ("source", `Int p.source_id);
          ("card", card p.source_card);
          ("target", opt (fun t -> `Int t) (target_of_effect p.resolution));
          ( "joined",
            match p.resolution with
            | Diplomacy joins -> ids (List.rev_map fst joins)
            | _ -> `Null );
        ]
  | None, None, Some p ->
      `Assoc
        [
          ("kind", `String "attack");
          ("source", `Int p.attacker_id);
          ("target", `Int (List.hd p.target_ids));
          ("damage", `Int p.damage);
          ( "counter",
            `String (match p.block_with with ByBlock -> "block" | _ -> "attack")
          );
          ( "unblockable",
            `Bool
              (match State.find_player p.attacker_id g with
              | Some a -> Player.has_equip Unblockable a
              | None -> false) );
        ]
  | None, None, None -> `Null

let time_limit (s : Session.t) =
  if s.phase = Round_end then 60.
  else if pending_view s.game <> `Null then 30.
  else 75.

let game ~me ~connected ~seconds_left (s : Session.t) : Yojson.Safe.t =
  let g = s.game in
  let waiting = Session.waiting_on s in
  let mine = List.mem me waiting in
  let player (p : Player.t) =
    let revealed =
      List.find_map
        (fun (viewer, target, hand) ->
          if viewer = me && target = p.id then Some hand else None)
        g.reveals
    in
    `Assoc
      [
        ("id", `Int p.id);
        ("name", `String p.name);
        ("lives", `Int p.lives);
        ("max", `Int p.max_lives);
        ("cards", `Int (List.length p.hand));
        ("equips", `List (List.map (fun e -> `String (equip_code e)) p.equips));
        ("silenced", `Bool (List.mem p.id g.silenced));
        ("attacked", `Bool (List.mem p.id g.attacked));
        ("lock", opt (fun i -> `Int i) (State.partner_of p.id g));
        ("ready", `Bool (List.mem p.id s.ready));
        ("connected", `Bool (connected p.id));
        ("revealed", opt (fun h -> `List (List.map card h)) revealed);
      ]
  in
  let my_hand =
    match State.find_player me g with Some p -> p.hand | None -> []
  in
  (* Who still holds a Dead Man's Gamble partner is secret, so others only learn
     that the game is waiting on someone. *)
  let waiting_public =
    if g.pending_dmg <> None then if mine then [ me ] else [] else waiting
  in
  `Assoc
    [
      ("round", `Int s.round_no);
      ( "phase",
        `String
          (match s.phase with
          | Playing -> "playing"
          | Round_end -> "round_end"
          | Finished -> "finished") );
      ( "turn",
        opt
          (fun (p : Player.t) -> `Int p.id)
          (if s.phase = Playing then State.current_player g else None) );
      ("deck", `Int (List.length g.deck));
      ("discardCount", `Int (List.length g.discard));
      ( "discard",
        `List (List.filteri (fun i _ -> i < 3) g.discard |> List.map card) );
      ("players", `List (List.map player g.players));
      ( "hand",
        `List
          (if mine && s.phase = Playing then
             List.map (options_for me s) my_hand
           else
             List.map
               (fun c ->
                 `Assoc
                   [
                     ("card", card c);
                     ("solo", `Bool false);
                     ("targets", ids []);
                     ("why", `String "");
                   ])
               my_hand) );
      ("excess", `Int (Session.excess me s));
      ("myMove", `Bool mine);
      ("waiting", ids waiting_public);
      ("pending", pending_view g);
      ( "judgment",
        opt
          (fun (j : State.judgment) ->
            `Assoc
              [
                ("reason", `String j.reason);
                ("card", opt card j.flipped);
                ("passed", `Bool j.passed);
              ])
          g.last_judgment );
      ( "winner",
        match g.status with
        | GameOver w when s.phase = Finished -> `Int w.id
        | _ -> `Null );
      ("timeLimit", `Float (time_limit s));
      ("secondsLeft", opt (fun t -> `Float t) seconds_left);
      ( "log",
        `List
          (List.map
             (fun (i, m) -> `Assoc [ ("n", `Int i); ("text", `String m) ])
             s.log) );
    ]
