(** Output formatting (SPEC section 8). *)

(** [format_bps x]: exact binary value of [x] correctly rounded to 6 decimals,
    ties to even, sign shown whenever the sign bit is set. The C [printf] behind
    [Printf] rounds the exact binary value; the unit tests check the SPEC
    vectors. *)
let format_bps x = Printf.sprintf "%.6f" x

(** 16 lowercase hex digits, zero-padded. *)
let hex64 v = Printf.sprintf "%016Lx" v

let header =
  "sid,symbol,fast,slow,slope_len,slope_min_c,brk,rsi_n,rsi_hi,kstop_t,ktgt_t,hold,trades,wins,net_bps,net_bits,hash\n"

(** Append the results line of one unit to [buf]. *)
let add_line buf (s : Grid.setting) symbol (r : Sim.result) =
  Printf.bprintf buf "%d,%s,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%s,%s,%s\n"
    s.sid symbol s.fast s.slow s.slope_len s.slope_min_c s.brk s.rsi_n s.rsi_hi
    s.kstop_t s.ktgt_t s.hold r.trades r.wins (format_bps r.net)
    (hex64 (Int64.bits_of_float r.net))
    (hex64 r.hash)
