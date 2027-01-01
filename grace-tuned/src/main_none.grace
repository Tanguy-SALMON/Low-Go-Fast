//! Entry point of the unoptimised build (plain `grace build`), labelled `none`.
//!
//! Grace exposes no build-mode constant, so each build has its own entry file.

use app

fn main() -> i64 {
    app.run("none")
}
