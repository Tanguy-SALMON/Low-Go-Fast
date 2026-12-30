# The plugin test

Which language gives drag-and-drop plugins without heavy constraints, and what does it cost?

A **host** program watches a folder. A **plugin** is one source file, built on its own against the contract below. The host is never rebuilt.
What is dropped in the folder is what the build produces (a library, a bytecode file), or the source file itself where the language loads sources.

## Contract

A plugin exposes one function, `evaluate`: it takes an array of closing prices (64-bit floats) and returns one 64-bit float.
Natively: `double evaluate(const double *closes, int64_t count)`. Languages with their own loader use their own types.
The host passes `CLOSES = 100 102 101 105 107 106 110 109`.

| Plugin | Returns | Used for |
|---|---|---|
| `alpha_v1` | mean of the closes = 105 | loading |
| `alpha_v2` | last minus first = 9 | replacement |
| `beta` | highest close = 110 | a second plugin |
| `first` | the first close | cost of a call |
| `fail` | nothing: the language's ordinary error (exception, panic, index out of bounds; `abort()` in C) | T5 |
| `fault` | nothing: writes to address 0, or ends the process where the language has no pointers | T5 |

## Files of a language, `plugins/<lang>/`

- `make.sh host` builds the host as `$OUT/host` (an executable, or a script that `exec`s the runtime).
- `make.sh plugin <source> <file>` builds one plugin. `make.sh proc <source> <file>` builds the same source as a stand-alone program for the fallback.
- `plugins/` the six plugins. `meta.json` the mechanism, the constraints and what is known from documentation only.
- `cousins.sh` tests the neighbouring capabilities.
- `result.json`, `measure.json` are written by the driver.

`$OUT` is `plugins/out/<lang>`. Tool paths are in `plugins/env.sh`. **One command reproduces a language: `plugins/run.py test <lang>`** (build included).

## What the host does

Lines are flushed. Values are plain decimals. `<name>` is the file name without extension. Files with another extension, or starting with a dot, are ignored.

- `host watch <folder>`: scan every 50 ms, for ever. A file is new or changed when its (inode, mtime, size) changes. Load what is new, reload what changed, drop what is gone, then call every loaded plugin.
  Prints `load <name>`, `unload <name>`, `loadfail <name> <reason>`, `error <name> <reason>` (the call failed; the host stops calling it until its file changes), `ready` after the first scan,
  and `tick <name>=<value> ...` (sorted by name; `tick` alone when empty) each time the set of results differs from the last one printed.
- `host cycles <folder>`: the folder holds 100 plugins. Load, call and unload the first one 10 times, checkpoint `warm`; load, call, unload each of the 100, checkpoint `c100`; 9 more rounds, checkpoint `c1000`.
- `host many <folder>`: checkpoint `empty`; load the 100 and keep them, call each; checkpoint `loaded`.
- `host bench <folder> <first plugin>`: prints `load_us <median time of load + lookup + first call over the 100>`, then `static_ns <v>` and `call_ns <v>`: one call of `first` compiled in the host, and one through the plugin.
  Best of 5 loops of at least 100 ms each; the first close changes at each call and results are summed, so that nothing is optimised away; the static function is not inlined.
- `host proc <good program> <bad program>`: the fallback. A child process reads a line of closes separated by spaces and answers one line, for ever.
  Prints `value <v>`, `proc_us <median of 2000 round trips>`, then starts the bad program, calls it, prints `survived <what was seen>`, calls the good one again, prints `value <v>`.

A checkpoint prints `mark <label>` and waits for one line on standard input: the driver reads the memory of the process at that moment.
`cycles` and `many` print `sum <sum of all values returned>` before leaving, which the driver checks.

## Rules

- The natural mechanism of the language comes first; `meta.json` names it. The separate process is recorded in its own column and never counts as in-process support.
- No signal-handler tricks to survive a fault: only what the language or its runtime does by itself.
- The host may copy a file to `$OUT/plugcopy/` under a unique name before loading it. That is then written down as a constraint.
- Files arrive by rename, as Finder and `mv` do. Overwriting in place (`cp` onto the same file) is tested apart.
- **works** and **fails** only come from a run. **documented** has a URL and was not run. Everything else is **not tested**.
- Builds are made on an Apple M5; load, call and memory figures come from an Apple M1, one language at a time.

## Neighbouring capabilities, `cousins.sh`

Each line printed is `capability <TAB> works|fails <TAB> evidence`, and comes from a command that really ran. What was not run is left out, or goes to `documented` in `meta.json` with its URL.

| Key | Question |
|---|---|
| `hot_code` | can code that is already running be replaced in place, state kept (not only a plugin loaded by hand)? |
| `wasm` | does the language's own toolchain build `alpha_v1` to WebAssembly? Checked with `node plugins/wasm_call.mjs`, or another runtime when the module needs one |
| `stable_abi` | is a plugin built with another compiler version promised to load? Mostly known from documentation |
| `c_export` | can a C program call `evaluate` written in this language? |
| `library` | does it build a static or shared library? |
| `eval` | can the program run source text it receives at run time, in-process? |
| `sandbox` | can the language itself stop a plugin from reading a file? |

Extra keys (`wasm_zigcc`, `alt_...`) hold second attempts and other in-process mechanisms; they never replace the main one.

## `meta.json`

`name`, `ext` (suffix of what is dropped), `mechanism` (short), `kind` (`native library`, `runtime loading`, `hot code loading`, `scripting`, `none`), `unique` (true when 100 plugins need 100 builds),
`build_step` (false when the source itself is dropped), `verdict` (one plain sentence), `needs` (what the plugin's author must have), `constraints` (list of `{topic, text, source}`; topic is one of
`compiler`, `abi`, `memory`, `threads`, `naming`, `other`; `source` is an official URL, or `tested`), `documented` (`{key: {text, url}}`).
