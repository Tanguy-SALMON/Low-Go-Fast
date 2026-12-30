(* OCaml has no pointers; its unsafe Obj module can still make address 0 (the integer 0 is stored as 1) and write there *)
let evaluate _ =
  let null : float array = Obj.obj (Obj.add_offset (Obj.repr 0) (-1l)) in
  Array.unsafe_set null 0 1.;
  0.

let () = Contract.register evaluate
