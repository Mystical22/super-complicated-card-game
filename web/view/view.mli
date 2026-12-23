open Cs_3110_project

val opt : ('a -> Yojson.Safe.t) -> 'a option -> Yojson.Safe.t

val time_limit : Session.t -> float
(** Seconds allowed for the current move when the turn timer is on. *)

val game :
  me:int ->
  connected:(int -> bool) ->
  seconds_left:float option ->
  Session.t ->
  Yojson.Safe.t
(** The game as player [me] sees it: their own hand, and only counts for others.
*)
