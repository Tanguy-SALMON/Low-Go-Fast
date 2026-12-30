(* index out of bounds: raises Invalid_argument *)
let evaluate closes = closes.(Array.length closes)
let () = Contract.register evaluate
