open Types

(* Rough worth of keeping a card, used to decide what to throw away. *)
let worth (c : card) : int =
  match Rules.card_type_of_card c with
  | BasicHeal -> 8
  | BasicBlock -> 7
  | Equipment _ -> 7
  | BasicAttack -> 5
  | Special s -> (
      match s with
      | SayNo | Reversify | HealOrDoubleAttack -> 8
      | ObtainAttacker | Steal -> 6
      | Break | ArrowStorm | Draw2 | Diplomacy | RedJoker -> 5
      | SummonLightning | DeadMansGamble | Silencer | Reduction | GarbageDisposal -> 4
      | Chaos | BlackJoker | DoubleAgent | LifeLock -> 3
      | TwoToMax | Sacrifice -> 2)

let legal id (s : Session.t) cmd = Result.is_ok (Session.act id cmd s)
let chance p = Random.float 1. < p

let pick_random = function
  | [] -> None
  | l -> Some (List.nth l (Random.int (List.length l)))

(* With two players left, anything that helps both sides only drags things out. *)
let duel (s : Session.t) =
  List.length (List.filter Player.is_alive s.game.players) = 2

(* How keen the bot is to play a card on its own turn. Below 3 it would rather
   hold on to it. *)
let appeal (me : Player.t) (s : Session.t) (c : card) : int =
  let hurt = me.lives < me.max_lives in
  let duel = duel s in
  match Rules.card_type_of_card c with
  | BasicHeal | BasicBlock ->
      if not hurt then 0 else if duel && me.lives > 3 then 4 else 9
  | BasicAttack -> if duel then 9 else 7
  | Equipment _ -> 8
  | Special sp -> (
      match sp with
      | HealOrDoubleAttack -> if duel then 10 else 7
      | DeadMansGamble -> if hurt then 7 else 0
      | RedJoker | Diplomacy -> if hurt && not duel then 7 else 0
      | Steal | ArrowStorm | TwoToMax -> 7
      | SummonLightning -> 4
      | Break | Draw2 -> 5
      | Reduction | Silencer | DoubleAgent -> 4
      | Chaos | BlackJoker -> if me.lives > 3 then 4 else 0
      | GarbageDisposal -> (
          match s.game.discard with c :: _ when worth c >= 6 -> 5 | _ -> 0)
      | LifeLock -> if me.lives <= 2 then 4 else 0
      | Sacrifice -> if me.lives >= 7 then 3 else 0
      | SayNo | Reversify | ObtainAttacker -> 0)

(* Usually picks on whoever is weakest. *)
let choose_target id (s : Session.t) options =
  let lives i =
    match State.find_player i s.game with Some p -> p.lives | None -> 99
  in
  (* the random part breaks ties, so nobody is picked on for their seat *)
  let ranked =
    List.map (fun i -> ((lives i, Random.bits ()), i)) options
    |> List.sort compare |> List.map snd
  in
  match ranked with
  | weakest :: _ when chance 0.6 -> Some weakest
  | all -> pick_random (List.filter (fun i -> i <> id) all)

let my_turn id (me : Player.t) (s : Session.t) : Session.command =
  let others =
    List.filter_map
      (fun (p : Player.t) ->
        if p.id <> id && Player.is_alive p then Some p.id else None)
      s.game.players
  in
  let move c =
    let aimed =
      List.filter (fun t -> legal id s (Play (c, Some t))) others
    in
    let alone = legal id s (Play (c, None)) in
    let king = Rules.card_type_of_card c = Special HealOrDoubleAttack in
    if alone && not (king && aimed <> [] && me.lives > 3) then
      if king && me.lives >= me.max_lives then None
      else Some (Session.Play (c, None))
    else
      Option.map
        (fun t -> Session.Play (c, Some t))
        (choose_target id s aimed)
  in
  me.hand
  |> List.filter_map (fun c ->
         let keen = appeal me s c in
         if keen < 3 then None
         else Option.map (fun m -> (keen + Random.int 4, m)) (move c))
  |> List.sort (fun (a, _) (b, _) -> compare b a)
  |> function
  | (_, best) :: _ -> best
  | [] when List.length me.hand >= me.lives -> (
      (* nothing worth playing and no room to draw: make some *)
      match List.sort (fun a b -> compare (worth a) (worth b)) me.hand with
      | c :: _ -> Discard c
      | [] -> Pass)
  | [] -> Pass

(* The first legal card of the kinds given, as a response. *)
let answer_with id (me : Player.t) s kinds : Session.command option =
  List.find_map
    (fun kind ->
      List.find_map
        (fun c ->
          if
            Rules.card_type_of_card c = kind && legal id s (Session.Play (c, None))
          then Some (Session.Play (c, None))
          else None)
        me.hand)
    kinds

let respond_to_card id (me : Player.t) (s : Session.t) (p : State.pending_sayno)
    : Session.command option =
  let cancel = [ Special Reversify; Special SayNo ] in
  let aimed_at_me =
    match p.resolution with
    | Steal t | Break t | HealOrDoubleAttack t | Reduction t | LifeLock t
    | Silencer t | DoubleAgent t ->
        t = id
    | _ -> false
  in
  match p.resolution with
  | Diplomacy _ ->
      let spare = List.sort (fun a b -> compare (worth a) (worth b)) me.hand in
      if me.lives < me.max_lives && (not (duel s)) && chance 0.7 then
        match spare with
        | c :: _ when legal id s (Session.Play (c, None)) ->
            Some (Session.Play (c, None))
        | _ -> None
      else None
  | _ when aimed_at_me && chance 0.85 -> answer_with id me s cancel
  | Equip _ | TwoToMax _ when chance 0.4 -> answer_with id me s cancel
  | _ when chance 0.12 -> answer_with id me s cancel
  | _ -> None

let choose (id : int) (s : Session.t) : Session.command =
  match State.find_player id s.game with
  | None -> Pass
  | Some me -> (
      let or_pass = Option.value ~default:Session.Pass in
      match s.phase with
      | Finished -> Pass
      | Round_end -> (
          if Session.excess id s = 0 then Ready
          else
            match
              List.sort (fun a b -> compare (worth a) (worth b)) me.hand
            with
            | c :: _ -> Discard c
            | [] -> Ready)
      | Playing -> (
          match (s.game.pending_dmg, s.game.pending_sayno, s.game.pending) with
          | Some _, _, _ -> or_pass (answer_with id me s [ Special DeadMansGamble ])
          | None, Some p, _ -> or_pass (respond_to_card id me s p)
          | None, None, Some _ ->
              let obtain =
                if me.lives > 2 then [ Special ObtainAttacker ] else []
              in
              or_pass
                (answer_with id me s
                   (obtain @ [ BasicBlock; BasicHeal; BasicAttack ]))
          | None, None, None -> my_turn id me s))
