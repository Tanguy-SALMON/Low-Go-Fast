(** FNV-1a 64 (SPEC section 8.3), wrapping unsigned arithmetic on [int64]. *)

let offset = 0xcbf29ce484222325L
let prime = 0x100000001b3L

(** Feed one byte [x] (0..255). *)
let byte h x = Int64.mul (Int64.logxor h (Int64.of_int x)) prime

(** Feed the 8 bytes of [v], little-endian. *)
let u64 h v =
  let h = ref h in
  for i = 0 to 7 do
    h :=
      byte !h
        (Int64.to_int
           (Int64.logand (Int64.shift_right_logical v (8 * i)) 0xffL))
  done;
  !h
