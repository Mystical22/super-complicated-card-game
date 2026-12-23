(* Runs the real engine inside the page. The browser client talks to this
   instead of a server; player 1 is the person, everyone else is a bot. *)
open Js_of_ocaml
open Cs_3110_project

let game : Session.t option ref = ref None

let start names =
  Random.self_init ();
  Js.to_array names |> Array.to_list
  |> List.mapi (fun i n -> (i + 1, Js.to_string n))
  |> Session.start
  |> fun s -> game := Some s

let view () =
  match !game with
  | None -> Js.string "null"
  | Some s ->
      View.game ~me:1 ~connected:(fun _ -> true) ~seconds_left:None s
      |> Yojson.Safe.to_string |> Js.string

(* Plays one command for the person. Returns an error message, or "". *)
let act verb code target =
  let card = Session.card_of_code (Js.to_string code) in
  let target = if target = 0 then None else Some target in
  let cmd =
    match (Js.to_string verb, card) with
    | "play", Some c -> Some (Session.Play (c, target))
    | "discard", Some c -> Some (Session.Discard c)
    | "pass", _ -> Some Session.Pass
    | "ready", _ -> Some Session.Ready
    | _ -> None
  in
  match (!game, cmd) with
  | Some s, Some cmd -> (
      match Session.act 1 cmd s with
      | Ok s' ->
          game := Some s';
          Js.string ""
      | Error m -> Js.string m)
  | _ -> Js.string "That move isn't possible."

(* Lets one waiting bot move. Returns false when it's the person's turn. *)
let bot_move () =
  match !game with
  | None -> Js._false
  | Some s -> (
      match List.filter (fun id -> id <> 1) (Session.waiting_on s) with
      | [] -> Js._false
      | bots ->
          let id = List.nth bots (Random.int (List.length bots)) in
          (game :=
             Some
               (match Session.act id (Bot.choose id s) s with
               | Ok s' -> s'
               | Error _ -> Session.auto_act id s));
          Js._true)

(* The timer ran out: make the safe move for the person. *)
let time_up () =
  Option.iter (fun s -> game := Some (Session.auto_act 1 s)) !game

let () =
  Js.export "occgEngine"
    (object%js
       method start names = start names
       method view = view ()
       method act verb code target = act verb code target
       method botMove = bot_move ()
       method timeUp = time_up ()
    end)
