#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export PATH="$PATH:$HOME/.cargo/bin:/opt/homebrew/opt/rustup/bin"
sdk=${ANDROID_HOME:-"$HOME/Library/Android/sdk"}
ndk=${ANDROID_NDK_HOME:-"$sdk/ndk/27.1.12297006"}
host=$(uname -s | tr "[:upper:]" "[:lower:]")
bin="$ndk/toolchains/llvm/prebuilt/$host-x86_64/bin"
build() {
    local target=$1 abi=$2 compiler=$3
    local key
    key=$(echo "$target" | tr '[:lower:]-' '[:upper:]_')
    env "CARGO_TARGET_${key}_LINKER=$bin/${compiler}24-clang" \
        "CARGO_TARGET_${key}_RUSTFLAGS=-C link-arg=-Wl,-z,max-page-size=16384" \
        cargo build --locked --release --lib --target "$target"
    mkdir -p "target/jniLibs/$abi"
    cp "target/$target/release/libmuntathir_core.so" "target/jniLibs/$abi/"
}
build aarch64-linux-android arm64-v8a aarch64-linux-android
build x86_64-linux-android x86_64 x86_64-linux-android
build armv7-linux-androideabi armeabi-v7a armv7a-linux-androideabi
build i686-linux-android x86 i686-linux-android
