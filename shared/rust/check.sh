#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export PATH="$PATH:$HOME/.cargo/bin:/opt/homebrew/opt/rustup/bin"
cargo fmt --check
cargo clippy --locked --lib -- -D warnings
cargo test --locked
cargo build --locked --release --bin search_keys
bash generate.sh
swiftc -Xcc -fmodule-map-file=target/generated/muntathir_coreFFI.modulemap \
    target/generated/muntathir_core.swift checks/main.swift target/debug/libmuntathir_core.a -o target/swift-check
target/swift-check
bash package-web.sh
../../android/gradlew -p checks/jvm run
