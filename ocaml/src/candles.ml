(** Candle loading and exact decimal parsing (SPEC section 3). *)

type series = {
  symbol : string;
  o : float array;
  h : float array;
  l : float array;
  c : float array;
}

let pow10 =
  [|
    1.0;
    10.0;
    100.0;
    1e3;
    1e4;
    1e5;
    1e6;
    1e7;
    1e8;
    1e9;
    1e10;
    1e11;
    1e12;
    1e13;
    1e14;
    1e15;
  |]

(** [parse_price s] parses [[-]digits[.digits]] exactly: the digits as an
    integer [m], then one division by [10^k]. Raises [Failure] on bad input. *)
let parse_price s =
  let bad () = failwith (Printf.sprintf "bad price %S" s) in
  let len = String.length s in
  let neg = len > 0 && s.[0] = '-' in
  let start = if neg then 1 else 0 in
  let m = ref 0 and digits = ref 0 and sig_digits = ref 0 and frac = ref (-1) in
  for i = start to len - 1 do
    match s.[i] with
    | '0' .. '9' as ch ->
        m := (!m * 10) + (Char.code ch - Char.code '0');
        incr digits;
        if !m <> 0 then incr sig_digits;
        if !frac >= 0 then incr frac
    | '.' when !frac < 0 && i > start && i < len - 1 -> frac := 0
    | _ -> bad ()
  done;
  if !digits = 0 || !sig_digits > 15 then bad ();
  let k = if !frac < 0 then 0 else !frac in
  let v = if k = 0 then Float.of_int !m else Float.of_int !m /. pow10.(k) in
  if neg then -.v else v

(** [parse_ts s] parses a signed decimal integer. Raises [Failure]. *)
let parse_ts s =
  let len = String.length s in
  let start = if len > 0 && s.[0] = '-' then 1 else 0 in
  let ok = ref (len > start) in
  for i = start to len - 1 do
    if s.[i] < '0' || s.[i] > '9' then ok := false
  done;
  match if !ok then int_of_string_opt s else None with
  | Some v -> v
  | None -> failwith (Printf.sprintf "bad timestamp %S" s)

(** [parse_line line] returns [(ts, open, high, low, close)]. Raises [Failure].
*)
let parse_line line =
  match String.split_on_char ',' line with
  | [ ts; o; h; l; c; vol ] ->
      if vol = "" then failwith "empty volume";
      (parse_ts ts, parse_price o, parse_price h, parse_price l, parse_price c)
  | fields ->
      failwith (Printf.sprintf "expected 6 fields, got %d" (List.length fields))

(** [parse_series symbol text] parses a whole file's contents. Raises [Failure]
    with the line number on any violation. *)
let parse_series symbol text =
  let rows = ref [] and last_ts = ref min_int in
  String.split_on_char '\n' text
  |> List.iteri (fun idx raw ->
      let line =
        if String.ends_with ~suffix:"\r" raw then
          String.sub raw 0 (String.length raw - 1)
        else raw
      in
      if line <> "" then
        try
          let ((ts, _, _, _, _) as row) = parse_line line in
          if !rows <> [] && ts <= !last_ts then
            failwith "timestamp not strictly increasing";
          last_ts := ts;
          rows := row :: !rows
        with Failure msg ->
          failwith (Printf.sprintf "%s line %d: %s" symbol (idx + 1) msg));
  let rows = Array.of_list (List.rev !rows) in
  let col f = Array.map f rows in
  {
    symbol;
    o = col (fun (_, o, _, _, _) -> o);
    h = col (fun (_, _, h, _, _) -> h);
    l = col (fun (_, _, _, l, _) -> l);
    c = col (fun (_, _, _, _, c) -> c);
  }

(** [load_dir dir] loads every regular [*.csv] file of [dir], sorted by file
    name in byte order. Raises [Failure] or [Sys_error]. *)
let load_dir dir =
  Sys.readdir dir |> Array.to_list
  |> List.filter (fun f ->
      String.ends_with ~suffix:".csv" f
      && Sys.is_regular_file (Filename.concat dir f))
  |> List.sort String.compare
  |> List.map (fun f ->
      let text =
        In_channel.with_open_bin (Filename.concat dir f) In_channel.input_all
      in
      parse_series (Filename.chop_suffix f ".csv") text)
  |> Array.of_list
