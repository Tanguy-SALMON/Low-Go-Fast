(* source text run by the toplevel library inside this program (bytecode only) *)
let () =
  let source = In_channel.input_all stdin in
  Toploop.initialize_toplevel_env ();
  if not (Toploop.use_silently Format.err_formatter (String source)) then exit 1;
  match Contract.take () with
  | Some evaluate -> Printf.printf "ok evaluated %g\n" (evaluate [| 100.; 102.; 101.; 105.; 107.; 106.; 110.; 109. |])
  | None -> print_endline "registered nothing"
