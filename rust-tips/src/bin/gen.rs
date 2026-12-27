//! Writes a one-crate project of about 67,000 lines: `gen <dir>`.
use std::{fmt::Write, fs};

const MODULES: usize = 134;
const BLOCKS: usize = 10;

fn main() {
    let dir = std::path::PathBuf::from(std::env::args().nth(1).expect("usage: gen <dir>"));
    fs::create_dir_all(dir.join("src")).unwrap();
    let mut main = String::new();
    for m in 0..MODULES {
        writeln!(main, "mod m{m};").unwrap();
        let mut s = String::new();
        for b in 0..BLOCKS {
            let k = m * BLOCKS + b + 3;
            write!(s, r#"#[derive(Debug, Clone)]
pub struct Item{b} {{
    pub id: u64,
    pub name: String,
    pub weight: f64,
}}

pub enum Op{b} {{
    Add(u64),
    Mul(u64),
    Skip,
}}

pub trait Score{b} {{
    fn score(&self) -> u64;
}}

impl Score{b} for Item{b} {{
    fn score(&self) -> u64 {{
        self.id.wrapping_mul({k}) ^ (self.weight as u64) ^ self.name.len() as u64
    }}
}}

pub fn run{b}(seed: u64) -> u64 {{
    let items: Vec<Item{b}> = (0..64)
        .map(|i| Item{b} {{
            id: seed.wrapping_add(i),
            name: format!("item-{{}}", i * {k}),
            weight: (i as f64) * 1.5,
        }})
        .collect();
    let mut groups = std::collections::BTreeMap::new();
    for it in &items {{
        groups.entry(it.id % 7).or_insert_with(Vec::new).push(it.score());
    }}
    let mut acc = {k}u64;
    for (key, mut vals) in groups {{
        vals.sort_unstable();
        let op = match key % 3 {{
            0 => Op{b}::Add(key),
            1 => Op{b}::Mul(key | 1),
            _ => Op{b}::Skip,
        }};
        for v in vals {{
            acc = match op {{
                Op{b}::Add(n) => acc.wrapping_add(v).wrapping_add(n),
                Op{b}::Mul(n) => acc.wrapping_mul(n).wrapping_add(v),
                Op{b}::Skip => acc.rotate_left(5) ^ v,
            }};
        }}
    }}
    acc
}}

"#).unwrap();
        }
        writeln!(s, "pub fn run(seed: u64) -> u64 {{\n    let mut x = seed;").unwrap();
        for b in 0..BLOCKS {
            writeln!(s, "    x = x.wrapping_add(run{b}(x));").unwrap();
        }
        writeln!(s, "    x\n}}").unwrap();
        fs::write(dir.join(format!("src/m{m}.rs")), s).unwrap();
    }
    writeln!(main, "\nfn main() {{\n    let rounds: u64 = std::env::args().nth(1).map_or(1, |a| a.parse().unwrap());\n    let mut x = 1u64;\n    for _ in 0..rounds {{").unwrap();
    for m in 0..MODULES {
        writeln!(main, "        x = x.wrapping_add(m{m}::run(x));").unwrap();
    }
    writeln!(main, "    }}\n    println!(\"{{x}}\");\n}}").unwrap();
    fs::write(dir.join("src/main.rs"), main).unwrap();
    fs::write(dir.join("Cargo.toml"), "[package]\nname = \"big\"\nversion = \"0.1.0\"\nedition = \"2024\"\n\n[profile.local]\ninherits = \"release\"\nincremental = true\n\n[workspace]\n").unwrap();
}
