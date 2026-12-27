//! Claim 4: "is this commit in the repository?" once per batch. `gitq <scratch-dir>`
use std::{fs, io::Read, path::Path, process::Command, time::Instant};

fn git(repo: &Path, args: &[&str]) -> std::process::Output {
    Command::new("git")
        .arg("-C")
        .arg(repo)
        .args(args)
        .env("GIT_CONFIG_GLOBAL", "/dev/null")
        .env("GIT_CONFIG_NOSYSTEM", "1")
        .output()
        .expect("git")
}

fn ok(repo: &Path, args: &[&str]) -> String {
    let o = git(repo, args);
    assert!(o.status.success(), "{args:?}: {}", String::from_utf8_lossy(&o.stderr));
    String::from_utf8(o.stdout).unwrap().trim().to_string()
}

/// Before: one git process per question.
fn by_git(repo: &Path, sha: &str) -> bool {
    git(repo, &["cat-file", "-e", &format!("{sha}^{{commit}}")]).status.success()
}

fn loose(repo: &Path, sha: &str) -> std::path::PathBuf {
    repo.join(".git/objects").join(&sha[..2]).join(&sha[2..])
}

/// After: read the loose object and check its header says "commit"; anything else asks git.
/// `sha` must be a full 40-digit hex id.
fn by_file(repo: &Path, sha: &str) -> bool {
    let mut head = [0u8; 7];
    let is_commit = fs::File::open(loose(repo, sha)).is_ok_and(|f| {
        flate2::read::ZlibDecoder::new(f).read_exact(&mut head).is_ok() && &head == b"commit "
    });
    is_commit || by_git(repo, sha)
}

/// Existence only, for comparison: does not prove the object is a commit.
fn by_exists(repo: &Path, sha: &str) -> bool {
    loose(repo, sha).exists() || by_git(repo, sha)
}

fn main() {
    let repo = std::path::PathBuf::from(std::env::args().nth(1).expect("usage: gitq <scratch-dir>"));
    // Refuses to reuse a directory, so it can never commit into an existing repository.
    fs::create_dir(&repo).expect("scratch dir must not exist");
    ok(&repo, &["init", "-q"]);
    let commit = |msg: &str| {
        fs::write(repo.join("f"), msg).unwrap();
        ok(&repo, &["add", "f"]);
        ok(&repo, &["-c", "user.name=b", "-c", "user.email=b@localhost", "commit", "-qm", msg]);
        ok(&repo, &["rev-parse", "HEAD"])
    };
    let packed = commit("first");
    ok(&repo, &["repack", "-adq"]);
    ok(&repo, &["prune-packed"]);
    let new = commit("second");
    let blob = ok(&repo, &["rev-parse", "HEAD:f"]);
    let absent = "0123456789012345678901234567890123456789".to_string();
    assert!(loose(&repo, &new).exists() && !loose(&repo, &packed).exists() && loose(&repo, &blob).exists());

    for (name, sha, want) in [("loose", &new, true), ("packed", &packed, true), ("absent", &absent, false), ("loose-blob", &blob, false)] {
        assert_eq!(by_git(&repo, sha), want, "{name} git");
        assert_eq!(by_file(&repo, sha), want, "{name} file");
        println!("check {name}: git={want} read-header={want} exists-only={}", by_exists(&repo, sha));
        if name == "loose-blob" {
            continue;
        }
        for (way, f) in [("git-process", by_git as fn(&Path, &str) -> bool), ("read-header", by_file), ("exists-only", by_exists)] {
            let mut ms: Vec<f64> = (0..7)
                .map(|_| {
                    let t = Instant::now();
                    for _ in 0..200 {
                        assert_eq!(f(&repo, sha), want);
                    }
                    t.elapsed().as_secs_f64() * 1e3 / 200.0
                })
                .collect();
            ms.sort_by(f64::total_cmp);
            println!("{name} {way}: {:.4} ms per check", ms[3]);
        }
    }
}
