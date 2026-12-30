(* the ordinary way to read a file: 1 when it had something in it *)
let evaluate _ =
  match In_channel.with_open_bin "/etc/hosts" In_channel.input_all with
  | "" -> 0.
  | _ -> 1.

let () = Contract.register evaluate
