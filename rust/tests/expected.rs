//! Runs the binary on a sparse part of the grid and compares it with the expected results of the full grid.

use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

/// Only sids 0, 768 and 1536 are run, to keep the test short in the unoptimised build.
const STEP: usize = 768;

/// Path relative to the benchmark folder, the parent of this package.
fn bench_path(relative: &str) -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join(relative)
}

/// The header and the lines of `expected/step1.txt` whose sid is a multiple of [`STEP`].
fn expected_lines() -> String {
    let full = fs::read_to_string(bench_path("expected/step1.txt")).unwrap();
    full.split_inclusive('\n')
        .filter(|line| {
            let sid = line.split(',').next().unwrap();
            sid == "sid" || sid.parse::<usize>().unwrap().is_multiple_of(STEP)
        })
        .collect()
}

#[test]
fn results_match_for_every_thread_count() {
    let expected = expected_lines();
    for threads in ["1", "4"] {
        let out = Path::new(env!("CARGO_TARGET_TMPDIR")).join(format!("threads{threads}.txt"));
        let output = Command::new(env!("CARGO_BIN_EXE_langbench"))
            .arg(bench_path("data"))
            .arg(&out)
            .args([threads, &STEP.to_string()])
            .output()
            .unwrap();
        assert!(output.status.success(), "{output:?}");
        let stdout = String::from_utf8(output.stdout).unwrap();
        assert_eq!(stdout.lines().count(), 4);
        assert!(stdout.contains("symbols=7 bars=453386 settings=2304 units=21\n"));
        // Not assert_eq: a mismatch would print both files.
        assert!(fs::read_to_string(&out).unwrap() == expected, "{threads} threads");
    }
}

#[test]
fn exit_codes() {
    let run = |args: &[&str]| {
        let output = Command::new(env!("CARGO_BIN_EXE_langbench"))
            .args(args)
            .output()
            .unwrap();
        assert!(!output.stderr.is_empty());
        output.status.code()
    };
    assert_eq!(run(&["data"]), Some(2));
    assert_eq!(run(&["data", "out.txt", "0"]), Some(2));
    assert_eq!(run(&["/nonexistent", "out.txt", "1"]), Some(1));
}
