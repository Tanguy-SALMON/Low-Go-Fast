let evaluate closes =
  Array.fold_left ( +. ) 0. closes /. float (Array.length closes)

let () = Contract.register evaluate
