let evaluate closes = closes.(Array.length closes - 1) -. closes.(0)
let () = Contract.register evaluate
