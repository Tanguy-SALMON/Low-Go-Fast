#!/usr/bin/env bash
# macOS build of rustc-brr: headstart/scripts/setup.sh + candidates/rustc-brr/build.sh without the GNU-only parts (no PGO).
set -euo pipefail
root=$(cd "$(dirname "$0")" && pwd); H=$root/headstart; P=$root/rustc-brr/candidates/rustc-brr; out=$root/out
cd "$H"; git submodule update --init --depth 1 rustc cargo
if [ ! -e rustc.brr.patch ]; then
  for r in rustc cargo; do for p in patches/$r/*.patch; do git -C $r apply "$H/$p"; done; git -C $r apply "$P/$r.patch"; cp "$P/$r.patch" $r.brr.patch; done
fi
cp config/bootstrap.toml rustc/bootstrap.toml
(cd rustc && ./x build -j 10 --stage 1 compiler library --warnings warn --set rust.remap-debuginfo=true --set 'rust.codegen-backends=["llvm","cranelift"]')
(cd cargo && cargo build --release)
rm -rf "$out"; mkdir -p "$out"; cp -a rustc/build/host/stage1 "$out/rustc"; rm -rf "$out"/rustc/lib/rustlib/{src,rustc-src}
BRR_ID=$(cat "$P"/{rustc,cargo}.patch "$P"/{wrapper,cc}.rs | shasum -a 256 | cut -c1-16) rustc -O --edition 2024 -o "$out/wrapper" "$P/wrapper.rs"
cp cargo/target/release/cargo "$out/cargo"
# brr asks for mold, which macOS does not have: same command without that linker argument
sed 's/-Clink-arg=-fuse-ld=mold /""/; s/BRR_RUSTFLAGS=""\$flags"/BRR_RUSTFLAGS="$flags"/' "$P/brr" > "$out/brr"; chmod +x "$out/brr"
"$out/rustc/bin/rustc" -vV; echo BUILD-OK
