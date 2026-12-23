(* Tests for the cards and round flow finished for the web version, plus a
   simulation that plays 3000 random games and checks the invariants. *)
open OUnit2
open Cs_3110_project

let card code =
  match Session.card_of_code code with
  | Some c -> c
  | None -> failwith ("bad card code " ^ code)

let cards = List.map card

let set_player id f (t : Session.t) =
  match State.find_player id t.game with
  | None -> failwith "no such player"
  | Some p -> { t with game = State.update_player (f p) t.game }

let hand id codes = set_player id (fun p -> { p with Player.hand = cards codes })
let lives id n = set_player id (fun p -> { p with Player.lives = n })
let equip id e = set_player id (Player.add_equip e)
let deck codes (t : Session.t) = { t with game = { t.game with deck = cards codes } }

let game n =
  let names = [ (1, "Ann"); (2, "Bob"); (3, "Cal"); (4, "Dee"); (5, "Eve"); (6, "Fay") ] in
  let t = Session.start (List.filteri (fun i _ -> i < n) names) in
  List.fold_left (fun t (id, _) -> hand id [] t) t
    (List.filteri (fun i _ -> i < n) names)

let act id cmd t =
  match Session.act id cmd t with
  | Ok t -> t
  | Error m -> assert_failure ("unexpected error: " ^ m)

let refuse id cmd t =
  match Session.act id cmd t with
  | Ok _ -> assert_failure "expected this to be refused"
  | Error _ -> ()

(* Rig the next coin flip. *)
let coin heads t =
  let rec seed i =
    Random.init i;
    if Random.bool () = heads then i else seed (i + 1)
  in
  Random.init (seed 1);
  t

let play ?on c = Session.Play (card c, on)
let pass = Session.Pass

let player id (t : Session.t) =
  match State.find_player id t.game with
  | Some p -> p
  | None -> assert_failure "no such player"

let lives_are expected t =
  List.iter
    (fun (id, n) ->
      assert_equal ~printer:string_of_int ~msg:(Printf.sprintf "lives of %d" id)
        n (player id t).Player.lives)
    expected

let hand_is id codes t =
  let codes_of l = List.sort compare (List.map Session.code_of_card l) in
  assert_equal
    ~printer:(String.concat ",")
    (List.sort compare codes)
    (codes_of (player id t).Player.hand)

let waiting ids t =
  assert_equal
    ~printer:(fun l -> String.concat "," (List.map string_of_int l))
    ids (Session.waiting_on t)

(* Every card in play: nothing may be created or lost. *)
let census (t : Session.t) =
  let of_equip = function
    | Types.UnlimitedAttack -> "AS"
    | BlockHealReverse -> "AH"
    | Unblockable -> "AD"
    | Random50 -> "AC"
  in
  let g = t.game in
  let codes = List.map Session.code_of_card in
  List.concat_map
    (fun (p : Player.t) -> codes p.hand @ List.map of_equip p.equips)
    g.players
  @ codes g.deck @ codes g.discard
  |> List.sort compare

let t name f = name >:: fun _ -> f ()

