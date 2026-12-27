//! Claim 3: collect the paths of a million events into a BTreeSet<PathBuf>, three ways.
use std::{collections::BTreeSet, fs, hint::black_box, path::PathBuf, time::Instant};

struct Rng(u64);
impl Rng {
    fn below(&mut self, n: u64) -> u64 {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        self.0 % n
    }
}

fn naive(paths: Vec<PathBuf>) -> BTreeSet<PathBuf> {
    paths.into_iter().collect()
}

/// Cheap byte sort first: the sort inside `collect` then sees nearly sorted input.
fn presorted(mut paths: Vec<PathBuf>) -> BTreeSet<PathBuf> {
    paths.sort_unstable_by(|a, b| a.as_os_str().cmp(b.as_os_str()));
    paths.into_iter().collect()
}

fn bytes(s: &BTreeSet<PathBuf>) -> Vec<&std::ffi::OsStr> {
    s.iter().map(|p| p.as_os_str()).collect()
}

/// `kind<TAB>time<TAB>path` lines to paths.
fn parse(file: &str) -> Vec<PathBuf> {
    let text = fs::read_to_string(file).unwrap();
    text.lines()
        .map(|l| {
            let mut f = l.split('\t');
            black_box(f.next().unwrap());
            black_box(f.next().unwrap().parse::<u64>().unwrap());
            PathBuf::from(f.next().unwrap())
        })
        .collect()
}

fn median(mut v: Vec<f64>) -> f64 {
    v.sort_by(f64::total_cmp);
    v[v.len() / 2]
}

fn checks(rng: &mut Rng) {
    // Byte order and Path order differ, the final set does not.
    let v: Vec<PathBuf> = ["a/b", "a-b"].map(PathBuf::from).into();
    assert!(v[0] < v[1] && v[0].as_os_str() > v[1].as_os_str());
    assert_eq!(bytes(&naive(v.clone())), bytes(&presorted(v)));

    // 3000 random inputs, canonical paths: identical byte for byte.
    // Then 3000 with "//", "/./" and trailing "/": equal as Paths, but the surviving spelling can differ.
    let mut spelled_differently = 0;
    for round in 0..6000 {
        let messy = round >= 3000;
        let v: Vec<PathBuf> = (0..rng.below(60))
            .map(|_| {
                let mut s = String::new();
                for i in 0..=rng.below(3) {
                    if i > 0 {
                        s.push_str(if messy { ["/", "//", "/./"][rng.below(3) as usize] } else { "/" });
                    }
                    s.push_str(["a", "b", "a-b", "a.b", "a b", "A", "é", "a0"][rng.below(8) as usize]);
                }
                if messy && rng.below(5) == 0 {
                    s.push('/');
                }
                s.into()
            })
            .collect();
        let (x, y) = (naive(v.clone()), presorted(v));
        assert!(x.iter().eq(y.iter()), "round {round}");
        if messy {
            spelled_differently += (bytes(&x) != bytes(&y)) as u32;
        } else {
            assert_eq!(bytes(&x), bytes(&y), "round {round}");
        }
    }
    println!("check: 3000 canonical inputs identical; {spelled_differently} of 3000 non-canonical inputs kept a different spelling");
}

fn main() {
    let dir = std::env::args().nth(1).expect("usage: paths <workdir>");
    let mut rng = Rng(0x2545F4914F6CDD1D);
    checks(&mut rng);
    for unique in [1_000_000u64, 20_000] {
        let file = format!("{dir}/events-{unique}.tsv");
        let mut text = String::new();
        for i in 0..1_000_000u64 {
            let n = if unique == 1_000_000 { i * 7_368_787 % unique } else { rng.below(unique) };
            text += &format!("write\t{i}\tpackages/pkg-{}/src/mod{}/file{n}.rs\n", n % 40, n % 300);
        }
        fs::write(&file, text).unwrap();
        // [naive, naive plus a sort nobody reads, byte presort]
        let mut whole = [vec![], vec![], vec![]];
        let mut set_only = [vec![], vec![], vec![]];
        let expect = naive(parse(&file));
        for _ in 0..9 {
            for way in 0..3 {
                let t = Instant::now();
                let paths = parse(&file);
                // The copy for the unread sort is setup: neither it nor its drop is timed.
                let tc = Instant::now();
                let mut unread = if way == 1 { paths.clone() } else { Vec::new() };
                let copy = tc.elapsed();
                let t_set = Instant::now();
                unread.sort();
                black_box(&unread);
                let set = if way == 2 { presorted(paths) } else { naive(paths) };
                set_only[way].push(t_set.elapsed().as_secs_f64() * 1e3);
                whole[way].push((t.elapsed() - copy).as_secs_f64() * 1e3);
                assert_eq!(bytes(&set), bytes(&expect));
            }
        }
        for (way, name) in ["naive", "naive+unread-sort", "byte-presort"].iter().enumerate() {
            println!(
                "events=1000000 unique={} {name}: read {:.1} ms, set build {:.1} ms",
                expect.len(),
                median(whole[way].clone()),
                median(set_only[way].clone())
            );
        }
    }
}
