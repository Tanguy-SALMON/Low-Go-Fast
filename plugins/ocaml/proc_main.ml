(* stand-alone form of a plugin: one line of closes in, one value out *)
let () =
  let evaluate = Option.get (Contract.take ()) in
  try
    while true do
      let words = String.split_on_char ' ' (String.trim (read_line ())) in
      let closes = Array.of_list (List.map float_of_string words) in
      Printf.printf "%.17g\n%!" (evaluate closes)
    done
  with End_of_file -> ()
