#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export PATH="$PATH:$HOME/.cargo/bin:/opt/homebrew/opt/rustup/bin"
ext=so
if [[ $(uname -s) == Darwin ]]; then ext=dylib; fi
cargo build --locked --lib
cargo run --locked --features bindings --bin generate -- generate \
    --library target/debug/libmuntathir_core.$ext -l swift -l kotlin -o target/generated --no-format
