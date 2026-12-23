open Cs_3110_project

type member = {
  id : int;
  name : string;
  token : string;
  mutable streams : (int * (string option -> unit)) list;
  mutable last_seen : float;
}

type t = {
  code : string;
  mutable members : member list; (* in seating order; the first is the host *)
  mutable next_id : int;
  mutable next_stream : int;
  mutable session : Session.t option;
  mutable timer : bool;
  mutable clock : float; (* when the game last changed *)
}

let max_rooms = 500
let away_grace = 15.
let lobby_grace = 45.
let room_ttl = 900.
let rooms : (string, t) Hashtbl.t = Hashtbl.create 64
let now = Unix.gettimeofday
let code r = r.code

(* ── Identity ── *)

let random_bytes n =
  let ic = open_in_bin "/dev/urandom" in
  Fun.protect
    ~finally:(fun () -> close_in ic)
    (fun () -> really_input_string ic n)

let new_token () =
  random_bytes 18 |> String.to_seq
  |> Seq.map (fun c -> Printf.sprintf "%02x" (Char.code c))
  |> List.of_seq |> String.concat ""

(* No vowels or look-alikes, so codes are easy to read out and never words. *)
let rec new_code () =
  let letters = "BCDFGHJKLMNPQRSTVWXZ" in
  let code =
    String.map
      (fun c -> letters.[Char.code c mod String.length letters])
      (random_bytes 4)
  in
  if Hashtbl.mem rooms code then new_code () else code

let clean_name raw =
  let name = String.trim raw in
  let printable = String.for_all (fun c -> Char.code c >= 32 && c <> '\127') in
  let length =
    String.fold_left
      (fun n c -> if Char.code c land 0xC0 = 0x80 then n else n + 1)
      0 name
  in
  if name = "" then Error "Enter a name first."
  else if not (String.is_valid_utf_8 name && printable name) then
    Error "That name has characters we can't use."
  else if length > 16 then Error "Names can be up to 16 characters."
  else Ok name

let find code = Hashtbl.find_opt rooms (String.uppercase_ascii code)
let member_by_token r token = List.find_opt (fun m -> m.token = token) r.members
let connected m = m.streams <> []

let host r =
  match List.find_opt connected r.members with
  | Some m -> Some m.id
  | None -> ( match r.members with m :: _ -> Some m.id | [] -> None)

(* ── What each player sees ── *)

