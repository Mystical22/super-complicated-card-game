type phase =
  | Playing
  | Round_end
  | Finished

type t = {
  game : State.t;
  phase : phase;
  round_no : int;
  starter : int;
  passes : int;
  turn_spent : bool;
  ready : int list;
  log : (int * string) list;
}

type command =
  | Play of Types.card * int option
  | Discard of Types.card
  | Pass
  | Ready

(* ── Card codes ── *)

let code_of_card (c : Types.card) : string =
  let suit =
    match c.suit with
    | Hearts -> "H"
    | Diamonds -> "D"
    | Clubs -> "C"
    | Spades -> "S"
  in
  match c.rank with
  | Joker -> if c.color = Black then "BJ" else "RJ"
  | Num n -> string_of_int n ^ suit
  | Jack -> "J" ^ suit
  | Queen -> "Q" ^ suit
  | King -> "K" ^ suit
  | Ace -> "A" ^ suit

let all_codes = lazy (List.map (fun c -> (code_of_card c, c)) Deck.full_deck)
let card_of_code (code : string) = List.assoc_opt code (Lazy.force all_codes)

(* ── Log ── *)

(* The rules speak of "Player 3"; the log shows names instead. *)
let with_names (g : State.t) (msg : string) : string =
  let n = String.length msg in
  let buf = Buffer.create (n + 16) in
  let rec go i =
    if i < n then
      if
        i + 7 < n
        && (msg.[i] = 'P' || msg.[i] = 'p')
        && String.sub msg (i + 1) 6 = "layer "
        && msg.[i + 7] >= '0'
        && msg.[i + 7] <= '9'
      then begin
        let j = ref (i + 7) in
        while !j < n && msg.[!j] >= '0' && msg.[!j] <= '9' do
          incr j
        done;
        let id = int_of_string (String.sub msg (i + 7) (!j - i - 7)) in
        (match State.find_player id g with
        | Some p -> Buffer.add_string buf p.name
        | None -> Buffer.add_string buf (String.sub msg i (!j - i)));
        go !j
      end
      else begin
        Buffer.add_char buf msg.[i];
        go (i + 1)
      end
  in
  go 0;
  Buffer.contents buf

let say (msg : string) (t : t) : t =
  let next = match t.log with [] -> 1 | (i, _) :: _ -> i + 1 in
  let recent = List.filteri (fun i _ -> i < 59) t.log in
  { t with log = (next, with_names t.game msg) :: recent }

(* ── Rounds ── *)

let alive_ids (g : State.t) : int list =
  List.filter_map
    (fun (p : Player.t) -> if Player.is_alive p then Some p.id else None)
    g.players

let start_round (starter : int) (t : t) : t =
  let game = State.begin_round t.game |> State.do_draw_phase in
  let game = { game with turn = starter; round = Some Action } in
  let t =
    {
      t with
      game;
      starter;
      phase = Playing;
      round_no = t.round_no + 1;
      passes = 0;
      turn_spent = false;
      ready = [];
    }
  in
  match State.current_player game with
  | None -> t
  | Some p ->
      say (Printf.sprintf "Round %d. Player %d goes first." t.round_no p.id) t

let start (players : (int * string) list) : t =
  let players = List.map (fun (id, name) -> Player.make_player id name) players in
  let game = State.start_game { (State.make ()) with players } in
  start_round 0
    {
      game;
      phase = Playing;
      round_no = 0;
      starter = 0;
      passes = 0;
      turn_spent = false;
      ready = [];
      log = [];
    }

let excess (id : int) (t : t) : int =
  match State.find_player id t.game with
  | Some p when Player.is_alive p -> max 0 (List.length p.hand - p.lives)
  | _ -> 0

let response_waiters (g : State.t) : int list option =
  match (g.pending_dmg, g.pending_sayno, g.pending) with
  | Some p, _, _ -> Some p.waiting_on
  | None, Some p, _ -> Some p.waiting_on
  | None, None, Some { target_ids = target :: _; _ } -> Some [ target ]
  | None, None, _ -> None

let waiting_on (t : t) : int list =
  match t.phase with
  | Finished -> []
  | Round_end ->
      List.filter (fun id -> not (List.mem id t.ready)) (alive_ids t.game)
  | Playing -> (
      match response_waiters t.game with
      | Some ids -> ids
      | None -> (
          match State.current_player t.game with
          | Some p -> [ p.id ]
          | None -> []))

