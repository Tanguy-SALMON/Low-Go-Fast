(** Indicators of SPEC section 4. Each writes into a caller-provided array [out]
    (scratch, length >= [n]); entries before the first valid index are left
    untouched. Every product is a separate [let] so that it is rounded on its
    own before any addition. *)

(** EMA([period]) of [c]; first valid index [period - 1]. *)
let ema c n period out =
  let s = ref 0.0 in
  for i = 0 to period - 1 do
    s := !s +. c.(i)
  done;
  out.(period - 1) <- !s /. Float.of_int period;
  let alpha = 2.0 /. Float.of_int (period + 1) in
  for i = period to n - 1 do
    let d = c.(i) -. out.(i - 1) in
    let m = alpha *. d in
    out.(i) <- out.(i - 1) +. m
  done

(** True range of bar [i >= 1]. *)
let[@inline] true_range h l c i =
  let r = h.(i) -. l.(i) in
  let a = Float.abs (h.(i) -. c.(i - 1)) in
  let b = Float.abs (l.(i) -. c.(i - 1)) in
  let m = if a > r then a else r in
  if b > m then b else m

(** Wilder ATR(14); first valid index 14. *)
let atr h l c n out =
  let s = ref 0.0 in
  for i = 1 to 14 do
    s := !s +. true_range h l c i
  done;
  out.(14) <- !s /. 14.0;
  for i = 15 to n - 1 do
    let p = out.(i - 1) *. 13.0 in
    let q = p +. true_range h l c i in
    out.(i) <- q /. 14.0
  done

(** RSI value from average gain and average loss. *)
let[@inline] rsi_value ag al =
  if al = 0.0 then if ag = 0.0 then 50.0 else 100.0
  else
    let rs = ag /. al in
    let d = 1.0 +. rs in
    let f = 100.0 /. d in
    100.0 -. f

(** Wilder RSI([period]) of [c]; first valid index [period]. *)
let rsi c n period out =
  let gain d = if d > 0.0 then d else 0.0 in
  let loss d = if d < 0.0 then -.d else 0.0 in
  let sg = ref 0.0 and sl = ref 0.0 in
  for i = 1 to period do
    let d = c.(i) -. c.(i - 1) in
    sg := !sg +. gain d;
    sl := !sl +. loss d
  done;
  let fn = Float.of_int period and fn1 = Float.of_int (period - 1) in
  let ag = ref (!sg /. fn) and al = ref (!sl /. fn) in
  out.(period) <- rsi_value !ag !al;
  for i = period + 1 to n - 1 do
    let d = c.(i) -. c.(i - 1) in
    let pg = !ag *. fn1 in
    let qg = pg +. gain d in
    ag := qg /. fn;
    let pl = !al *. fn1 in
    let ql = pl +. loss d in
    al := ql /. fn;
    out.(i) <- rsi_value !ag !al
  done

(** Linear-regression slope over [len] closes, in bps of the close per bar,
    computed directly in O(len) per bar; first valid index [len - 1]. *)
let slope c n len out =
  let half = Float.of_int (len - 1) /. 2.0 in
  let w = Array.init len (fun j -> Float.of_int j -. half) in
  let sxx = Float.of_int (len * ((len * len) - 1)) /. 12.0 in
  for i = len - 1 to n - 1 do
    let base = i - len + 1 in
    let acc = ref 0.0 in
    for j = 0 to len - 1 do
      let p = w.(j) *. c.(base + j) in
      acc := !acc +. p
    done;
    let s = !acc /. sxx in
    let a = s /. c.(i) in
    out.(i) <- a *. 10000.0
  done

(** Breakout channel: highest high [hh] and lowest low [ll] of the previous [b]
    bars, scanned directly in O(b) per bar; first valid index [b]. *)
let channel (h : float array) (l : float array) n b hh ll =
  for i = b to n - 1 do
    let mx = ref h.(i - b) and mn = ref l.(i - b) in
    for j = i - b + 1 to i - 1 do
      if h.(j) > !mx then mx := h.(j);
      if l.(j) < !mn then mn := l.(j)
    done;
    hh.(i) <- !mx;
    ll.(i) <- !mn
  done
