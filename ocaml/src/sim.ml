(** One unit: indicators plus the trade simulation of SPEC section 5. *)

type result = { trades : int; wins : int; net : float; hash : int64 }

type scratch = {
  ef : float array;
  es : float array;
  atr : float array;
  rsi : float array;
  slope : float array;
  hh : float array;
  ll : float array;
}
(** Per-worker indicator arrays, reused across units. *)

(** Scratch arrays for series of up to [n] bars. *)
let create_scratch n =
  let mk () = Array.make n 0.0 in
  {
    ef = mk ();
    es = mk ();
    atr = mk ();
    rsi = mk ();
    slope = mk ();
    hh = mk ();
    ll = mk ();
  }

(** Recompute every indicator of [s] on [cs] into [sc]. *)
let compute_indicators (s : Grid.setting) (cs : Candles.series) sc n =
  Indicators.ema cs.c n s.fast sc.ef;
  Indicators.ema cs.c n s.slow sc.es;
  Indicators.atr cs.h cs.l cs.c n sc.atr;
  Indicators.rsi cs.c n s.rsi_n sc.rsi;
  Indicators.slope cs.c n s.slope_len sc.slope;
  Indicators.channel cs.h cs.l n s.brk sc.hh sc.ll

(** Run setting [s] on series [cs] using scratch [sc]. *)
let run (s : Grid.setting) (cs : Candles.series) sc =
  let n = Array.length cs.c in
  compute_indicators s cs sc n;
  let o = cs.o and h = cs.h and l = cs.l and c = cs.c in
  let smin = Float.of_int s.slope_min_c /. 100.0 in
  let rsi_hi_f = Float.of_int s.rsi_hi in
  let rsi_lo_f = Float.of_int (100 - s.rsi_hi) in
  let ks = Float.of_int s.kstop_t /. 10.0 in
  let kt = Float.of_int s.ktgt_t /. 10.0 in
  let warm =
    List.fold_left Int.max (s.slow - 1)
      [ s.fast - 1; 14; s.rsi_n; s.slope_len - 1; s.brk ]
  in
  let side = ref 0 and ei = ref 0 in
  let entry = ref 0.0 and stop = ref 0.0 and target = ref 0.0 in
  let trades = ref 0 and wins = ref 0 and net = ref 0.0 in
  let hash = ref Fnv.offset in
  for t = 0 to n - 1 do
    (* Step 1: manage an open position. *)
    if !side <> 0 then begin
      let ot = o.(t) and stp = !stop and tgt = !target in
      let px = ref 0.0 and fired = ref true in
      if !side = 1 then
        if ot <= stp then px := ot
        else if l.(t) <= stp then px := stp
        else if ot >= tgt then px := ot
        else if h.(t) >= tgt then px := tgt
        else fired := false
      else if ot >= stp then px := ot
      else if h.(t) >= stp then px := stp
      else if ot <= tgt then px := ot
      else if l.(t) <= tgt then px := tgt
      else fired := false;
      if (not !fired) && (t - !ei + 1 >= s.hold || t = n - 1) then begin
        px := c.(t);
        fired := true
      end;
      if !fired then begin
        let d = if !side = 1 then !px -. !entry else !entry -. !px in
        let q = d /. !entry in
        let g = q *. 10000.0 in
        let nb = g -. 10.0 in
        incr trades;
        if nb > 0.0 then incr wins;
        net := !net +. nb;
        hash :=
          Fnv.byte
            (Fnv.u64 (Fnv.u64 !hash (Int64.of_int !ei)) (Int64.of_int t))
            (if !side = 1 then 1 else 2);
        side := 0
      end
    end;
    (* Step 2: signal on the close of bar t. *)
    if !side = 0 && t >= warm && t <= n - 2 && sc.atr.(t) > 0.0 then begin
      let ct = c.(t) and ef = sc.ef.(t) and es = sc.es.(t) in
      let sl = sc.slope.(t) and r = sc.rsi.(t) in
      if ef > es && sl > smin && r < rsi_hi_f && ct > sc.hh.(t) then side := 1
      else if ef < es && sl < -.smin && r > rsi_lo_f && ct < sc.ll.(t) then
        side := -1;
      if !side <> 0 then begin
        ei := t + 1;
        entry := o.(t + 1);
        let ds = ks *. sc.atr.(t) in
        let dt = kt *. sc.atr.(t) in
        if !side = 1 then begin
          stop := !entry -. ds;
          target := !entry +. dt
        end
        else begin
          stop := !entry +. ds;
          target := !entry -. dt
        end
      end
    end
  done;
  { trades = !trades; wins = !wins; net = !net; hash = !hash }
