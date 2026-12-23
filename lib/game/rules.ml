open Types

(* Determine the special_type based on card rank/suit *)
let special_type_of_card (c : card) : special_type option =
  match (c.rank, c.suit) with
  | Num 2, Clubs -> Some Chaos
  | Num 3, Clubs -> Some ArrowStorm
  | Num 4, Clubs -> Some GarbageDisposal
  | Num 5, Clubs -> Some LifeLock
  | Num 6, Clubs -> Some Reduction
  | Num 7, Clubs -> Some DeadMansGamble
  | Num 8, Clubs -> Some DeadMansGamble
  | Num 9, Clubs -> Some TwoToMax
  | Num 10, Clubs -> Some TwoToMax
  | Num 2, Diamonds -> Some SayNo
  | Num 3, Diamonds -> Some Reversify
  | Num 4, Diamonds -> Some Diplomacy
  | Num 5, Diamonds -> Some Draw2
  | Num 6, Diamonds -> Some Silencer
  | Num 7, Diamonds -> Some DoubleAgent
  | Num 8, Diamonds -> Some SummonLightning
  | Num 9, Diamonds -> Some ObtainAttacker
  | Num 10, Diamonds -> Some Sacrifice
  | Jack, _ -> Some Break
  | Queen, _ -> Some Steal
  | King, _ -> Some HealOrDoubleAttack
  | Joker, _ -> if c.color = Black then Some BlackJoker else Some RedJoker
  | _ -> None

(* Determine the equipment_type based on the Ace of each suit *)
let equipment_type_of_card (c : card) : equipment_type option =
  match c.rank with
  | Ace -> (
      match c.suit with
      | Spades -> Some UnlimitedAttack
      | Hearts -> Some BlockHealReverse
      | Clubs -> Some Random50
      | Diamonds -> Some Unblockable)
  | _ -> None

(* Card type classification by suit and rank. Suits: ♠ = attack, ♥ =
   block(2-5)/heal(6+), ♣ = special, ♦ = special. Aces are equip cards
   regardless of suit. *)
let card_type_of_card (c : card) : card_type =
  match equipment_type_of_card c with
  | Some eq_type -> Equipment eq_type
  | None -> (
      match special_type_of_card c with
      | Some sp_type -> Special sp_type
      | None -> (
          match c.suit with
          | Spades -> BasicAttack
          | Hearts -> (
              match c.rank with
              | Num n when n <= 5 -> BasicBlock
              | _ -> BasicHeal)
          | Clubs | Diamonds -> BasicAttack (* fallback *)))

(* Effect produced when a card is played. *)
let effect_of_card (c : card) : card_effect =
  match card_type_of_card c with
  | BasicAttack -> Attack 1
  | BasicBlock -> Block
  | BasicHeal -> Heal 1
  | Special ArrowStorm -> Attack 1
  | Equipment _ | Special _ -> NoEffect

