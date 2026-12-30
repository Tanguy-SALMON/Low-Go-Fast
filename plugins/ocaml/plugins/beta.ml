let evaluate closes = Array.fold_left Float.max closes.(0) closes
let () = Contract.register evaluate