let card_tests =
  [
    t "Silencer: heads silences until the round ends" (fun () ->
        let g = game 2 |> hand 1 [ "6D" ] |> hand 2 [ "2H"; "2S" ] in
        let g = g |> act 1 (play "6D" ~on:2) |> coin true |> act 2 pass in
        assert_equal [ 2 ] g.game.silenced;
        refuse 2 (play "2S" ~on:1) g;
        let g = g |> act 2 (Discard (card "2S")) in
        let g = g |> act 1 pass |> act 2 pass in
        let g = g |> act 1 Ready |> act 2 Ready in
        assert_equal [] g.game.silenced);
    t "Silencer: tails does nothing" (fun () ->
        let g = game 2 |> hand 1 [ "6D" ] in
        let g = g |> act 1 (play "6D" ~on:2) |> coin false |> act 2 pass in
        assert_equal [] g.game.silenced);
    t "Silenced players can't block either" (fun () ->
        let g = game 3 |> hand 1 [ "6D" ] |> hand 2 [ "2H" ] |> hand 3 [ "4S" ] in
        let g = g |> act 1 (play "6D" ~on:2) |> act 2 pass |> coin true |> act 3 pass in
        let g = g |> act 2 pass |> act 3 (play "4S" ~on:2) in
        refuse 2 (play "2H") g;
        lives_are [ (2, 6) ] (act 2 pass g));
    t "Say No stops the Silencer before the coin flip" (fun () ->
        let g = game 2 |> hand 1 [ "6D" ] |> hand 2 [ "2D" ] in
        let g = g |> act 1 (play "6D" ~on:2) |> act 2 (play "2D") in
        assert_equal [] g.game.silenced;
        assert_equal None g.game.last_judgment);
    t "Double Agent: heads reveals the hand" (fun () ->
        let g = game 2 |> hand 1 [ "7D" ] |> hand 2 [ "2H"; "9S" ] in
        let g = g |> act 1 (play "7D" ~on:2) |> coin true |> act 2 pass in
        assert_equal [ (1, 2, cards [ "2H"; "9S" ]) ] g.game.reveals);
    t "Double Agent: tails reveals nothing" (fun () ->
        let g = game 2 |> hand 1 [ "7D" ] |> hand 2 [ "2H" ] in
        let g = g |> act 1 (play "7D" ~on:2) |> coin false |> act 2 pass in
        assert_equal [] g.game.reveals);
    t "Lightning: an Attack card costs 3 lives with no Say No window" (fun () ->
        let g = game 2 |> hand 1 [ "8D" ] |> hand 2 [ "2D" ] |> deck [ "3S" ] in
        let g = act 1 (play "8D" ~on:2) g in
        lives_are [ (1, 7); (2, 4) ] g;
        waiting [ 2 ] g);
    t "Lightning: any other card passes the card to the player after the target" (fun () ->
        let g = game 3 |> hand 1 [ "8D" ] |> deck [ "KS" ] in
        let g = act 1 (play "8D" ~on:2) g in
        lives_are [ (2, 7) ] g;
        hand_is 3 [ "8D" ] g;
        assert_equal (cards [ "KS" ]) g.game.discard);
    t "Life Lock shares damage and healing" (fun () ->
        let g = game 3 |> hand 1 [ "5C"; "6H" ] |> hand 3 [ "4S" ] |> lives 1 5 |> lives 2 5 in
        let g = g |> act 1 (play "5C" ~on:2) |> act 2 pass |> act 3 pass in
        let g = g |> act 2 pass |> act 3 (play "4S" ~on:2) |> act 2 pass in
        lives_are [ (1, 4); (2, 4); (3, 7) ] g;
        let g = g |> act 1 (play "6H") |> act 2 pass |> act 3 pass in
        lives_are [ (1, 5); (2, 5) ] g);
    t "Attacking your life-lock partner snaps the lock" (fun () ->
        let g = game 2 |> hand 1 [ "5C" ] |> hand 2 [ "4S"; "2H" ] in
        let g = g |> act 1 (play "5C" ~on:2) |> act 2 pass in
        let g = act 2 (play "4S" ~on:1) g in
        lives_are [ (1, 6); (2, 6) ] g;
        assert_equal [] g.game.life_links;
        waiting [ 1 ] g);
    t "Nobody can be in two life locks" (fun () ->
        let g = game 3 |> hand 1 [ "5C" ] |> hand 2 [ "5C" ] in
        let g = g |> act 1 (play "5C" ~on:2) |> act 2 pass |> act 3 pass in
        refuse 2 (play "5C" ~on:3) g);
    t "Reduction strips only the target" (fun () ->
        let g =
          game 3 |> hand 1 [ "6C"; "KD" ]
          |> hand 2 [ "4S"; "2H"; "9H"; "JS"; "AH"; "5D" ]
          |> equip 2 Types.Random50 |> hand 3 [ "QC" ]
        in
        let g = g |> act 1 (play "6C" ~on:2) |> act 2 pass |> act 3 pass in
        hand_is 1 [ "KD" ] g;
        hand_is 2 [ "4S"; "2H"; "9H" ] g;
        hand_is 3 [ "QC" ] g;
        assert_equal [] (player 2 g).equips);
    t "50/50 blocks on heads" (fun () ->
        let g = game 2 |> hand 1 [ "4S" ] |> equip 2 Types.Random50 in
        lives_are [ (2, 7) ] (g |> act 1 (play "4S" ~on:2) |> coin true |> act 2 pass));
    t "50/50 does nothing on tails" (fun () ->
        let g = game 2 |> hand 1 [ "4S" ] |> equip 2 Types.Random50 in
        lives_are [ (2, 6) ] (g |> act 1 (play "4S" ~on:2) |> coin false |> act 2 pass));
    t "Garbage Disposal can be stopped by Say No" (fun () ->
        let g = game 2 |> hand 1 [ "4C" ] |> hand 2 [ "2D" ] in
        let g = { g with game = State.onto_discard (card "KS") g.game } in
        hand_is 1 [] (g |> act 1 (play "4C") |> act 2 (play "2D")));
    t "Reversify cancels a card and takes it, but not attacks" (fun () ->
        let g = game 2 |> hand 1 [ "QS"; "4S" ] |> hand 2 [ "3D" ] in
        refuse 2 (play "3D") (act 1 (play "4S" ~on:2) g);
        let g = g |> act 1 (play "QS" ~on:2) |> act 2 (play "3D") in
        hand_is 1 [ "4S" ] g;
        hand_is 2 [ "QS" ] g;
        assert_equal (cards [ "3D" ]) g.game.discard);
    t "Obtain Attacker: lose a life, keep the attacking card" (fun () ->
        let g = game 2 |> hand 1 [ "4S" ] |> hand 2 [ "9D" ] in
        let g = g |> act 1 (play "4S" ~on:2) |> act 2 (play "9D") in
        lives_are [ (1, 7); (2, 6) ] g;
        hand_is 2 [ "4S" ] g;
        assert_equal (cards [ "9D" ]) g.game.discard;
        waiting [ 2 ] g);
    t "Obtain Attacker works on Unblockable and softens a double attack"
      (fun () ->
        let g =
          game 2 |> hand 1 [ "KS"; "4S" ] |> hand 2 [ "9D" ]
          |> equip 1 Types.Unblockable
        in
        let g = g |> act 1 (play "KS" ~on:2) |> act 2 pass in
        let g = act 2 (play "9D") g in
        lives_are [ (2, 6) ] g;
        hand_is 2 [ "4S" ] g);
    t "Only one player can obtain an area attack" (fun () ->
        let g = game 3 |> hand 1 [ "3C" ] |> hand 2 [ "9D" ] |> hand 3 [ "9D" ] in
        let g = g |> act 1 (play "3C") |> act 2 (play "9D") in
        hand_is 2 [ "3C" ] g;
        refuse 3 (play "9D") g);
    t "Obtain Attacker can't answer other cards" (fun () ->
        let g = game 2 |> hand 1 [ "6H" ] |> hand 2 [ "9D" ] in
        refuse 2 (play "9D") (act 1 (play "6H") g));
    t "Diplomacy passes every card along one full circle" (fun () ->
        let g = game 3 |> hand 1 [ "4D" ] |> hand 2 [ "4S" ] |> hand 3 [ "2H" ] in
        let g = g |> act 1 (play "4D") |> act 2 (play "4S") |> act 3 (play "2H") in
        hand_is 1 [ "2H" ] g;
        hand_is 2 [ "4D" ] g;
        hand_is 3 [ "4S" ] g;
        assert_equal [] g.game.discard);
    t "An Ace in hand can be stolen without touching the equipped one" (fun () ->
        let g = game 2 |> hand 1 [ "QS" ] |> hand 2 [ "AS" ] in
        let g = g |> act 1 (play "QS" ~on:2) |> act 2 pass in
        hand_is 1 [ "AS" ] g;
        hand_is 2 [] g);
    t "The same equip can't be worn twice" (fun () ->
        refuse 1 (play "AS")
          (game 2 |> hand 1 [ "AS" ] |> equip 1 Types.UnlimitedAttack));
    t "Arrow Storm is not an Attack card for blocking Chaos" (fun () ->
        let g = game 2 |> hand 1 [ "2C" ] |> hand 2 [ "3C" ] in
        refuse 2 (play "3C") (act 1 (play "2C") g));
    t "King needs a real Attack card, not an Arrow Storm" (fun () ->
        refuse 1 (play "KS" ~on:2) (game 2 |> hand 1 [ "KS"; "3C" ]));
    t "Chaos that fells everyone is a draw" (fun () ->
        let g = game 2 |> hand 1 [ "2C" ] |> lives 1 1 |> lives 2 1 in
        let g = g |> act 1 (play "2C") |> act 2 pass in
        waiting [ 1 ] g;
        let g = act 1 pass g in
        assert_equal State.Draw g.game.status);
  ]

