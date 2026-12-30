///|
/// A C pointer that MoonBit does not manage: a library, a function, a C string.
#external
type Address

///|
#borrow(path)
extern "C" fn dlopen(path : Bytes, mode : Int) -> Address = "dlopen"

///|
extern "C" fn dlclose(library : Address) -> Int = "dlclose"

///|
#borrow(name)
extern "C" fn dlsym(library : Address, name : Bytes) -> Address = "dlsym"

///|
extern "C" fn dlerror() -> Address = "dlerror"

///|
#borrow(target)
extern "C" fn strlcpy(
  target : FixedArray[Byte],
  source : Address,
  size : UInt64,
) -> UInt64 = "strlcpy"

///|
extern "C" fn Address::is_null(self : Address) -> Bool = "moonbit_rt_pointer_is_null"

///|
/// An address read as a function without arguments or result.
fn Address::as_init(self : Address) -> FuncRef[() -> Unit] = "%identity"

///|
/// An address read as the plugin's function. Nothing checks that it is one.
fn Address::as_evaluate(self : Address) -> Evaluate = "%identity"

///|
type Evaluate = FuncRef[(FixedArray[Double]) -> Double]

///|
suberror LoadError {
  LoadError(String)
}

///|
priv struct Plugin {
  library : Address
  evaluate : Evaluate
}

///|
fn last_error() -> LoadError {
  let text = FixedArray::make(1024, b'\x00')
  let size = strlcpy(text, dlerror(), 1024).to_int()
  LoadError(@utf8.decode_lossy(Bytes::from_array(text[:@cmp.minimum(size, 1023)])))
}

///|
fn Plugin::load(path : String) -> Plugin raise LoadError {
  let library = dlopen(@utf8.encode(path + "\u{0}"), 2) // RTLD_NOW
  if library.is_null() {
    raise last_error()
  }
  let start = dlsym(library, b"moonbit_init\x00")
  let evaluate = dlsym(library, b"evaluate\x00")
  if start.is_null() || evaluate.is_null() {
    let error = last_error()
    ignore(dlclose(library))
    raise error
  }
  (start.as_init())() // the plugin has its own MoonBit runtime
  { library, evaluate: evaluate.as_evaluate() }
}

///|
fn Plugin::unload(self : Plugin) -> Unit {
  ignore(dlclose(self.library))
}
