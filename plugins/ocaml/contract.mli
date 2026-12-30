(** What host and plugins share: both are compiled against this interface. *)

type evaluate = float array -> float

val register : evaluate -> unit
(** Called by a plugin when it is loaded. *)

val take : unit -> evaluate option
(** Used by the host: what was registered since the last call. *)
