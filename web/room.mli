(** Rooms: who is sitting at each table and the game they are playing. *)

type t

val create : name:string -> (t * string, string) result
(** Opens a room; returns it with the host's secret token. *)

val find : string -> t option
val code : t -> string
val join : t -> name:string -> (string, string) result

val subscribe : t -> token:string -> (string Lwt_stream.t * (unit -> unit)) option
(** A stream of JSON views for this player, and a function to call when their
    connection closes. An empty string is a heartbeat. *)

val handle : t -> token:string -> Yojson.Safe.t -> (unit, string) result
(** Runs one command sent by a player and updates everyone in the room. *)

val tick : unit -> unit
(** Call about once a second: plays for absent players and closes idle rooms. *)
