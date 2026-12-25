#!/bin/bash
source "$(dirname "$0")/env.sh"
cargo fmt --check
cargo clippy --locked --lib -- -D warnings
cargo test --locked
../../android/gradlew -p ../../android :core:test --tests "*.PrayerTest"
swiftc -Xcc -fmodule-map-file=target/generated/muntathir_coreFFI.modulemap \
    target/generated/muntathir_core.swift ../../apple/Muntathir/Core/PrayerCalculator.swift checks/main.swift target/debug/libmuntathir_core.a -o target/swift-check
target/swift-check
bash package-web.sh
