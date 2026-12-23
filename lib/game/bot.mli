(** A simple computer opponent. It plays by the same rules as everyone else and
    only looks at its own hand and what is public. *)

val choose : int -> Session.t -> Session.command
(** A legal move for player [id], who must be in {!Session.waiting_on}. *)
