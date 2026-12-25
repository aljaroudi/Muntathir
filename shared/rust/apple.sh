#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export PATH="$PATH:$HOME/.cargo/bin:/opt/homebrew/opt/rustup/bin"
cargo build --locked --release --lib --target aarch64-apple-watchos --target aarch64-apple-watchos-sim \
    --target aarch64-apple-ios --target aarch64-apple-ios-sim --target x86_64-apple-ios \
    --target aarch64-apple-darwin --target x86_64-apple-darwin
cargo "+${WATCH_TOOLCHAIN:-nightly}" build --locked -Z build-std=std,panic_abort --target arm64_32-apple-watchos --target x86_64-apple-watchos-sim --release --lib
out=target/apple
mkdir -p "$out/include"
cp target/generated/muntathir_coreFFI.h "$out/include/"
cp target/generated/muntathir_coreFFI.modulemap "$out/include/module.modulemap"
args=()
slice() {
    local name=$1
    shift
    local inputs=()
    for arch in "$@"; do inputs+=("target/$arch/release/libmuntathir_core.a"); done
    mkdir -p "$out/$name"
    local lib="$out/$name/libmuntathir_core.a"
    xcrun lipo -create "${inputs[@]}" -output "$lib"
    args+=(-library "$lib" -headers "$out/include")
}
slice watch aarch64-apple-watchos arm64_32-apple-watchos
slice watchsim aarch64-apple-watchos-sim x86_64-apple-watchos-sim
slice ios aarch64-apple-ios
slice iossim aarch64-apple-ios-sim x86_64-apple-ios
slice mac aarch64-apple-darwin x86_64-apple-darwin
rm -rf "$out/MuntathirCore.xcframework"
xcodebuild -create-xcframework "${args[@]}" -output "$out/MuntathirCore.xcframework"
