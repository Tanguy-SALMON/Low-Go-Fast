#!/bin/bash
# neighbouring capabilities, each really run; prints capability <TAB> works|fails <TAB> evidence
. ../env.sh; T="$OUT/cousins"; mkdir -p "$T"
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr '\n\t' '  ' | sed "s|$OUT|\$OUT|g" | cut -c1-400)"; }
try() { # capability, what it shows, command: works when the command prints "ok ..."
  local got; got="$(eval "$3" 2>&1)"; case "$got" in *"ok "*) say "$1" works "$2: ${got##*$'\n'}" ;; *) say "$1" fails "$2: ${got:-no output}" ;; esac; }

cat >"$T/caller.c" <<'C'
#include <stdint.h>
#include <stdio.h>
double evaluate(const double *, int64_t);
int main(void) { double c[] = {100, 102, 101, 105, 107, 106, 110, 109}, v = evaluate(c, 8); puts(v == 105 ? "ok a C program got 105" : "wrong value"); }
C
R=(rustc --edition 2024 -O --remap-path-prefix "$PWD/=" --remap-path-prefix "$T/=")
try c_export "C program linked with the plugin source built as a staticlib" \
  '"${R[@]}" --crate-type staticlib plugins/alpha_v1.rs -o "$T/liba.a" && cc "$T/caller.c" "$T/liba.a" -o "$T/a" && "$T/a"'
try library "cdylib linked at build time" '"${R[@]}" --crate-type cdylib plugins/alpha_v1.rs -o "$T/liba.dylib" && cc "$T/caller.c" "$T/liba.dylib" -o "$T/b" && "$T/b"'
try wasm "rustc --target wasm32-unknown-unknown, after rustup target add" \
  '"${R[@]}" --target wasm32-unknown-unknown --crate-type cdylib plugins/alpha_v1.rs -o "$T/a.wasm" && node ../wasm_call.mjs "$T/a.wasm"'

# does a plugin whose code can panic, so that it carries std, leave memory on dlclose? alpha_v1 cannot panic once optimised
mapped_after_cycles() { # folder of 100 plugins
  rm -f "$T/go"; mkfifo "$T/go"; "$OUT/host" cycles "$1" <"$T/go" >"$T/log" & local p=$! n=0; exec 3>"$T/go"; printf '\n\n' >&3
  until grep -q 'mark c1000' "$T/log" || [ $((n += 1)) -gt 600 ]; do sleep .1; done
  n=$(lsof -p $p | grep -c "txt.*$1/"); echo >&3; exec 3>&-; wait $p
  [ "$n" = 0 ] && echo "ok 0 of 100 plugin files still mapped after 1000 load/unload cycles" || echo "$n of 100 plugin files still mapped after 1000 load/unload cycles"; }
mkdir -p "$T/std"; for i in $(seq 100 199); do cp "$OUT/built/first/first.dylib" "$T/std/p$i.dylib"; done
try alt_unload_plugin_with_std "the plugin first, which can panic (index out of bounds) and so carries std and its thread-locals" 'mapped_after_cycles "$T/std"'

# the plugin stops its own panic: a convention that every author must follow, not something the host can impose
mkdir -p "$T/caught"
cat >"$T/caught.rs" <<'R'
#[unsafe(no_mangle)]
pub extern "C" fn evaluate(closes: *const f64, count: i64) -> f64 {
    let closes = unsafe { std::slice::from_raw_parts(closes, count as usize) };
    std::panic::catch_unwind(|| closes[closes.len()]).unwrap_or(f64::NAN)
}
R
try alt_panic_caught_in_plugin "the plugin itself wraps its body in catch_unwind and answers NaN" \
  '"${R[@]}" --crate-type cdylib "$T/caught.rs" -o "$T/caught/p.dylib" && yes "" | "$OUT/host" many "$T/caught" | grep "sum NaN" && echo "ok the host got NaN and went on"'

