//! Command line of the backtest: `langbench <data_dir> <out_file> <threads> [step]`.

use std::env;
use std::error::Error;
use std::ffi::{OsStr, OsString};
use std::fs;
use std::io::{self, Write};
use std::num::NonZeroUsize;
use std::path::PathBuf;
use std::process::ExitCode;
use std::time::Instant;

use langbench::report::{Summary, results_text};
use langbench::{candles, error, grid, runner};

/// Build label, set by `build.rs` from the optimisation level.
const BUILD: &str = env!("LANGBENCH_BUILD");

const USAGE: &str = "usage: langbench <data_dir> <out_file> <threads >= 1> [step >= 1]";

/// Parsed command line.
#[derive(Debug, PartialEq)]
struct Args {
    data_dir: PathBuf,
    out_file: PathBuf,
    threads: NonZeroUsize,
    step: NonZeroUsize,
}

impl Args {
    /// Parses the arguments that follow the program name; `None` when they do not match the usage.
    fn parse(args: &[OsString]) -> Option<Self> {
        let (data_dir, out_file, threads, step) = match args {
            [data, out, threads] => (data, out, threads, NonZeroUsize::MIN),
            [data, out, threads, step] => (data, out, threads, positive(step)?),
            _ => return None,
        };
        Some(Self {
            data_dir: data_dir.into(),
            out_file: out_file.into(),
            threads: positive(threads)?,
            step,
        })
    }
}

/// Parses an integer >= 1.
fn positive(text: &OsStr) -> Option<NonZeroUsize> {
    text.to_str()?.parse().ok()
}

fn main() -> ExitCode {
    let args: Vec<OsString> = env::args_os().skip(1).collect();
    let Some(args) = Args::parse(&args) else {
        eprintln!("{USAGE}");
        return ExitCode::from(2);
    };
    match run(&args) {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("langbench: {error}");
            ExitCode::FAILURE
        }
    }
}

/// Loads the candles, runs the units, writes the results file and prints the summary, timing each phase.
fn run(args: &Args) -> Result<(), Box<dyn Error>> {
    let settings = grid::settings(args.step.get());

    let start = Instant::now();
    let symbols = candles::load_dir(&args.data_dir)?;
    let load = start.elapsed();

    let start = Instant::now();
    let results = runner::run(&settings, &symbols, args.threads);
    let compute = start.elapsed();

    let start = Instant::now();
    let text = results_text(&settings, &symbols, &results)?;
    fs::write(&args.out_file, text).map_err(error::Error::io(&args.out_file))?;
    let write = start.elapsed();

    let mut stdout = io::stdout().lock();
    writeln!(stdout, "lang=rust build={BUILD} threads={}", args.threads)?;
    writeln!(stdout, "{}", Summary::new(&symbols, &results))?;
    writeln!(
        stdout,
        "load_s={:.3} compute_s={:.3} write_s={:.3}",
        load.as_secs_f64(),
        compute.as_secs_f64(),
        write.as_secs_f64()
    )?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn parse(args: &[&str]) -> Option<Args> {
        let args: Vec<OsString> = args.iter().map(OsString::from).collect();
        Args::parse(&args)
    }

    #[test]
    fn step_defaults_to_one() {
        let args = parse(&["data", "out.txt", "10"]).unwrap();
        assert_eq!((args.threads.get(), args.step.get()), (10, 1));
        assert_eq!(parse(&["data", "out.txt", "1", "16"]).unwrap().step.get(), 16);
    }

    #[test]
    fn bad_command_lines_are_rejected() {
        for args in [
            &["d", "o"][..],
            &["d", "o", "0"],
            &["d", "o", "x"],
            &["d", "o", "-1"],
            &["d", "o", "1", "0"],
            &["d", "o", "1", "1.5"],
            &["d", "o", "1", "1", "1"],
        ] {
            assert_eq!(parse(args), None, "{args:?}");
        }
    }
}
