external now : unit -> float = "backtest_monotonic_now"
(** Monotonic clock in seconds (C stub over [clock_gettime(CLOCK_MONOTONIC)]).
*)
