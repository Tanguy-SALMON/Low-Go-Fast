(* the running code: it calls whatever Alpha it was linked to *)
let () = Contract.register (fun closes -> Alpha.evaluate closes)
