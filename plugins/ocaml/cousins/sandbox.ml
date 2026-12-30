(* load each file with only the contract and Array allowed, call it, say what happened *)
let () =
  ignore (Dynlink.main_program_units ()); (* a restriction set before any other Dynlink call is silently lost (seen in 5.5.2) *)
  Dynlink.allow_only [ "Contract"; "Stdlib__Array" ];
  for i = 1 to Array.length Sys.argv - 1 do
    let name = Filename.(remove_extension (basename Sys.argv.(i))) in
    match
      Dynlink.loadfile_private Sys.argv.(i);
      Option.get (Contract.take ()) [| 100.; 110. |]
    with
    | v -> Printf.printf "%s=%g " name v
    | exception Dynlink.Error e -> Printf.printf "%s refused (%s) " name (Dynlink.error_message e)
  done;
  print_newline ()
