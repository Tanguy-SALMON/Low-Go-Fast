(* load two versions of one public module; user.ml calls it by name *)
let () =
  let ask () = Option.get (Contract.take ()) [| 100.; 109. |] in
  Dynlink.loadfile Sys.argv.(1);
  Dynlink.loadfile Sys.argv.(2);
  Printf.printf "first version gives %g; " (ask ());
  match Dynlink.loadfile Sys.argv.(3) with
  | () -> Printf.printf "ok second version accepted, now %g\n" (ask ())
  | exception Dynlink.Error e -> Printf.printf "second version refused: %s\n" (Dynlink.error_message e)
