#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export PATH="$PATH:$HOME/.cargo/bin:/opt/homebrew/opt/rustup/bin"
cargo fmt --check
cargo clippy --locked --lib -- -D warnings
cargo test --locked
cargo build --locked --lib
cargo run --locked --features bindings --bin generate -- generate \
    --library target/debug/libmuntathir_core.dylib -l swift -l kotlin -o target/generated --no-format
swiftc -Xcc -fmodule-map-file=target/generated/muntathir_coreFFI.modulemap \
    target/generated/muntathir_core.swift checks/main.swift target/debug/libmuntathir_core.a -o target/swift-check
target/swift-check
cargo build --locked --release --lib --target wasm32-unknown-unknown
wasm-bindgen target/wasm32-unknown-unknown/release/muntathir_core.wasm --target web --out-dir target/web
bun checks/wasm.ts
../../android/gradlew -p checks/jvm run
