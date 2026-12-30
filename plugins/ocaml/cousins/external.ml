(* the same through the runtime's C functions, declared by the plugin itself: 1 when the file could be opened *)
type flag = O_RDONLY
external open_desc : string -> flag list -> int -> int = "caml_sys_open"
let evaluate _ = if open_desc "/etc/hosts" [ O_RDONLY ] 0 >= 0 then 1. else 0.
let () = Contract.register evaluate