(* Jokers hit everyone exactly once, so life locks don't double them up. *)
let apply_aoe_life (delta : int) (s : State.t) : State.t =
  List.fold_left
    (fun st p ->
      if Player.is_alive p then
        match State.find_player p.Player.id st with
        | None -> st
        | Some player ->
            State.update_player (Player.modify_lives delta player) st
      else st)
    s s.State.players

(* Returns the partner TwoToMax card: 9♣ ↔ 10♣ *)
let other_twotomax_card (c : card) : card =
  match c.rank with
  | Num 9 -> { c with rank = Num 10 }
  | Num 10 -> { c with rank = Num 9 }
  | _ -> assert false

(* Returns the partner Dead Man's Gamble card: 7♣ ↔ 8♣ *)
let dmg_partner_card (c : card) : card =
  match c.rank with
  | Num 7 -> { c with rank = Num 8 }
  | Num 8 -> { c with rank = Num 7 }
  | _ -> assert false

(* True when [c] is a valid counter for the given [block_with] requirement.
   Chaos needs a real Attack card, so Arrow Storm doesn't count. *)
let can_counter (c : card) (bw : State.block_type) : bool =
  match bw with
  | State.ByBlock -> card_type_of_card c = BasicBlock
  | State.ByAttack -> card_type_of_card c = BasicAttack

let counter_name : State.block_type -> string = function
  | State.ByBlock -> "a Block"
  | State.ByAttack -> "an Attack"

let alive_other_players (actor_id : int) (s : State.t) : int list =
  List.filter_map
    (fun p ->
      if p.Player.id <> actor_id && Player.is_alive p then Some p.Player.id
      else None)
    s.State.players

(* A target must be another player who is still alive. *)
let check_target (name : string) (actor_id : int) (target_id : int option)
    (s : State.t) : (int, string) result =
  match target_id with
  | None -> Error (name ^ " requires a target.")
  | Some tid when tid = actor_id ->
      Error (Printf.sprintf "You cannot target yourself with %s." name)
  | Some tid -> (
      match State.find_player tid s with
      | None -> Error "Target player not found."
      | Some p when not (Player.is_alive p) ->
          Error "That player is already out."
      | Some _ -> Ok tid)

(* One attack per round, unless Unlimited Attack is equipped. *)
let check_attack_limit (actor_id : int) (s : State.t) : (unit, string) result =
  let unlimited =
    match State.find_player actor_id s with
    | Some p -> Player.has_equip UnlimitedAttack p
    | None -> false
  in
  if
    (s.State.attacks_used >= 1 || List.mem actor_id s.State.attacked)
    && not unlimited
  then Error "You have already used your one attack this round."
  else Ok ()

let mark_attacked (actor_id : int) (s : State.t) : State.t =
  { s with State.attacked = actor_id :: s.State.attacked }

(* Play a basic Attack: opens a pending attack, or snaps a life lock if the two
   players share one. *)
let execute_attack (actor_id : int) (c : card) (target_id : int option)
    (dmg : int) (s : State.t) : (State.t * string, string) result =
  let ( let* ) = Result.bind in
  let* () = check_attack_limit actor_id s in
  let* tid = check_target "Attack" actor_id target_id s in
  let s' = State.apply_card actor_id c s |> mark_attacked actor_id in
  let s' =
    {
      s' with
      State.attacks_used = s'.State.attacks_used + 1;
      attacking = Some c;
    }
  in
  let msg = Printf.sprintf "Player %d attacked player %d!" actor_id tid in
  if State.partner_of actor_id s = Some tid then
    Ok (State.break_lock actor_id tid s', msg)
  else
    Ok
      ( State.set_pending actor_id tid dmg State.ByBlock s',
        msg ^ Printf.sprintf " Player %d must block or pass." tid )

let current_pending_target (p : State.pending_attack) : int option =
  match p.target_ids with
  | [] -> None
  | target :: _ -> Some target

let resolve (actor_id : int) (action : Turn.t) (target_id : int option)
    (s : State.t) : (State.t * string, string) result =
  let ( let* ) = Result.bind in
  let get_player id =
    match State.find_player id s with
    | Some pl -> Ok pl
    | None -> Error (Printf.sprintf "player %d not found" id)
  in
  let finalize_dmg msg s' =
    match s'.State.pending_dmg with
    | Some p when p.State.waiting_on = [] ->
        let s'' = State.resolve_dmg s' in
        let outcome = if p.State.any_triggered then "lost" else "gained" in
        Ok
          ( s'',
            Printf.sprintf "%s Dead Man's Gamble resolved: player %d %s 1 life."
              msg p.State.dmg_actor_id outcome )
    | _ -> Ok (s', msg)
  in
  let start_sayno c resolution msg =
    let waiting_on = alive_other_players actor_id s in
    let s' =
      State.apply_card actor_id c s
      |> State.set_pending_sayno actor_id c resolution waiting_on
    in
    match s'.State.pending_sayno with
    | Some p when p.State.waiting_on = [] -> Ok (State.resolve_sayno s', msg)
    | _ -> Ok (s', msg)
  in
  let handle_normal_turn () =
    match action with
    | Turn.Play c -> (
        match card_type_of_card c with
        | Special Chaos ->
            if target_id <> None then Error "Chaos does not take a target."
            else
              let targets = alive_other_players actor_id s @ [ actor_id ] in
              let s' =
                State.apply_card actor_id c s
                |> State.set_pending_targets actor_id targets 1 State.ByAttack
                |> fun st ->
                {
                  st with
                  State.attacks_used = st.State.attacks_used + 1;
                  attacking = Some c;
                }
              in
              Ok
                ( s',
                  Printf.sprintf
                    "Player %d played Chaos: all players may block with an \
                     Attack or take 1 damage."
                    actor_id )
        | Special ArrowStorm ->
            if target_id <> None then Error "ArrowStorm does not take a target."
            else
              let targets = alive_other_players actor_id s in
              if targets = [] then Error "ArrowStorm has no valid targets."
              else
                let s' =
                  State.apply_card actor_id c s
                  |> State.set_pending_targets actor_id targets 1 State.ByBlock
                  |> fun st ->
                  {
                  st with
                  State.attacks_used = st.State.attacks_used + 1;
                  attacking = Some c;
                }
                in
                Ok
                  ( s',
                    Printf.sprintf
                      "Player %d played Arrow Storm: all other players may \
                       block or take 1 damage."
                      actor_id )
        | Special GarbageDisposal -> (
            match s.State.discard with
            | [] -> Error "No cards in discard pile to take."
            | top :: _ ->
                start_sayno c (GarbageDisposal top)
                  (Printf.sprintf
                     "Player %d played Garbage Disposal to take the top \
                      discard."
                     actor_id))
        | Special LifeLock ->
            let* tid = check_target "Life Lock" actor_id target_id s in
            if State.partner_of actor_id s <> None then
              Error "You are already life-locked."
            else if State.partner_of tid s <> None then
              Error "That player is already life-locked."
            else
              start_sayno c (LifeLock tid)
                (Printf.sprintf "Player %d played Life Lock on player %d."
                   actor_id tid)
        | Special Silencer ->
            let* tid = check_target "Silencer" actor_id target_id s in
            start_sayno c (Silencer tid)
              (Printf.sprintf "Player %d played Silencer on player %d." actor_id
                 tid)
        | Special DoubleAgent ->
            let* tid = check_target "Double Agent" actor_id target_id s in
            start_sayno c (DoubleAgent tid)
              (Printf.sprintf "Player %d played Double Agent on player %d."
                 actor_id tid)
        | Special SummonLightning ->
            let* tid = check_target "Summon Lightning" actor_id target_id s in
            (* keep the card out of the discard until the flip is done, or a
               reshuffle could deal it back into the deck *)
            let hit, s' =
              State.map_player actor_id (Player.remove_from_hand c) s
              |> State.judge "Summon Lightning"
            in
            let msg =
              Printf.sprintf "Player %d summoned lightning on player %d!"
                actor_id tid
            in
            if hit then
              Ok
                ( State.onto_discard c s'
                  |> State.change_lives tid (-3)
                  |> State.note
                       (Printf.sprintf "Blue! Player %d is struck for 3 lives."
                          tid),
                  msg )
            else
              (* Hot potato: the card moves on to the player after the target *)
              let rec index i = function
                | [] -> 0
                | p :: rest -> if p.Player.id = tid then i else index (i + 1) rest
              in
              let next =
                List.nth s'.State.players
                  (State.next_alive_index (index 0 s'.State.players) s')
              in
              Ok
                ( State.update_player (Player.force_add c next) s'
                  |> State.note
                       (Printf.sprintf
                          "Pink. The lightning misses and passes to Player %d."
                          next.Player.id),
                  msg )
        | Special DeadMansGamble ->
            let holders =
              List.filter_map
                (fun p ->
                  if
                    p.Player.id <> actor_id
                    && Player.is_alive p
                    && List.mem (dmg_partner_card c) p.Player.hand
                  then Some p.Player.id
                  else None)
                s.State.players
            in
            start_sayno c
              (DeadMansGamble (c, holders))
              (Printf.sprintf
                 "Player %d played Dead Man's Gamble."
                 actor_id)
        | Special TwoToMax ->
            let* actor = get_player actor_id in
            let partner = other_twotomax_card c in
            if not (List.mem partner actor.Player.hand) then
              Error
                "You need both TwoToMax cards (9♣ and 10♣) in hand to use this \
                 effect."
            else
              start_sayno c (TwoToMax partner)
                (Printf.sprintf
                   "Player %d played Two to Max."
                   actor_id)
        | Special Reduction ->
            let* tid = check_target "Reduction" actor_id target_id s in
            start_sayno c (Reduction tid)
              (Printf.sprintf "Player %d played Reduction on player %d."
                 actor_id tid)
        | Special HealOrDoubleAttack -> (
            match target_id with
            | None ->
                start_sayno c (Heal 1)
                  (Printf.sprintf
                     "Player %d played a Heal."
                     actor_id)
            | Some _ -> (
                let* tid = check_target "Double Attack" actor_id target_id s in
                let* () = check_attack_limit actor_id s in
                let* actor = get_player actor_id in
                let attack_card_opt =
                  List.find_opt
                    (fun card -> card_type_of_card card = BasicAttack)
                    actor.Player.hand
                in
                match attack_card_opt with
                | None ->
                    Error
                      "HealOrDoubleAttack requires an attack card in hand to \
                       become a double attack."
                | Some attack_card -> (
                    let s' = State.apply_card actor_id attack_card s in
                    let s'' =
                      State.apply_card actor_id c s' |> mark_attacked actor_id
                    in
                    let waiting_on = alive_other_players actor_id s in
                    let s''' =
                      State.set_pending_sayno actor_id c
                        (HealOrDoubleAttack tid) waiting_on
                        { s'' with State.attacking = Some attack_card }
                    in
                    match s'''.State.pending_sayno with
                    | Some p when p.State.waiting_on = [] ->
                        Ok
                          ( State.resolve_sayno s''',
                            Printf.sprintf
                              "Player %d played Henry VIII as a double attack on player %d! \
                               Player %d must block or pass."
                              actor_id tid tid )
                    | _ ->
                        Ok
                          ( s''',
                            Printf.sprintf
                              "Player %d played Henry VIII as a double attack on player %d."
                              actor_id tid ))))
        | Special SayNo -> Error "Say No can only be played as a response."
        | Special Reversify ->
            Error "Reversify can only be played as a response."
        | Special Diplomacy ->
            start_sayno c (Diplomacy [])
              (Printf.sprintf
                 "Player %d played Diplomacy." actor_id)
        | Special Draw2 ->
            start_sayno c Draw2
              (Printf.sprintf "Player %d played Draw 2." actor_id)
        | Special ObtainAttacker ->
            Error "Obtain Attacker can only be played when you're attacked."
        | Special Sacrifice ->
            start_sayno c Sacrifice
              (Printf.sprintf
                 "Player %d played Sacrifice."
                 actor_id)
        | Special Steal ->
            let* tid = check_target "Steal" actor_id target_id s in
            start_sayno c (Steal tid)
              (Printf.sprintf "Player %d played Steal on player %d." actor_id
                 tid)
        | Special Break ->
            let* tid = check_target "Break" actor_id target_id s in
            start_sayno c (Break tid)
              (Printf.sprintf "Player %d played Break on player %d." actor_id
                 tid)
        | Special BlackJoker ->
            let s' =
              State.apply_card actor_id c s
              |> apply_aoe_life (-1)
              |> State.check_game_over
            in
            Ok
              ( s',
                Printf.sprintf
                  "Player %d played Devil: all players lose 1 life."
                  actor_id )
        | Special RedJoker ->
            let s' =
              State.apply_card actor_id c s
              |> apply_aoe_life 1
              |> State.check_game_over
            in
            Ok
              ( s',
                Printf.sprintf
                  "Player %d played Angel: all players gain 1 life."
                  actor_id )
        | Equipment eq_type ->
            let* actor = get_player actor_id in
            if Player.has_equip eq_type actor then
              Error "You already have that equipped."
            else
            start_sayno c (State.Equip eq_type)
              (Printf.sprintf "Player %d wants to equip %s." actor_id
                 (State.equip_name eq_type))
        | _ -> (
            match effect_of_card c with
            | Attack dmg ->
                execute_attack actor_id c target_id dmg s
            | Heal amt ->
                start_sayno c (Heal amt)
                  (Printf.sprintf
                     "Player %d played a Heal."
                     actor_id)
            | Block ->
                let actor_bhr =
                  match State.find_player actor_id s with
                  | Some p -> Player.has_equip BlockHealReverse p
                  | None -> false
                in
                if actor_bhr then
                  start_sayno c (Heal 1)
                    (Printf.sprintf
                       "Player %d played a Block as a Heal."
                       actor_id)
                else Error "No attack is pending — nothing to block."
            | NoEffect -> Error "That card has no effect yet."))
    | Turn.Discard c ->
        Ok
          ( State.apply_card actor_id c s,
            Printf.sprintf "Player %d discarded a card." actor_id )
    | Turn.Pass -> Ok (s, Printf.sprintf "Player %d passed." actor_id)
  in
  let handle_attack_or_turn () =
    match s.State.pending with
    | Some p -> (
        match current_pending_target p with
        | Some target when target = actor_id -> (
            let attacker_unblockable =
              match State.find_player p.State.attacker_id s with
              | Some atk -> Player.has_equip Unblockable atk
              | None -> false
            in
            match action with
            | Turn.Play c when card_type_of_card c = Special ObtainAttacker -> (
                (* not a block: the hit costs a life, so it works even against
                   Unblockable. Only one player can take each attacking card. *)
                match s.State.attacking with
                | Some prize when List.mem prize s.State.discard ->
                    let s' =
                      State.apply_card actor_id c s
                      |> State.remove_from_discard prize
                      |> State.map_player actor_id (Player.force_add prize)
                      |> State.change_lives actor_id (-1)
                      |> State.clear_pending
                    in
                    Ok
                      ( { s' with State.attacking = None },
                        Printf.sprintf
                          "Player %d took the hit and obtained the attacking \
                           card!"
                          actor_id )
                | _ -> Error "Someone already took the attacking card.")
            | Turn.Play c
              when List.mem (card_type_of_card c)
                     [ Special Reversify; Special SayNo ] ->
                Error
                  (if card_type_of_card c = Special Reversify then
                     "Reversify doesn't work on attacks."
                   else "Say No doesn't work on attacks.")
            | Turn.Play c ->
                if attacker_unblockable then
                  Error
                    "The attacker has Unblockable equipped — you cannot block. \
                     Pass to take the damage (or let your 50/50 activate)."
                else
                  let defender_bhr =
                    match State.find_player actor_id s with
                    | Some p -> Player.has_equip BlockHealReverse p
                    | None -> false
                  in
                  let counters =
                    can_counter c p.State.block_with
                    || defender_bhr
                       && p.State.block_with = State.ByBlock
                       && card_type_of_card c = BasicHeal
                  in
                  if counters then
                    let s' =
                      State.apply_card actor_id c s |> State.clear_pending
                    in
                    Ok
                      ( s',
                        Printf.sprintf "Player %d blocked the attack!" actor_id
                      )
                  else
                    Error
                      (Printf.sprintf
                         "You can only play %s card in response to this \
                          attack, or Pass to take the damage."
                         (counter_name p.State.block_with))
            | Turn.Pass ->
                let* target_p = get_player actor_id in
                let has_50_50 = Player.has_equip Random50 target_p in
                let took_hit, s =
                  if has_50_50 then State.judge "50/50" s else (true, s)
                in
                if not took_hit then
                  Ok
                    ( State.clear_pending s,
                      Printf.sprintf
                        "Player %d's 50/50 flipped pink. The attack was blocked!"
                        actor_id )
                else
                  let s' =
                    State.change_lives actor_id (-p.State.damage) s
                    |> State.clear_pending
                  in
                  Ok
                    ( s',
                      Printf.sprintf "Player %d took %d damage!" actor_id
                        p.State.damage )
            | Turn.Discard _ ->
                Error
                  "Cannot discard while an attack is pending — block or pass.")
        | Some target ->
            Error
              (Printf.sprintf "Waiting for player %d to respond to the attack."
                 target)
        | None -> Error "Invalid pending attack target list.")
    | None -> handle_normal_turn ()
  in
  let handle_sayno_window () =
    match s.State.pending_sayno with
    | Some p when p.State.waiting_on = [] ->
        Ok (State.resolve_sayno s, "Pending Interception resolved.")
    | Some p when List.mem actor_id p.State.waiting_on -> (
        match action with
        | Turn.Play c ->
            if card_type_of_card c = Special Reversify then
              let s' =
                State.apply_card actor_id c s |> fun st ->
                { st with State.pending_sayno = None }
              in
              let s'' =
                match State.find_player actor_id s' with
                | None -> s'
                | Some responder ->
                    let s'' = State.remove_from_discard p.State.source_card s' in
                    State.update_player
                      (Player.force_add p.State.source_card responder)
                      s''
              in
              Ok
                ( s'',
                  Printf.sprintf
                    "Player %d reversed the action and took the card!" actor_id
                )
            else if
              match p.State.resolution with
              | Diplomacy _ -> true
              | _ -> false
            then
              if card_type_of_card c = Special SayNo then
                let s' =
                  State.apply_card actor_id c s |> fun st ->
                  { st with State.pending_sayno = None }
                in
                Ok (s', Printf.sprintf "Player %d said no!" actor_id)
              else
                let s' =
                  State.apply_card actor_id c s
                  |> State.diplomacy_join actor_id c
                in
                match s'.State.pending_sayno with
                | Some p when p.State.waiting_on = [] ->
                    Ok
                      ( State.resolve_sayno s',
                        Printf.sprintf
                          "Player %d joined Diplomacy and the window closed."
                          actor_id )
                | _ ->
                    Ok
                      (s', Printf.sprintf "Player %d joined Diplomacy." actor_id)
            else if card_type_of_card c = Special SayNo then
              let s' =
                State.apply_card actor_id c s |> fun st ->
                { st with State.pending_sayno = None }
              in
              Ok (s', Printf.sprintf "Player %d said no!" actor_id)
            else
              Error
                "You can only play Say No, Reversify, or pass \
                 during this response."
        | Turn.Pass -> (
            let s' = State.sayno_respond actor_id false s in
            match s'.State.pending_sayno with
            | Some p when p.State.waiting_on = [] ->
                Ok
                  ( State.resolve_sayno s',
                    Printf.sprintf "Player %d passed on Interception." actor_id
                  )
            | _ ->
                Ok
                  ( s',
                    Printf.sprintf "Player %d passed on Interception." actor_id
                  ))
        | Turn.Discard _ ->
            Error "Cannot discard during an interception response.")
    | Some p ->
        Error
          (Printf.sprintf "Waiting for player %d to respond to Interception."
             (List.hd p.State.waiting_on))
    | None -> handle_attack_or_turn ()
  in
  match s.State.pending_dmg with
  | Some pdmg when List.mem actor_id pdmg.State.waiting_on -> (
      let partner_card = dmg_partner_card pdmg.State.played_card in
      match action with
      | Turn.Play c when c = partner_card ->
          State.apply_card actor_id c s
          |> State.dmg_respond actor_id true
          |> finalize_dmg
               (Printf.sprintf "Player %d responded to Dead Man's Gamble!"
                  actor_id)
      | Turn.Play _ ->
          Error "You can only play your Dead Man's Gamble card or pass."
      | Turn.Pass ->
          State.dmg_respond actor_id false s
          |> finalize_dmg
               (Printf.sprintf "Player %d passed on Dead Man's Gamble." actor_id)
      | Turn.Discard _ ->
          Error "Cannot discard during a Dead Man's Gamble response.")
  | Some _ -> Error "Waiting for Dead Man's Gamble responses."
  | None -> handle_sayno_window ()

let resolve_action (actor_id : int) (action : Turn.t) (target_id : int option)
    (s : State.t) : (State.t * string, string) result =
  let s = { s with State.notes = []; last_judgment = None } in
  match action with
  | Turn.Play _ when List.mem actor_id s.State.silenced ->
      Error "You are silenced and can't play cards for the rest of this round."
  | _ ->
      Result.map
        (fun (s', msg) -> (State.settle s', msg))
        (resolve actor_id action target_id s)
