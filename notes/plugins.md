# Plugins: what works, what fails

Contract and driver: [plugins/SPEC.md](../plugins/SPEC.md), [plugins/run.py](../plugins/run.py). Raw evidence: `plugins/<lang>/meta.json` and `result.json`.
The results were produced on an Apple M5; no M1 load, call or memory figures are reported here. Language traps are in [skills/](../skills/) (linked below) and are not repeated.

All 19 languages pass: load, drop, replace (same and new name), remove, put back, overwrite in place, and the separate-process fallback.

## The other capabilities

`error` / `fault`: the host survives an ordinary error / a bad access or forced exit. `unload`: the memory test passes. `-`: not tested. `wasm` is the language's own toolchain only (second attempts through another linker are in `result.json`).

| Language | error | fault | unload | C export | library | wasm | hot code | eval | sandbox |
|---|---|---|---|---|---|---|---|---|---|
| [blood](../skills/blood.md) | yes | yes | **no** | yes | yes | **no** | **no** | - | **no** |
| [c](../skills/c.md) | **no** | **no** | yes | yes | yes | **no** | - | - | - |
| [elixir](../skills/elixir.md) | yes | **no** | **no** | **no** | **no** | **no** | yes | yes | **no** |
| [gleam](../skills/gleam.md) | yes | **no** | **no** | **no** | **no** | **no** | yes | **no** | **no** |
| [go](../skills/go.md) | yes | yes | **no** | yes | yes | yes | - | **no** | **no** |
| [kujo](../skills/kujo.md) | yes | **no** | yes | **no** | **no** | **no** | **no** | **no** | yes |
| [lisp](../skills/lisp.md) | yes | yes | yes | yes | yes | **no** | yes | yes | **no** |
| [moonbit](../skills/moonbit.md) | **no** | **no** | yes | yes | yes | yes | - | - | **no** |
| [nim](../skills/nim.md) | yes | **no** | yes | yes | yes | **no** | yes | yes | **no** |
| [objc](../skills/objc.md) | yes | **no** | yes | yes | yes | **no** | yes | - | **no** |
| [ocaml](../skills/ocaml.md) | yes | **no** | **no** | yes | yes | - | **no** | yes | **no** |
| [odin](../skills/odin.md) | **no** | **no** | **no** | yes | yes | **no** | - | - | **no** |
| [python](../skills/python.md) | yes | **no** | yes | yes | **no** | - | yes | yes | **no** |
| [rust](../skills/rust.md) | **no** | **no** | yes | yes | yes | yes | - | - | **no** |
| [sweat](../skills/sweat.md) | **no** | **no** | yes | yes | **no** | yes | **no** | - | yes |
| [swift](../skills/swift.md) | **no** | **no** | **no** | yes | yes | **no** | yes | - | **no** |
| [typescript](../skills/typescript.md) | yes | **no** | **no** | **no** | **no** | **no** | **no** | yes | yes |
| [v](../skills/v.md) | **no** | **no** | **no** | yes | yes | yes | yes | yes | **no** |
| [zig](../skills/zig.md) | **no** | **no** | **no** | yes | yes | yes | - | - | **no** |

## Per language

Mechanism, then details beyond the table and the skill. Memory is the growth over 900 further load/unload cycles.

| Language | Mechanism | Notes |
|---|---|---|
| blood | `--emit cdylib`, dlopen | Stays mapped (100 of 100). Null write is caught by a check in `std.ffi`; address 8 kills the host. A hot-reload image (`--emit dylib --state-type`) kept its state. `caps: []` only binds builds made under the host's manifest. wasm fails alone (no `wasm-ld`), works through zig |
| c | shared library, dlopen | Real unload (+0 KB). wasm fails with Apple clang, works with `zig cc` |
| elixir | `.beam`, code server | +6,304 KB process growth, but VM code memory grew 168 bytes over 10,000 cycles. A plugin can also be run in its own VM process with time and heap limits, or compiled from source |
| gleam | `.beam`, `code:load_binary` | +13,584 KB process growth, VM code memory -80 bytes over 10,000 cycles. No `eval` of Gleam text (Erlang text works). Compiling the source from the host took 317 ms |
| go | `-buildmode=plugin` | A panic in a goroutine started by the plugin kills the host. A write to an unmapped address other than 0 too. A Go 1.26.11 plugin killed a 1.23.6 host |
| kujo | source file, `import` again | Every plugin goes through one fixed file name. `eval` of a string does not exist (`eval_file` does) |
| lisp | compiled file, `LOAD` | Survives even a write to address 0, though SBCL warns the image may be corrupted. A `.fasl` loads only in the exact SBCL version |
| moonbit | dlopen via `extern "C"` | Unloads (+0 KB) only with `MOONBIT_ALLOCATOR=system`. A raised error can replace a panic, with no documented C form. A C host must create the array with MoonBit's runtime |
| nim | `std/dynlib` + nimrtl | +0 KB. `std/segfaults` does not help on macOS |
| objc | bundle, class found by protocol | +288 KB, nothing left mapped. A plugin from another clang loaded |
| ocaml | `.cmxs`, `Dynlink` | +142,656 KB. A changed contract is refused at load. Bytecode plus `allow_only` did restrict file access, native did not |
| odin | `-build-mode:dll`, `core:dynlib` | Default stays mapped (+80 KB, 100 files); `-no-thread-local` unloads all. A `context.assertion_failure_proc` hook survives failed checks with the Odin calling convention |
| python | source, `importlib` | +32 KB. One interpreter per plugin catches errors, not faults |
| rust | `cdylib`, dlopen | The table's unload "yes" is a plugin that cannot panic (+0 KB); one that carries std stays mapped. A shared `libstd` (`-C prefer-dynamic`, crate type `dylib`) catches panics and unloads |
| sweat | `DynLib`, built as iOS then relabelled | +0 KB. Needs full Xcode. `std.fs` does not build in a plugin. Hot reload is Linux only |
| swift | dlopen, `@c` function | +109,424 KB, 1,010 files mapped |
| typescript | `import()` with `?v=N` | +15,602 KB. `require()` of `.cts` kept 37 KB over 1000 reloads against 4,272 KB for `import()` |
| v | `dl` module | Host aborted before 1,000 cycles. Without thread-local storage (`-gc none -cflags -D_Thread_local=`, not a V option) 600 loads passed |
| zig | `std.DynLib` | +138,864 KB by default; `-fsingle-threaded` leaves nothing mapped (+208 KB) |
