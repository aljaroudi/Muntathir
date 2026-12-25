# Shared domain library

Run `just core-check` from the repository root on an Apple Silicon Mac. It checks the Rust library and invokes generated Swift, Kotlin/JVM and WebAssembly bindings. The Kotlin smoke test uses the repository Gradle wrapper and a host dylib. The Bun check walks every day in the exported Umm al-Qura table.

Run `just core-package` to also build the XCFramework and four Android ABIs. Use Xcode with the iOS and watchOS SDKs, Bun, Android Studio and NDK 27.1.12297006 (or set ANDROID_NDK_HOME). Generated outputs stay under target. The Swift file in target/generated accompanies the framework. Kotlin sources are in target/generated/uniffi and need JNA. The target/web package requires initialization before use.

Toolchain setup tested with stable Rust 1.101.0 and nightly 2026-12-25. The arm64_32 watchOS device slice needs nightly to build the standard library from source.

```sh
rustup toolchain install stable --component rustfmt,clippy
rustup toolchain install nightly --component rust-src
rustup target add wasm32-unknown-unknown aarch64-apple-watchos aarch64-apple-watchos-sim \
  aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios x86_64-apple-darwin \
  aarch64-linux-android armv7-linux-androideabi x86_64-linux-android i686-linux-android
cargo install wasm-bindgen-cli --version 0.2.131 --locked
```

Calendar functions accept whole days since 1970-01-01 and month indices of year × 12 + month − 1. The final boundary is a valid start sentinel. Days beyond coverage yield no month. Feed corrections and local day selection happen separately.