let round_tests =
  [
    t "One attack per round, even on a later turn" (fun () ->
        let g = game 2 |> hand 1 [ "4S"; "5S" ] in
        let g = g |> act 1 (play "4S" ~on:2) |> act 2 pass |> act 2 pass in
        refuse 1 (play "5S" ~on:2) g;
        let g = g |> act 1 pass |> act 1 Ready |> act 2 Ready in
        let g = act 2 pass g in
        lives_are [ (2, 5) ] (g |> act 1 (play "5S" ~on:2) |> act 2 pass));
    t "Unlimited Attack lifts the limit" (fun () ->
        let g = game 2 |> hand 1 [ "4S"; "5S" ] |> equip 1 Types.UnlimitedAttack in
        let g = g |> act 1 (play "4S" ~on:2) |> act 2 pass |> act 2 pass in
        lives_are [ (2, 5) ] (g |> act 1 (play "5S" ~on:2) |> act 2 pass));
    t "The opening player rotates each round" (fun () ->
        let next g =
          let rec pass_all g =
            if g.Session.phase = Session.Playing then
              pass_all (act (List.hd (Session.waiting_on g)) pass g)
            else g
          in
          let g = pass_all g in
          List.fold_left
            (fun g id -> Session.auto_act id g)
            g (Session.waiting_on g)
        in
        let g = game 3 in
        waiting [ 1 ] g;
        let g = next g in
        waiting [ 2 ] g;
        let g = next g in
        waiting [ 3 ] g;
        waiting [ 1 ] (next g));
    t "You must discard to your limit before readying up" (fun () ->
        let g = game 2 |> hand 1 [ "4S"; "5S"; "6S" ] |> lives 1 2 in
        let g = g |> act 1 pass |> act 2 pass in
        refuse 1 Ready g;
        let g = act 1 (Discard (card "4S")) g in
        refuse 1 (Discard (card "5S")) g;
        let g = g |> act 1 Ready |> act 2 Ready in
        assert_equal ~printer:string_of_int 2 g.round_no);
    t "Dead players are skipped and drop their cards" (fun () ->
        let g = game 3 |> hand 1 [ "4S" ] |> hand 2 [ "6H" ] |> lives 2 1 in
        let g = g |> act 1 (play "4S" ~on:2) |> act 2 pass in
        hand_is 2 [] g;
        waiting [ 3 ] g;
        waiting [ 1 ] (act 3 pass g));
    t "Acting out of turn or with cards you lack is refused" (fun () ->
        let g = game 2 |> hand 1 [ "4S" ] |> hand 2 [ "4S" ] in
        refuse 2 (play "4S" ~on:1) g;
        refuse 1 (play "5S" ~on:2) g);
    t "Leaving mid-attack hands the win to the last player" (fun () ->
        let g = game 2 |> hand 1 [ "4S" ] in
        let g = g |> act 1 (play "4S" ~on:2) |> Session.leave 1 in
        assert_equal Session.Finished g.phase;
        match g.game.status with
        | GameOver w -> assert_equal 2 w.id
        | _ -> assert_failure "expected a winner");
    t "A player who leaves no longer holds up a response window" (fun () ->
        let g = game 3 |> hand 1 [ "6H" ] |> lives 1 5 in
        let g = g |> act 1 (play "6H") |> act 2 pass |> Session.leave 3 in
        lives_are [ (1, 6) ] g;
        waiting [ 2 ] g);
    t "The log uses names" (fun () ->
        let g = game 2 |> hand 1 [ "4S" ] |> act 1 (play "4S" ~on:2) in
        assert_equal ~printer:Fun.id
          "Ann attacked Bob! Bob must block or pass."
          (snd (List.hd g.log)));
    t "One deck for every three players" (fun () ->
        List.iter
          (fun (players, decks) ->
            assert_equal ~printer:string_of_int (54 * decks)
              (List.length
                 (census
                    (Session.start
                       (List.init players (fun i -> (i + 1, "P")))))))
          [ (2, 1); (3, 1); (4, 2); (5, 2); (6, 2) ]);
    t "Card codes round-trip" (fun () ->
        List.iter
          (fun c ->
            assert_equal (Some c) (Session.card_of_code (Session.code_of_card c)))
          Deck.full_deck);
  ]

