(* The web server: serves the page, takes commands as small JSON POSTs, and
   pushes the game to every browser over Server-Sent Events. *)
open Lwt.Syntax
open Cohttp_lwt_unix

let port =
  match Option.bind (Sys.getenv_opt "PORT") int_of_string_opt with
  | Some p -> p
  | None -> 8080

let static_dir =
  Option.value (Sys.getenv_opt "STATIC_DIR") ~default:"web/static"

let assets_dir = Option.value (Sys.getenv_opt "ASSETS_DIR") ~default:"assets"

(* The only files we ever serve, so a request can't wander the disk. *)
let files =
  [
    ("/", static_dir, "index.html", "text/html; charset=utf-8");
    ("/app.js", static_dir, "app.js", "text/javascript; charset=utf-8");
    ("/cards.js", static_dir, "cards.js", "text/javascript; charset=utf-8");
    ("/sound.js", static_dir, "sound.js", "text/javascript; charset=utf-8");
    ("/motion.js", static_dir, "motion.js", "text/javascript; charset=utf-8");
    ("/drag.js", static_dir, "drag.js", "text/javascript; charset=utf-8");
    ("/style.css", static_dir, "style.css", "text/css; charset=utf-8");
    ("/wood.svg", static_dir, "wood.svg", "image/svg+xml");
    ("/display.woff2", static_dir, "display.woff2", "font/woff2");
    ("/text.woff2", static_dir, "text.woff2", "font/woff2");
    ("/text-bold.woff2", static_dir, "text-bold.woff2", "font/woff2");
    ("/sccg.png", assets_dir, "sccg.png", "image/png");
    ("/heart.png", assets_dir, "heart.png", "image/png");
    ("/emptyheart.png", assets_dir, "emptyheart.png", "image/png");
  ]
  @ List.map
      (fun drawing ->
        let name = drawing ^ ".svg" in
        ("/art/" ^ name, Filename.concat static_dir "art", name, "image/svg+xml"))
      ("coin-heads" :: "coin-tails"
      :: List.map Cs_3110_project.Session.code_of_card
           Cs_3110_project.Deck.full_deck)

let base_headers =
  [
    ("X-Content-Type-Options", "nosniff");
    ("Referrer-Policy", "no-referrer");
    ("Content-Security-Policy", "default-src 'self'; frame-ancestors 'none'");
  ]

let respond ?(status = `OK) ?(headers = []) content_type body =
  let headers =
    Cohttp.Header.of_list
      ((("Content-Type", content_type) :: headers) @ base_headers)
  in
  Server.respond_string ~status ~headers ~body ()

let json ?status fields =
  respond ?status
    ~headers:[ ("Cache-Control", "no-store") ]
    "application/json"
    (Yojson.Safe.to_string (`Assoc fields))

let fail ?(status = `Bad_request) msg = json ~status [ ("error", `String msg) ]

let read_file path =
  Lwt_io.with_file ~mode:Lwt_io.Input path (fun ic -> Lwt_io.read ic)

let serve_file (_, dir, name, content_type) =
  let* body = read_file (Filename.concat dir name) in
  let cache =
    if content_type = "image/svg+xml" then "public, max-age=86400" else "no-cache"
  in
  respond ~headers:[ ("Cache-Control", cache) ] content_type body

(* ── Live updates ── *)

