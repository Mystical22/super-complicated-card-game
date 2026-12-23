val max_players : int

type status =
  | Waiting
  | InProgress
  | GameOver of Player.t
  | Draw

type round =
  | Judgment
  | Action
  | Discard

type block_type =
  | ByBlock
  | ByAttack

type pending_attack = {
  attacker_id : int;
  target_ids : int list;
  damage : int;
  block_with : block_type;
}

type pending_dmg = {
  dmg_actor_id : int;
  played_card : Types.card;
  waiting_on : int list;
  any_triggered : bool;
}

type pending_sayno_effect =
  | Heal of int
  | TwoToMax of Types.card
  | DeadMansGamble of Types.card * int list
  | Diplomacy of (int * Types.card) list
  | Sacrifice
  | Steal of int
  | Break of int
  | HealOrDoubleAttack of int
  | Equip of Types.equipment_type
  | GarbageDisposal of Types.card
  | Draw2
  | Reduction of int
  | LifeLock of int
  | Silencer of int
  | DoubleAgent of int

val equip_name : Types.equipment_type -> string

type pending_sayno = {
  source_id : int;
  source_card : Types.card;
  waiting_on : int list;
  resolution : pending_sayno_effect;
}

type judgment = {
  reason : string;
  flipped : Types.card option;  (** [None] for a coin flip *)
  passed : bool;
}

type t = {
  players : Player.t list;
  deck : Types.card list;
  discard : Types.card list;
  status : status;
  turn : int;
  round : round option;
  pending : pending_attack option;
  pending_dmg : pending_dmg option;
  pending_sayno : pending_sayno option;
  attacks_used : int;
  attacked : int list;
  silenced : int list;
  life_links : (int * int) list;
  reveals : (int * int * Types.card list) list;
  last_judgment : judgment option;
  notes : string list;
  attacking : Types.card option;
}

val make : unit -> t
val add_player : Player.t -> t -> (t, string) result
val remove_player : int -> t -> t
val find_player : int -> t -> Player.t option
val update_player : Player.t -> t -> t
val current_player : t -> Player.t option
val next_alive_index : int -> t -> int
val next_turn : t -> t
val note : string -> t -> t
val set_pending : int -> int -> int -> block_type -> t -> t
val set_pending_targets : int -> int list -> int -> block_type -> t -> t
val clear_pending : t -> t
val start_game : t -> t
val check_game_over : t -> t
val reshuffle_if_empty : t -> t
val draw_one : Player.t -> t -> Player.t * t
val do_draw_phase : t -> t

val begin_round : t -> t
(** Clears silences, reveals and spent attacks from the previous round. *)

val remove_from_discard : Types.card -> t -> t
val map_player : int -> (Player.t -> Player.t) -> t -> t
val partner_of : int -> t -> int option

val change_lives : int -> int -> t -> t
(** [change_lives id delta s] also applies [delta] to a life-locked partner. *)

val break_lock : int -> int -> t -> t

val flip_coin : string -> t -> bool * t
(** An even chance, used by Silencer, Double Agent and 50/50. *)

val flip_for_attack : string -> t -> bool * t
(** Turns over the top card. [true] when it is an Attack card; used by Summon
    Lightning. *)

val onto_discard : Types.card -> t -> t
val apply_card : int -> Types.card -> t -> t
val set_pending_dmg : int -> Types.card -> int list -> t -> t
val dmg_respond : int -> bool -> t -> t
val resolve_dmg : t -> t

val set_pending_sayno :
  int -> Types.card -> pending_sayno_effect -> int list -> t -> t

val sayno_respond : int -> bool -> t -> t
val diplomacy_join : int -> Types.card -> t -> t
val resolve_sayno : t -> t

val settle : t -> t
(** Call after every action: buries dead players, drops them from response
    windows, closes windows nobody is left to answer, and checks for a winner.
*)
