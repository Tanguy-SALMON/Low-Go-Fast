(** Parameter grid of SPEC section 6. *)

type setting = {
  sid : int;
  fast : int;
  slow : int;
  slope_len : int;
  slope_min_c : int;
  brk : int;
  rsi_n : int;
  rsi_hi : int;
  kstop_t : int;
  ktgt_t : int;
  hold : int;
}

(** All 2,304 settings in generation order (first field outermost). *)
let settings () =
  let ( let* ) l f = List.concat_map f l in
  let make =
    let* fast = [ 5; 10; 20 ] in
    let* slow = [ 50; 100; 200 ] in
    let* slope_len = [ 20; 40 ] in
    let* slope_min_c = [ 10; 40 ] in
    let* brk = [ 20; 40 ] in
    let* rsi_n = [ 9; 14 ] in
    let* rsi_hi = [ 70; 80 ] in
    let* kstop_t = [ 15; 25 ] in
    let* ktgt_t = [ 20; 40 ] in
    let* hold = [ 60; 240 ] in
    [
      (fun sid ->
        {
          sid;
          fast;
          slow;
          slope_len;
          slope_min_c;
          brk;
          rsi_n;
          rsi_hi;
          kstop_t;
          ktgt_t;
          hold;
        });
    ]
  in
  Array.of_list (List.mapi (fun sid mk -> mk sid) make)
