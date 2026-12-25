# Shared domain library

Run `just core-check` from the repository root on an Apple Silicon Mac. It checks the Rust library and invokes generated Swift, Kotlin/JVM and WebAssembly bindings. The Android prayer tests exercise the production Kotlin adapter with the host library. The Bun check walks every day in the exported Umm al-Qura table.

Run `just core-package` to also build the XCFramework and four Android ABIs. Use Xcode with the iOS and watchOS SDKs, Bun, Android Studio and NDK 27.1.12297006 (or set ANDROID_NDK_HOME). Generated outputs stay under target. The Swift file in target/generated accompanies the framework. Kotlin sources are in target/generated/uniffi and need JNA. Run `bash shared/rust/package-web.sh` after changes to the WebAssembly interface or implementation and commit both files under shared/generated/core. The package includes the module bytes so the Astro static build, browser, Telegram Mini App and Bun services load the same code without a network request. The Telegram CSP permits WebAssembly compilation only alongside its existing script sources.

Use `just core-apple` for Xcode alone. For Android, Gradle builds the host and NDK libraries from the same source before compiling. Install only the four Android targets and the host toolchain for an Android-only setup. Linux builds need ANDROID_HOME or ANDROID_NDK_HOME.

The Swift and Android checks exercise the app calculators. The Bun check imports the packaged WebAssembly. All three read telegram/test/prayer-vectors.csv and compare every time, including missing polar schedules. SQLite, semantic search and dictionary keys have different normalization rules. Keep the three profiles separate. Persisted display offsets stay in the host text system.

To roll back, restore the previous app sources and generated package as one revision, then rebuild. Already released mobile builds need a replacement build. No database schema or search index version changes are required for this migration.

Toolchain setup tested with stable Rust 1.101.0 and nightly 2026-12-25. CI pins the Watch compiler with WATCH_TOOLCHAIN=nightly-2026-12-25. The arm64_32 watchOS device slice needs nightly to build the standard library from source, as does the Intel Watch simulator.

```sh
rustup toolchain install stable --component rustfmt,clippy
rustup toolchain install nightly --component rust-src
rustup target add wasm32-unknown-unknown aarch64-apple-watchos aarch64-apple-watchos-sim \
  aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios x86_64-apple-darwin \
  aarch64-linux-android armv7-linux-androideabi x86_64-linux-android i686-linux-android
cargo install wasm-bindgen-cli --version 0.2.131 --locked
```

Native prayer schedules expose named UTC seconds and optional midnight. Telegram receives seconds in its existing TIMES order. Keep one light detector per camera session. It owns the calibration samples and returns only the count and baseline.

Calendar functions accept whole days since 1970-01-01 and month indices of year × 12 + month − 1. The final boundary is a valid start sentinel. Days beyond coverage yield no month. Feed corrections and local day selection happen separately.
