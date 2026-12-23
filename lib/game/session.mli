(** Drives a whole game on top of {!Rules}: whose turn it is, when a round ends,
    discarding down to the hand limit, and starting the next round. It does no
    I/O, so any front end (web, terminal, tests) can run a game with it. *)

type phase =
  | Playing  (** the action phase, including response windows *)
  | Round_end  (** discard down to your lives, then ready up *)
  | Finished

type t = {
  game : State.t;
  phase : phase;
  round_no : int;
  starter : int;  (** index of the player who opened this round *)
  passes : int;  (** consecutive passes by players on their own turn *)
  turn_spent : bool;
  ready : int list;
  log : (int * string) list;  (** numbered, newest first *)
}

type command =
  | Play of Types.card * int option
  | Discard of Types.card
  | Pass
  | Ready

val start : (int * string) list -> t
(** Deals a new game to the players given as (id, name), in turn order. *)

val waiting_on : t -> int list
(** Everyone the game is currently waiting for. *)

val act : int -> command -> t -> (t, string) result

val auto_act : int -> t -> t
(** The safe default for a player who is away: pass, or discard and ready up. *)

val leave : int -> t -> t
(** Forfeits the game for a player. *)

val excess : int -> t -> int
(** How many cards a player holds over their hand limit. *)

val code_of_card : Types.card -> string
(** Short codes such as ["7S"], ["10D"], ["AH"], ["BJ"]. *)

val card_of_code : string -> Types.card option
