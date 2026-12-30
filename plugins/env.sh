# tool paths, the same on the build Mac and the bench Mac; sourced by run.py and every make.sh
L="$HOME/.local"
export PATH="$L/v-master:$L/zig:$L/nim/bin:$L/sbcl/bin:$HOME/.blood/bin:$L/odin:$HOME/.cargo/bin:$L/sweat/sweat-1.2.4-macos-aarch64/bin:$L/otp-29.2.1/bin:$L/elixir-1.20.5/bin:$L/gleam-1.19.2:$L/moonbit/bin:$L/node-v26.15.1-darwin-arm64/bin:$L/python-3.15.3/bin:$HOME/.opam/5.5.2/bin:/usr/local/go/bin:$HOME/BenchLanguages/kujo-run/bin:$(echo "$L"/kujo/v1.11.0*):$PATH"
export SBCL_HOME="$L/sbcl/lib/sbcl" MOON_HOME="$L/moonbit" OPAM_SWITCH_PREFIX="$HOME/.opam/5.5.2"
