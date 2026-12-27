//! `sha gen <dir>` makes 2000 files of 256 KiB; `sha sha256|sha512 <dir>` prints digests, time on stderr.
use sha2::{Digest, Sha256, Sha512};
use std::{fs, io::Write, path::Path, time::Instant};

fn main() {
    let a: Vec<String> = std::env::args().collect();
    let dir = Path::new(&a[2]);
    if a[1] == "gen" {
        fs::create_dir_all(dir).unwrap();
        let mut x = 0x9E3779B97F4A7C15u64;
        for f in 0..2000 {
            let buf: Vec<u8> = (0..32 * 1024)
                .flat_map(|_| {
                    x ^= x << 13;
                    x ^= x >> 7;
                    x ^= x << 17;
                    x.to_le_bytes()
                })
                .collect();
            fs::write(dir.join(format!("f{f:04}")), buf).unwrap();
        }
        return;
    }
    let start = Instant::now();
    let mut files: Vec<_> = fs::read_dir(dir).unwrap().map(|e| e.unwrap().path()).collect();
    files.sort();
    let digests: Vec<Vec<u8>> = files
        .iter()
        .map(|f| {
            let data = fs::read(f).unwrap();
            match a[1].as_str() {
                "sha256" => Sha256::digest(&data).to_vec(),
                "sha512" => Sha512::digest(&data).to_vec(),
                other => panic!("unknown algorithm {other}"),
            }
        })
        .collect();
    eprintln!("{:.4}", start.elapsed().as_secs_f64());
    let mut out = std::io::stdout().lock();
    for d in digests {
        d.iter().for_each(|b| write!(out, "{b:02x}").unwrap());
        writeln!(out).unwrap();
    }
}