(* ── Random games ── *)

let pick l = List.nth l (Random.int (List.length l))

let random_command id (t : Session.t) =
  let p = player id t in
  let others =
    List.filter_map
      (fun (q : Player.t) -> if q.id <> id then Some q.id else None)
      t.game.players
  in
  match t.phase with
  | Round_end ->
      if Session.excess id t > 0 then Session.Discard (pick p.hand) else Ready
  | _ -> (
      match (p.hand, Random.int 12) with
      | [], _ | _, 0 -> Pass
      | h, 1 -> Discard (pick h)
      | h, n -> Play (pick h, if n mod 2 = 0 then Some (pick others) else None))

let simulate seed =
  Random.init seed;
  let n = 2 + (seed mod 5) in
  let start = Session.start (List.init n (fun i -> (i + 1, Printf.sprintf "P%d" i))) in
  let everything = census start in
  let rec go steps misses (t : Session.t) =
    let fail msg = assert_failure (Printf.sprintf "seed %d: %s" seed msg) in
    if misses = 0 && census t <> everything then fail "cards were created or lost";
    if steps > 20000 then fail "the game never ended";
    if t.phase = Finished then steps
    else
      match Session.waiting_on t with
      | [] -> fail "nobody can act but the game isn't over"
      | ids -> (
          let id = pick ids in
          if not (Player.is_alive (player id t)) then fail "waiting on the dead";
          if misses > 40 then go (steps + 1) 0 (Session.auto_act id t)
          else if Random.int 3000 = 0 then go (steps + 1) 0 (Session.leave id t)
          else
            match Session.act id (random_command id t) t with
            | Ok t' -> go (steps + 1) 0 t'
            | Error _ -> go steps (misses + 1) t)
  in
  go 0 0 start

let simulation =
  t "3000 random games finish with every card accounted for" (fun () ->
      for seed = 1 to 3000 do
        ignore (simulate seed)
      done)

(* Bots must always find a legal move, and their games must end. *)
let bot_games =
  t "500 games between bots finish with only legal moves" (fun () ->
      for seed = 1 to 500 do
        Random.init seed;
        let n = 2 + (seed mod 5) in
        let start =
          Session.start (List.init n (fun i -> (i + 1, Printf.sprintf "P%d" i)))
        in
        let rec go steps (g : Session.t) =
          if steps > 20000 then assert_failure "the bots never finished";
          match Session.waiting_on g with
          | [] -> ()
          | ids ->
              let id = pick ids in
              go (steps + 1) (act id (Bot.choose id g) g)
        in
        go 0 start
      done)

let () =
  run_test_tt_main
    ("session" >::: [ "cards" >::: card_tests; "rounds" >::: round_tests; simulation; bot_games ])