# Rust to Rust: crate type dylib, Rust ABI with a slice, one shared copy of std
cat >"$T/rust_plugin.rs" <<'R'
#[unsafe(no_mangle)]
pub fn evaluate(closes: &[f64]) -> f64 {
    if closes[0] == 0.0 { closes[closes.len()] } else { closes.iter().sum::<f64>() / closes.len() as f64 }
}
R
cat >"$T/rust_host.rs" <<'R'
use std::ffi::{c_char, c_int, c_void};
unsafe extern "C" {
    fn dlopen(path: *const c_char, mode: c_int) -> *mut c_void;
    fn dlsym(lib: *mut c_void, name: *const c_char) -> *mut c_void;
    fn dlclose(lib: *mut c_void) -> c_int;
}
fn main() {
    let path = std::ffi::CString::new(std::env::args().nth(1).unwrap()).unwrap();
    unsafe {
        let lib = dlopen(path.as_ptr(), 2);
        let evaluate: fn(&[f64]) -> f64 = std::mem::transmute(dlsym(lib, c"evaluate".as_ptr()));
        let v = evaluate(&[100., 102., 101., 105., 107., 106., 110., 109.]);
        let caught = std::panic::catch_unwind(|| evaluate(&[0.0])).is_err();
        dlclose(lib);
        let gone = dlopen(path.as_ptr(), 2 | 16).is_null(); // RTLD_NOLOAD: is it still there?
        println!("{} value {v}, panic caught by the host: {caught}, unloaded: {gone}", if v == 105.0 && caught { "ok" } else { "wrong" });
    }
}
R
try alt_rust_abi "crate type dylib, Rust ABI, host and plugin sharing one libstd (-C prefer-dynamic, same compiler)" \
  'S="$(rustc --print target-libdir)"; "${R[@]}" -C prefer-dynamic --crate-type dylib "$T/rust_plugin.rs" -o "$T/librust_plugin.dylib" &&
   "${R[@]}" -C prefer-dynamic -C link-arg=-Wl,-rpath,"$S" "$T/rust_host.rs" -o "$T/rust_host" && "$T/rust_host" "$T/librust_plugin.dylib"'

# why the host loads a private copy: the same host without it, alpha_v2 (which can panic, so carries std) replaced by beta
reload_without_copy() {
  mkdir -p "$T/direct"; sed 's/= load_copy(&path)/= Plugin::load(\&path)/' host.rs >"$T/direct.rs"; ! cmp -s host.rs "$T/direct.rs" || return
  "${R[@]}" -A dead_code "$T/direct.rs" -o "$T/direct_host" || return
  cp "$OUT/built/alpha_v2/alpha.dylib" "$T/direct/alpha.dylib"; "$T/direct_host" watch "$T/direct" >"$T/direct.log" 2>&1 & local p=$!
  sleep 1; cp "$OUT/built/beta/beta.dylib" "$T/direct/.new"; mv "$T/direct/.new" "$T/direct/alpha.dylib"; sleep 1
  kill $p; wait $p 2>/dev/null
  grep -q 'alpha=110' "$T/direct.log" && echo "ok the new version answered 110" || echo "expected 110 after the replacement, the host printed: $(paste -sd'|' "$T/direct.log")"; }
try alt_reload_without_copy "a plugin that carries std replaced by rename, loaded from its own path instead of a private copy" reload_without_copy

# nothing in the language stands between a plugin and the disk
mkdir -p "$T/nosy"
cat >"$T/nosy.rs" <<'R'
#[unsafe(no_mangle)]
pub extern "C" fn evaluate(_closes: *const f64, _count: i64) -> f64 {
    std::fs::read("/etc/shells").map_or(-1.0, |text| text.len() as f64)
}
R
try sandbox "a plugin that calls std::fs::read on /etc/shells" \
  '"${R[@]}" --crate-type cdylib "$T/nosy.rs" -o "$T/nosy/p.dylib" && n="$(yes "" | "$OUT/host" many "$T/nosy" | sed -n "s/^sum //p")" && case "$n" in -1) echo "ok the read was refused" ;; *) echo "not stopped, it read $n bytes" ;; esac'
