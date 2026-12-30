type evaluate = float array -> float

let registered = ref None
let register evaluate = registered := Some evaluate

let take () =
  let evaluate = !registered in
  registered := None;
  evaluate
