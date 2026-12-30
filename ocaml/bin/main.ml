(** CLI: [backtest <data_dir> <out_file> <threads> [step]] (SPEC sections 1, 7
    to 9). *)

open Backtest

let usage () =
  prerr_endline "usage: backtest <data_dir> <out_file> <threads> [step]";
  exit 2

(** Strict positive integer: decimal digits only, value >= 1. *)
let positive_int s =
  if s <> "" && String.for_all (fun ch -> ch >= '0' && ch <= '9') s then
    match int_of_string_opt s with Some v when v >= 1 -> Some v | _ -> None
  else None

(** Parse the command line, or exit 2 with a usage message. *)
let parse_args () =
  let arg s = match positive_int s with Some v -> v | None -> usage () in
  match Sys.argv with
  | [| _; dir; out; threads |] -> (dir, out, arg threads, 1)
  | [| _; dir; out; threads; step |] -> (dir, out, arg threads, arg step)
  | _ -> usage ()

(** Run every unit of [units] on [threads] workers; results in unit order. *)
let compute (series : Candles.series array) units threads =
  let max_n =
    Array.fold_left
      (fun m (s : Candles.series) -> max m (Array.length s.c))
      0 series
  in
  let run_one sc (setting, k) = Sim.run setting series.(k) sc in
  if threads = 1 then
    let sc = Sim.create_scratch max_n in
    Array.map (run_one sc) units
  else begin
    let empty = { Sim.trades = 0; wins = 0; net = 0.0; hash = 0L } in
    let results = Array.make (Array.length units) empty in
    let next = Atomic.make 0 in
    let worker () =
      let sc = Sim.create_scratch max_n in
      let rec loop () =
        let i = Atomic.fetch_and_add next 1 in
        if i < Array.length units then begin
          results.(i) <- run_one sc units.(i);
          loop ()
        end
      in
      loop ()
    in
    List.init threads (fun _ -> Domain.spawn worker) |> List.iter Domain.join;
    results
  end

let main () =
  let dir, out_file, threads, step = parse_args () in
  let t0 = Clock.now () in
  let series = Candles.load_dir dir in
  let t1 = Clock.now () in
  let nsym = Array.length series in
  let settings = Grid.settings () in
  let units =
    Array.to_list settings
    |> List.filter (fun (s : Grid.setting) -> s.sid mod step = 0)
    |> List.concat_map (fun s -> List.init nsym (fun k -> (s, k)))
    |> Array.of_list
  in
  let t2 = Clock.now () in
  let results = compute series units threads in
  let t3 = Clock.now () in
  let buf = Buffer.create (Array.length units * 100) in
  Buffer.add_string buf Report.header;
  Array.iteri
    (fun i (s, k) ->
      Report.add_line buf s series.(k).Candles.symbol results.(i))
    units;
  Out_channel.with_open_bin out_file (fun oc -> Buffer.output_buffer oc buf);
  let t4 = Clock.now () in
  let sum f = Array.fold_left (fun acc r -> acc + f r) 0 results in
  let total_net =
    Array.fold_left (fun acc (r : Sim.result) -> acc +. r.net) 0.0 results
  in
  let total_hash =
    Array.fold_left
      (fun h (r : Sim.result) -> Fnv.u64 h r.hash)
      Fnv.offset results
  in
  let build = if Build_info.profile = "release" then "light" else "none" in
  Printf.printf "lang=ocaml build=%s threads=%d\n" build threads;
  Printf.printf "symbols=%d bars=%d settings=%d units=%d\n" nsym
    (Array.fold_left
       (fun a (s : Candles.series) -> a + Array.length s.c)
       0 series)
    (Array.length settings) (Array.length units);
  Printf.printf "trades=%d wins=%d net_bps=%s net_bits=%s hash=%s\n"
    (sum (fun r -> r.Sim.trades))
    (sum (fun r -> r.Sim.wins))
    (Report.format_bps total_net)
    (Report.hex64 (Int64.bits_of_float total_net))
    (Report.hex64 total_hash);
  Printf.printf "load_s=%.3f compute_s=%.3f write_s=%.3f\n" (t1 -. t0)
    (t3 -. t2) (t4 -. t3)

let () =
  try main ()
  with Failure msg | Sys_error msg ->
    prerr_endline ("error: " ^ msg);
    exit 1