(* Moves the game along after any change: finish, end the round, pass the turn,
   or start the next round. *)
let advance (t : t) : t =
  match t.game.status with
  | GameOver w -> say (w.name ^ " wins the game!") { t with phase = Finished }
  | Draw ->
      say "Everyone fell together. It's a draw!" { t with phase = Finished }
  | Waiting | InProgress -> (
      match t.phase with
      | Finished -> t
      | Playing ->
          if response_waiters t.game <> None then t
          else if t.passes >= List.length (alive_ids t.game) then
            say "Everyone passed. The round is over."
              {
                t with
                phase = Round_end;
                ready = [];
                game = { t.game with round = Some Discard };
              }
          else
            let current_dead =
              match State.current_player t.game with
              | Some p -> not (Player.is_alive p)
              | None -> true
            in
            if t.turn_spent || current_dead then
              { t with game = State.next_turn t.game; turn_spent = false }
            else t
      | Round_end ->
          if waiting_on t = [] then
            start_round (State.next_alive_index t.starter t.game) t
          else t)

let holds (id : int) (c : Types.card) (t : t) : bool =
  match State.find_player id t.game with
  | Some p -> List.mem c p.hand
  | None -> false

let act (id : int) (cmd : command) (t : t) : (t, string) result =
  let card_missing =
    match cmd with
    | Play (c, _) | Discard c -> not (holds id c t)
    | Pass | Ready -> false
  in
  if t.phase = Finished then Error "The game is over."
  else if card_missing then Error "That card isn't in your hand."
  else if not (List.mem id (waiting_on t)) then Error "It isn't your turn."
  else
    match (t.phase, cmd) with
    | Finished, _ -> Error "The game is over."
    | Round_end, Discard c ->
        if excess id t = 0 then
          Error "You're already within your hand limit."
        else
          Ok
            (say
               (Printf.sprintf "Player %d discarded down." id)
               { t with game = State.apply_card id c t.game })
    | Round_end, Ready ->
        let extra = excess id t in
        if extra > 0 then
          Error (Printf.sprintf "Discard %d more card(s) first." extra)
        else Ok (advance { t with ready = id :: t.ready })
    | Round_end, (Play _ | Pass) -> Error "The round is over."
    | Playing, Ready -> Error "The round isn't over yet."
    | Playing, ((Play _ | Discard _ | Pass) as cmd) -> (
        let before = t.game in
        let responding = response_waiters before <> None in
        let action, target =
          match cmd with
          | Play (c, target) -> (Turn.Play c, target)
          | Discard c -> (Turn.Discard c, None)
          | Pass | Ready -> (Turn.Pass, None)
        in
        match Rules.resolve_action id action target t.game with
        | Error _ as e -> e
        | Ok (game, msg) ->
            let t = { t with game } in
            (* passing on a Say No window happens constantly; don't log it *)
            let quiet =
              cmd = Pass && before.pending = None && before.pending_dmg = None
              && before.pending_sayno <> None
            in
            let t = if quiet then t else say msg t in
            let t = List.fold_right say game.notes t in
            let t =
              if responding then t
              else
                {
                  t with
                  turn_spent = true;
                  passes = (if cmd = Pass then t.passes + 1 else 0);
                }
            in
            Ok (advance t))

let auto_act (id : int) (t : t) : t =
  if not (List.mem id (waiting_on t)) then t
  else
    let keep_going cmd t =
      match act id cmd t with
      | Ok t' -> t'
      | Error _ -> t
    in
    match t.phase with
    | Finished -> t
    | Playing -> keep_going Pass t
    | Round_end ->
        let rec trim t =
          if excess id t = 0 then t
          else
            match State.find_player id t.game with
            | Some { hand = c :: _; _ } -> trim (keep_going (Discard c) t)
            | _ -> t
        in
        keep_going Ready (trim t)

let leave (id : int) (t : t) : t =
  match State.find_player id t.game with
  | Some p when Player.is_alive p && t.phase <> Finished ->
      let game = State.update_player { p with lives = 0 } t.game in
      let game =
        (* with one player left there is no attack worth answering *)
        if List.length (alive_ids game) <= 1 then { game with pending = None }
        else game
      in
      say
        (Printf.sprintf "Player %d left the game." id)
        { t with game = State.settle game; passes = max 0 (t.passes - 1) }
      |> advance
  | _ -> t
