(* Plugin host in OCaml: natdynlink. A plugin registers its function when it is loaded. Contract and modes: ../SPEC.md *)
let closes = [| 100.; 102.; 101.; 105.; 107.; 106.; 110.; 109. |]
let say format = Printf.printf (format ^^ "\n%!")

let reason = function
  | Dynlink.Error e -> Dynlink.error_message e
  | e -> Printexc.to_string e

(* loaded from its own path, a replaced file silently gives the old code again: the first image is never closed *)
let copies = ref 0

let private_copy path =
  incr copies;
  let name = Printf.sprintf "plugcopy/%d-%d.cmxs" (Unix.getpid ()) !copies in
  let copy = Filename.(concat (dirname Sys.executable_name) name) in
  let bytes = In_channel.(with_open_bin path input_all) in
  Out_channel.(with_open_bin copy (fun out -> output_string out bytes));
  copy

let load path =
  ignore (Contract.take ()); (* left by a plugin that registered, then failed while loading *)
  Dynlink.loadfile_private (private_copy path);
  match Contract.take () with
  | Some evaluate -> evaluate
  | None -> failwith "registered nothing"

let files dir =
  Sys.readdir dir |> Array.to_list
  |> List.filter (fun f -> f.[0] <> '.' && Filename.check_suffix f ".cmxs")
  |> List.sort compare

(* watch *)

type plugin = {
  name : string;
  version : int * float * int;
  evaluate : Contract.evaluate option; (* None: it failed, and waits for a new file *)
}

let look dir loaded file =
  match Unix.stat (Filename.concat dir file) with
  | exception Unix.Unix_error _ -> None
  | { st_ino; st_mtime; st_size; _ } -> (
      let name = Filename.chop_suffix file ".cmxs" in
      let version = (st_ino, st_mtime, st_size) in
      match List.find_opt (fun p -> p.name = name) loaded with
      | Some p when p.version = version -> Some p
      | _ -> (
          match load (Filename.concat dir file) with
          | evaluate ->
              say "load %s" name;
              Some { name; version; evaluate = Some evaluate }
          | exception e ->
              say "loadfail %s %s" name (reason e);
              Some { name; version; evaluate = None }))

let call p =
  match Option.map (fun evaluate -> evaluate closes) p.evaluate with
  | None -> (p, None)
  | Some v -> (p, Some (Printf.sprintf " %s=%.10g" p.name v))
  | exception e ->
      say "error %s %s" p.name (reason e);
      ({ p with evaluate = None }, None)

let rec watch ?last dir loaded =
  let present = List.filter_map (look dir loaded) (files dir) in
  let gone p = not (List.exists (fun q -> q.name = p.name) present) in
  List.iter (fun p -> if gone p then say "unload %s" p.name) loaded;
  let loaded, values = List.split (List.map call present) in
  let line = "tick" ^ String.concat "" (List.filter_map Fun.id values) in
  if last <> Some line then say "%s" line;
  if last = None then say "ready";
  Unix.sleepf 0.05;
  watch ~last:line dir loaded

(* memory *)

let fleet dir = List.map (Filename.concat dir) (files dir)
let sum = ref 0.
let once path = sum := !sum +. load path closes

let mark label =
  Gc.compact ();
  say "mark %s" label;
  ignore (read_line ())

let cycles dir =
  let all = fleet dir in
  for _ = 1 to 10 do once (List.hd all) done;
  mark "warm";
  List.iter once all;
  mark "c100";
  for _ = 1 to 9 do List.iter once all done;
  mark "c1000";
  say "sum %f" !sum

let many dir =
  mark "empty";
  let kept = List.map load (fleet dir) in
  List.iter (fun evaluate -> sum := !sum +. evaluate closes) kept;
  mark "loaded";
  ignore (Sys.opaque_identity kept);
  say "sum %f" !sum

(* speed; the standard library has no monotonic clock, gettimeofday counts microseconds *)

let median l = List.nth (List.sort compare l) (List.length l / 2)

let timed f =
  let t0 = Unix.gettimeofday () in
  f ();
  Unix.gettimeofday () -. t0

let[@inline never] first_static closes = closes.(0)
let batch = 1_000_000

let static_batch () =
  for i = 1 to batch do
    closes.(0) <- float i;
    sum := !sum +. first_static closes
  done

let plugin_batch evaluate () =
  for i = 1 to batch do
    closes.(0) <- float i;
    sum := !sum +. evaluate closes
  done

let per_call run =
  let rec loop n t = if t >= 0.1 then t *. 1e9 /. float (n * batch) else loop (n + 1) (t +. timed run) in
  List.fold_left min infinity (List.init 5 (fun _ -> loop 0 0.))

let bench dir first =
  say "load_us %.3f" (1e6 *. median (List.map (fun path -> timed (fun () -> once path)) (fleet dir)));
  let evaluate = load first in
  say "static_ns %.3f" (per_call static_batch);
  say "call_ns %.3f" (per_call (plugin_batch evaluate))

(* the fallback: a separate process *)

let ask (answers, questions) =
  Array.iter (Printf.fprintf questions "%.17g ") closes;
  output_string questions "\n";
  flush questions;
  float_of_string (input_line answers)

let proc good bad =
  Sys.set_signal Sys.sigpipe Signal_ignore;
  let good = Unix.open_process_args good [| good |] in
  say "value %.10g" (ask good);
  let trips = List.init 2000 (fun _ -> timed (fun () -> ignore (ask good))) in
  say "proc_us %.3f" (1e6 *. median trips);
  let bad = Unix.open_process_args bad [| bad |] in
  (match ask bad with
  | v -> say "the bad program answered %g" v
  | exception (End_of_file | Sys_error _) -> (
      match Unix.close_process bad with
      | WSIGNALED s -> say "survived child ended by %s" (Sys.signal_to_string s)
      | WEXITED n | WSTOPPED n -> say "survived child ended with status %d" n));
  say "value %.10g" (ask good);
  ignore (Unix.close_process good)

let () =
  match Sys.argv with
  | [| _; "watch"; dir |] -> watch dir []
  | [| _; "cycles"; dir |] -> cycles dir
  | [| _; "many"; dir |] -> many dir
  | [| _; "bench"; dir; first |] -> bench dir first
  | [| _; "proc"; good; bad |] -> proc good bad
  | _ -> exit 2