let card c = `String (Session.code_of_card c)
let ids l = `List (List.map (fun i -> `Int i) l)

let equip_code = function
  | Types.UnlimitedAttack -> "AS"
  | BlockHealReverse -> "AH"
  | Unblockable -> "AC"
  | Random50 -> "AD"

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

let game_view r me (s : Session.t) : Yojson.Safe.t =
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
        ( "connected",
          `Bool
            (List.exists (fun m -> m.id = p.id && connected m) r.members) );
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
                ("card", card j.flipped);
                ("passed", `Bool j.passed);
              ])
          g.last_judgment );
      ( "winner",
        match g.status with
        | GameOver w when s.phase = Finished -> `Int w.id
        | _ -> `Null );
      ( "secondsLeft",
        if r.timer && s.phase <> Finished then
          `Float (max 0. (r.clock +. time_limit s -. now ()))
        else `Null );
      ( "log",
        `List
          (List.map
             (fun (i, m) -> `Assoc [ ("n", `Int i); ("text", `String m) ])
             s.log) );
    ]

let view r (m : member) : string =
  Yojson.Safe.to_string
    (`Assoc
      [
        ("code", `String r.code);
        ("you", `Int m.id);
        ("host", opt (fun i -> `Int i) (host r));
        ("timer", `Bool r.timer);
        ("maxPlayers", `Int State.max_players);
        ( "members",
          `List
            (List.map
               (fun m ->
                 `Assoc
                   [
                     ("id", `Int m.id);
                     ("name", `String m.name);
                     ("connected", `Bool (connected m));
                   ])
               r.members) );
        ("game", opt (game_view r m.id) r.session);
      ])

let broadcast r =
  List.iter
    (fun m ->
      if connected m then begin
        let v = view r m in
        List.iter (fun (_, push) -> push (Some v)) m.streams
      end)
    r.members

(* ── Joining and leaving ── *)

let add_member r name =
  let m =
    { id = r.next_id; name; token = new_token (); streams = []; last_seen = now () }
  in
  r.next_id <- r.next_id + 1;
  r.members <- r.members @ [ m ];
  m

let create ~name =
  Result.bind (clean_name name) (fun name ->
      if Hashtbl.length rooms >= max_rooms then
        Error "All tables are taken right now. Try again in a few minutes."
      else begin
        let r =
          {
            code = new_code ();
            members = [];
            next_id = 1;
            next_stream = 1;
            session = None;
            timer = true;
            clock = now ();
          }
        in
        Hashtbl.replace rooms r.code r;
        let m = add_member r name in
        Ok (r, m.token)
      end)

let join r ~name =
  Result.bind (clean_name name) (fun name ->
      let same m =
        String.lowercase_ascii m.name = String.lowercase_ascii name
      in
      if r.session <> None then
        Error "That game has already started. Ask for a new room code."
      else if List.length r.members >= State.max_players then
        Error
          (Printf.sprintf "That room is full (%d players)." State.max_players)
      else if List.exists same r.members then
        Error "Someone in that room already has that name."
      else begin
        let m = add_member r name in
        broadcast r;
        Ok m.token
      end)

let subscribe r ~token =
  match member_by_token r token with
  | None -> None
  | Some m ->
      let stream, push = Lwt_stream.create () in
      let key = r.next_stream in
      r.next_stream <- key + 1;
      let push v = try push v with Lwt_stream.Closed -> () in
      m.streams <- (key, push) :: m.streams;
      m.last_seen <- now ();
      broadcast r;
      let close () =
        if List.mem_assoc key m.streams then begin
          m.streams <- List.remove_assoc key m.streams;
          m.last_seen <- now ();
          push None;
          broadcast r
        end
      in
      Some (stream, close)

let set_session r s =
  r.session <- Some s;
  r.clock <- now ()

let remove r (m : member) =
  r.members <- List.filter (fun x -> x.id <> m.id) r.members;
  List.iter (fun (_, push) -> push None) m.streams;
  m.streams <- [];
  (match r.session with
  | Some s when s.phase <> Finished -> set_session r (Session.leave m.id s)
  | _ -> ());
  if r.members = [] then Hashtbl.remove rooms r.code

(* ── Commands ── *)

let handle r ~token (json : Yojson.Safe.t) =
  let open Yojson.Safe.Util in
  let ( let* ) = Result.bind in
  let field name = try member name json with Type_error _ -> `Null in
  let card_field () =
    match field "card" with
    | `String code ->
        Option.to_result ~none:"No such card." (Session.card_of_code code)
    | _ -> Error "No card given."
  in
  let* m =
    Option.to_result ~none:"You're not in this room any more."
      (member_by_token r token)
  in
  let host_only () =
    if host r = Some m.id then Ok ()
    else Error "Only the host can do that."
  in
  let game_command cmd =
    match r.session with
    | None -> Error "The game hasn't started."
    | Some s ->
        let* s' = Session.act m.id cmd s in
        set_session r s';
        Ok ()
  in
  let* () =
    match field "do" with
    | `String "play" ->
        let* c = card_field () in
        let target = match field "target" with `Int i -> Some i | _ -> None in
        game_command (Session.Play (c, target))
    | `String "discard" ->
        let* c = card_field () in
        game_command (Session.Discard c)
    | `String "pass" -> game_command Session.Pass
    | `String "ready" -> game_command Session.Ready
    | `String "start" ->
        let* () = host_only () in
        if r.session <> None then Error "The game has already started."
        else if List.length r.members < 2 then
          Error "You need at least 2 players."
        else begin
          set_session r
            (Session.start (List.map (fun m -> (m.id, m.name)) r.members));
          Ok ()
        end
    | `String "timer" ->
        let* () = host_only () in
        r.timer <- not r.timer;
        r.clock <- now ();
        Ok ()
    | `String "again" -> (
        let* () = host_only () in
        match r.session with
        | Some { phase = Finished; _ } ->
            r.session <- None;
            Ok ()
        | _ -> Error "The game isn't over yet.")
    | `String "leave" ->
        remove r m;
        Ok ()
    | _ -> Error "Unknown command."
  in
  broadcast r;
  Ok ()

(* ── Housekeeping ── *)

let tick_room t r =
  let last_active =
    List.fold_left (fun a m -> max a m.last_seen) r.clock r.members
  in
  if not (List.exists connected r.members) then begin
    (* everyone is gone: hold the table for a while in case they come back *)
    if t -. last_active > room_ttl then Hashtbl.remove rooms r.code
  end
  else
    match r.session with
    | None ->
        let gone =
          List.filter
            (fun m -> (not (connected m)) && t -. m.last_seen > lobby_grace)
            r.members
        in
        if gone <> [] then begin
          List.iter (remove r) gone;
          broadcast r
        end
    | Some s when s.phase = Finished -> ()
    | Some s ->
        let overdue id =
          let out_of_time = r.timer && t > r.clock +. time_limit s +. 1. in
          match List.find_opt (fun m -> m.id = id) r.members with
          | None -> true
          | Some m ->
              out_of_time
              || (not (connected m))
                 && t -. max m.last_seen r.clock > away_grace
        in
        let late = List.filter overdue (Session.waiting_on s) in
        if late <> [] then begin
          set_session r
            (List.fold_left (fun s id -> Session.auto_act id s) s late);
          broadcast r
        end

let last_beat = ref 0.

let tick () =
  let t = now () in
  if t -. !last_beat >= 5. then begin
    last_beat := t;
    Hashtbl.iter
      (fun _ r ->
        List.iter
          (fun m -> List.iter (fun (_, push) -> push (Some "")) m.streams)
          r.members)
      rooms
  end;
  Hashtbl.fold (fun _ r acc -> r :: acc) rooms [] |> List.iter (tick_room t)
