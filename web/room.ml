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

let view r (m : member) : string =
  Yojson.Safe.to_string
    (`Assoc
      [
        ("code", `String r.code);
        ("you", `Int m.id);
        ("host", View.opt (fun i -> `Int i) (host r));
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
        ( "game",
          View.opt
            (fun s ->
              View.game ~me:m.id s
                ~connected:(fun id ->
                  List.exists (fun x -> x.id = id && connected x) r.members)
                ~seconds_left:
                  (if r.timer && s.Session.phase <> Finished then
                     Some (max 0. (r.clock +. View.time_limit s -. now ()))
                   else None))
            r.session );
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
          let out_of_time = r.timer && t > r.clock +. View.time_limit s +. 1. in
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
