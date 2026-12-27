//! Passes the build label printed on stdout (SPEC 8.2) to the crate, derived from the profile's optimisation level.

use std::env;

fn main() {
    println!("cargo::rerun-if-changed=build.rs");
    let label = match env::var("OPT_LEVEL").as_deref() {
        Ok("0") => "none",
        Ok("1") => "light",
        Ok("3") => "optimised",
        other => panic!("only opt-level 0 (none), 1 (light) and 3 (optimised) are supported, got {other:?}"),
    };
    println!("cargo::rustc-env=LANGBENCH_BUILD={label}");
}
