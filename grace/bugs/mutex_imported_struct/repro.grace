//! `grace check repro.grace` passes; `grace build repro.grace` fails with
//! error[type_mismatch]: expected `Vec[gm_point__Point]`, found `Vec[Point]`.
//! Defining `Point` in this file instead of importing it makes the build pass.
use std.sync.{Mutex}
use point.{Point}

fn total(take points: Vec[Point]) -> Vec[Point] {
    let shared = Mutex.new(take points)
    shared.into_inner()
}

fn main() {
    println("${total([Point { x: 1 }]).len()}")
}