(* Closes a player's stream when their connection drops. *)
let on_close : (string, unit -> unit) Hashtbl.t = Hashtbl.create 64

let conn_key (_, id) = Cohttp.Connection.to_string id [@@alert "-deprecated"]

let events conn uri =
  let param name =
    Option.value (Uri.get_query_param uri name) ~default:""
  in
  match
    Option.bind
      (Room.find (param "code"))
      (Room.subscribe ~token:(param "token"))
  with
  | None ->
      (* An HTTP error would make EventSource give up silently, so say it. *)
      respond
        ~headers:[ ("Cache-Control", "no-store") ]
        "text/event-stream" "event: gone\ndata: {}\n\n"
  | Some (views, close) ->
      let key = conn_key conn in
      Hashtbl.replace on_close key close;
      (* The heartbeat keeps proxies from closing a quiet connection, and is how
         we notice a browser that has gone away. *)
      let event = function "" -> ": beat\n\n" | v -> "data: " ^ v ^ "\n\n" in
      let headers =
        Cohttp.Header.of_list
          ([
             ("Content-Type", "text/event-stream");
             ("Cache-Control", "no-store");
             ("X-Accel-Buffering", "no");
           ]
          @ base_headers)
      in
      Server.respond ~flush:true ~headers ~status:`OK
        ~body:(Cohttp_lwt.Body.of_stream (Lwt_stream.map event views))
        ()

(* ── Commands ── *)

exception Too_big

let read_body body =
  let buf = Buffer.create 256 in
  let+ () =
    Lwt_stream.iter
      (fun chunk ->
        if Buffer.length buf + String.length chunk > 4096 then raise Too_big;
        Buffer.add_string buf chunk)
      (Cohttp_lwt.Body.to_stream body)
  in
  Buffer.contents buf

let api path body =
  let* text = read_body body in
  match Yojson.Safe.from_string text with
  | exception Yojson.Json_error _ -> fail "That wasn't valid JSON."
  | request -> (
      let text name =
        match request with
        | `Assoc fields -> (
            match List.assoc_opt name fields with
            | Some (`String s) -> s
            | _ -> "")
        | _ -> ""
      in
      let with_room f =
        match Room.find (String.trim (text "code")) with
        | None -> fail ~status:`Not_found "No room with that code."
        | Some r -> f r
      in
      let seat r token =
        json [ ("code", `String (Room.code r)); ("token", `String token) ]
      in
      match path with
      | "/api/create" -> (
          match Room.create ~name:(text "name") with
          | Ok (r, token) -> seat r token
          | Error m -> fail m)
      | "/api/join" ->
          with_room (fun r ->
              match Room.join r ~name:(text "name") with
              | Ok token -> seat r token
              | Error m -> fail m)
      | "/api/do" ->
          with_room (fun r ->
              match Room.handle r ~token:(text "token") request with
              | Ok () -> json [ ("ok", `Bool true) ]
              | Error m -> fail m)
      | _ -> fail ~status:`Not_found "Not found.")

let callback conn req body =
  let uri = Request.uri req in
  let path = Uri.path uri in
  Lwt.catch
    (fun () ->
      match (Request.meth req, path) with
      | (`GET | `HEAD), "/healthz" -> respond "text/plain" "ok"
      | `GET, "/api/events" -> events conn uri
      | `GET, _ -> (
          match List.find_opt (fun (p, _, _, _) -> p = path) files with
          | Some file -> serve_file file
          | None -> respond ~status:`Not_found "text/plain" "Not found.")
      | `POST, _ -> api path body
      | _ -> respond ~status:`Method_not_allowed "text/plain" "Not allowed.")
    (function
      | Too_big -> fail ~status:`Request_entity_too_large "Too much data."
      | e ->
          Printf.eprintf "%s: %s\n%!" path (Printexc.to_string e);
          fail ~status:`Internal_server_error "Something went wrong here.")

let conn_closed conn =
  let key = conn_key conn in
  match Hashtbl.find_opt on_close key with
  | None -> ()
  | Some close ->
      Hashtbl.remove on_close key;
      close ()

let rec clock () =
  let* () = Lwt_unix.sleep 1. in
  (try Room.tick ()
   with e -> Printf.eprintf "tick: %s\n%!" (Printexc.to_string e));
  clock ()

let () =
  Random.self_init ();
  Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  Printf.printf "Super Complicated Card Game: http://localhost:%d\n%!" port;
  Lwt.async clock;
  Lwt_main.run
    (Server.create
       ~on_exn:(fun _ -> ())
       ~mode:(`TCP (`Port port))
       (Server.make ~conn_closed ~callback ()))
