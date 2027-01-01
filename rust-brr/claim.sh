cd ~/BenchLanguages/brr || exit 1
[ -d proj/rg ] || git clone -q --depth 1 --branch 15.1.0 https://github.com/BurntSushi/ripgrep proj/rg || exit 1
[ -d proj/ra ] || git clone -q --depth 1 https://github.com/rust-lang/rust-analyzer proj/ra || exit 1
./stable/bin/rustc -V; out/rustc/bin/rustc -V; (cd proj/rg && git log -1 --format='rg %h'); (cd proj/ra && git log -1 --format='ra %h')
python3 -I claim.py
