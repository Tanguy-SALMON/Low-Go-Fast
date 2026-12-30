(* linked after a plugin: gives its function to C under a name *)
let () = Callback.register "evaluate" (Option.get (Contract.take ()))
