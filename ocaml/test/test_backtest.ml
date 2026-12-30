(** Unit tests: parsing, indicators, number formatting, hashing. *)

open Backtest

let failures = ref 0

let check name cond =
  if not cond then begin
    incr failures;
    Printf.printf "FAIL %s\n" name
  end

let raises name f =
  check name (match f () with _ -> false | exception Failure _ -> true)

let test_parsing () =
  check "price int" (Candles.parse_price "42" = 42.0);
  check "price dec" (Candles.parse_price "0.1902" = 0.1902);
  check "price neg" (Candles.parse_price "-78151.78" = -78151.78);
  check "price exact" (Candles.parse_price "0.07464" = 7464.0 /. 1e5);
  raises "price empty" (fun () -> Candles.parse_price "");
  raises "price trailing dot" (fun () -> Candles.parse_price "1.");
  raises "price leading dot" (fun () -> Candles.parse_price ".5");
  raises "price exponent" (fun () -> Candles.parse_price "1e5");
  raises "price two dots" (fun () -> Candles.parse_price "1.2.3");
  check "ts" (Candles.parse_ts "-17" = -17);
  raises "ts bad" (fun () -> Candles.parse_ts "12a");
  let s =
    Candles.parse_series "X" "1,1.0,2.0,0.5,1.5,9\r\n2,1.5,2.5,1.0,2.0,9\n"
  in
  check "series len" (Array.length s.c = 2 && s.c.(1) = 2.0 && s.h.(0) = 2.0);
  raises "five fields" (fun () -> Candles.parse_series "X" "1,1,1,1,1\n");
  raises "empty volume" (fun () -> Candles.parse_series "X" "1,1,1,1,1,\n");
  raises "ts order" (fun () ->
      Candles.parse_series "X" "2,1,1,1,1,1\n2,1,1,1,1,1\n")

let test_indicators () =
  let c = [| 1.0; 2.0; 3.0; 4.0; 5.0 |] in
  let out = Array.make 5 0.0 in
  Indicators.ema c 5 3 out;
  check "ema seed" (out.(2) = 2.0);
  check "ema step" (out.(3) = 3.0 && out.(4) = 4.0);
  Indicators.slope c 5 3 out;
  check "slope" (out.(2) = 1.0 /. 3.0 *. 10000.0 && out.(4) = 0.2 *. 10000.0);
  let h = [| 3.0; 5.0; 4.0; 6.0 |] and l = [| 1.0; 2.0; 0.0; 3.0 |] in
  let hh = Array.make 4 0.0 and ll = Array.make 4 0.0 in
  Indicators.channel h l 4 2 hh ll;
  check "channel" (hh.(2) = 5.0 && ll.(2) = 1.0 && hh.(3) = 5.0 && ll.(3) = 0.0);
  check "rsi flat" (Indicators.rsi_value 0.0 0.0 = 50.0);
  check "rsi up" (Indicators.rsi_value 1.0 0.0 = 100.0);
  check "rsi mid" (Indicators.rsi_value 1.0 1.0 = 50.0);
  let up = Array.init 20 Float.of_int in
  let r = Array.make 20 0.0 in
  Indicators.rsi up 20 9 r;
  check "rsi monotone" (r.(9) = 100.0 && r.(19) = 100.0);
  (* Constant range 2 per bar, no gaps: ATR stays 2. *)
  let n = 20 in
  let ch = Array.make n 11.0
  and cl = Array.make n 9.0
  and cc = Array.make n 10.0 in
  let a = Array.make n 0.0 in
  Indicators.atr ch cl cc n a;
  check "atr" (a.(14) = 2.0 && a.(19) = 2.0)

let test_formatting () =
  List.iter
    (fun (x, want) ->
      let got = Report.format_bps x in
      check (Printf.sprintf "format %h -> %s (got %s)" x want got) (got = want))
    [
      (0.0078125, "0.007812");
      (-0.0078125, "-0.007812");
      (2.5e-7, "0.000000");
      (-2.5e-7, "-0.000000");
      (5e-7, "0.000000");
      (1.5e-6, "0.000002");
      (123.4567885, "123.456789");
      (-0.0, "-0.000000");
      (1.0 /. 3.0, "0.333333");
      (-9375.958958, "-9375.958958");
    ];
  check "hex" (Report.hex64 0xcbf29ce484222325L = "cbf29ce484222325");
  check "hex pad" (Report.hex64 1L = "0000000000000001")

let test_fnv () =
  (* FNV-1a 64 of "a" is af63dc4c8601ec8c. *)
  check "fnv a" (Fnv.byte Fnv.offset (Char.code 'a') = 0xaf63dc4c8601ec8cL);
  check "fnv u64 order"
    (Fnv.u64 Fnv.offset 0x61L
    = Fnv.(List.fold_left byte offset [ 0x61; 0; 0; 0; 0; 0; 0; 0 ]))

let () =
  test_parsing ();
  test_indicators ();
  test_formatting ();
  test_fnv ();
  if !failures > 0 then begin
    Printf.printf "%d test(s) failed\n" !failures;
    exit 1
  end
  else print_endline "all tests passed"
