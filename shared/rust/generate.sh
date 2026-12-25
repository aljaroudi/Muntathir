#!/bin/bash
source "$(dirname "$0")/env.sh"
ext=so
if [[ $(uname -s) == Darwin ]]; then ext=dylib; fi
cargo build --locked --lib
cargo run --locked --features bindings --bin generate -- generate \
    --library target/debug/libmuntathir_core.$ext -l swift -l kotlin -o target/generated --no-format
