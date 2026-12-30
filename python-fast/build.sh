#!/bin/sh
# Build the mypyc and Cython variants of ../python/backtest (source copied, never edited).
set -eu
cd "$(dirname "$0")"
PYFAST=${PYFAST:-$HOME/.local/pyfast}
export UV_CACHE_DIR="$PYFAST/uv-cache" UV_PYTHON_INSTALL_DIR="$PYFAST/pythons"
GIL="$PYFAST/pythons/cpython-3.15.2-macos-aarch64-none/bin/python3"
FT="$PYFAST/pythons/cpython-3.15.2+freethreaded-macos-aarch64-none/bin/python3"
# SPEC 2: no fused multiply-add; clang on arm64 contracts by default.
export CFLAGS="-O3 -ffp-contract=off"
MODS="backtest/candles.py backtest/indicators.py backtest/output.py backtest/simulate.py"
failed=0
for v in gil ft; do
    if [ "$v" = gil ]; then PY=$GIL; else PY=$FT; fi
    uv venv -q --clear -p "$PY" "build/venv-$v"
    uv pip install -q -p "build/venv-$v/bin/python" mypy==${MYPY:-2.3.0} cython==${CYTHON:-3.2.4} setuptools
    for tool in mypyc cython; do
        d="build/$tool-$v"
        rm -rf "$d"; mkdir -p "$d"
        cp -R ../python/backtest "$d/"
        find "$d" -name __pycache__ -prune -exec rm -rf {} +
        if [ "$tool" = mypyc ]; then
            (cd "$d" && "../venv-$v/bin/mypyc" $MODS > build.log 2>&1) || { echo "FAILED $d, see $d/build.log"; rm -rf "$d/backtest"; failed=1; continue; }
        else
            (cd "$d" && "../venv-$v/bin/cythonize" -3 -X freethreading_compatible=True -i $MODS > build.log 2>&1) || { echo "FAILED $d, see $d/build.log"; rm -rf "$d/backtest"; failed=1; continue; }
        fi
        echo "built $d"
    done
done
exit $failed
