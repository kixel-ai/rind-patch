# [M] Add no_std, wasm32, and downstream consumer matrix checks to CI

## Goal

`just ci` and `.github/workflows/build.yml` verify both shims across `no_std`, `wasm32`, minimal-feature, negative-guard, and real downstream consumer builds (`rustls 0.23` on both `aws_lc_rs` and `ring` with `tls12`, `quinn-proto 0.11`, `reqwest 0.13`, `jsonwebtoken 12`, `hyper-rustls 0.27`, and `rcgen 0.14`), asserting that the `ring` fixture resolves `ring` exclusively to the local shim with zero `aws-lc-rs`/`aws-lc-sys`/`aws-lc-fips-sys` packages and that the `aws-lc-rs` fixture resolves `aws-lc-rs` exclusively to the local shim with zero `aws-lc-sys`/`aws-lc-fips-sys` packages and builds no `ring` on the host target.

Non-goals: enabling CI on pull requests (repo policy runs `just ci` locally via `.githooks/pre-push` and on `main` pushes), adding write permissions to workflows, or testing upstream `aws-lc-rs 1.20.0`-only APIs before [bump-rind-aws-lc-rs-1-20](/quest/m1/bump-rind-aws-lc-rs-1-20.md).

## Plan

Decided 2026-12-25 (`quest-plan`):
- ✅ Split the consumer fixtures into two separate excluded `[workspace]` packages (`tests/consumer/ring/` and `tests/consumer/aws-lc-rs/`), each patching only its own local shim (`../../../ring` or `../../../aws-lc-rs`), so mutually-exclusive backend `cfg`s (`rcgen`'s `ring` path, which is skipped when `aws_lc_rs` is enabled, and `quinn-proto`'s `aws-lc-rs` path, which is skipped when `ring` is enabled) are both genuinely compiled and executed, and single-shim patching is verified end to end (rejected: a single combined fixture enabling both backends at once; adding consumer crates to the root workspace).
- ✅ Keep `.github/workflows/build.yml` read-only (`permissions: contents: read`) and triggered only on `push` to `main`, matching repo policy.

Implementation steps:

1. **Create two excluded standalone consumer fixtures (`tests/consumer/ring/` and `tests/consumer/aws-lc-rs/`)**:
   - `tests/consumer/ring/Cargo.toml`: standalone `[workspace]` with `[patch.crates-io] ring = { path = "../../../ring" }`, depending on `rustls 0.23` (`ring`, `std`, `tls12`), `quinn-proto 0.11` (`rustls-ring`), `hyper-rustls 0.27` (`ring`, `tls12`), and `rcgen 0.14` (`crypto`, `ring`).
   - `tests/consumer/aws-lc-rs/Cargo.toml`: standalone `[workspace]` with `[patch.crates-io] aws-lc-rs = { path = "../../../aws-lc-rs" }`, depending on `rustls 0.23` (`aws_lc_rs`, `std`, `tls12`), `quinn-proto 0.11` (`rustls-aws-lc-rs`), `reqwest 0.13` (`rustls`), `jsonwebtoken 12` (`aws_lc_rs`), `hyper-rustls 0.27` (`aws-lc-rs`, `tls12`), and `rcgen 0.14` (`crypto`, `aws_lc_rs`).
   - Add a minimal `src/main.rs` in each fixture exercising keygen, sign/verify, AEAD, and TLS/QUIC provider construction through that fixture's backend so every consumer path is compiled and executed.
   - Ignore `tests/consumer/*/Cargo.lock` and `tests/consumer/*/target/` in `.gitignore` (generating lockfiles fresh per run, matching `rind/sh/patch.sh`).
2. **Add unified verification script (e.g., `sh/check.sh` or `.github/check-shims.sh`) invoked by `just ci` and `.github/workflows/build.yml`**:
   - Format & lint both shims (`cargo fmt --all --check`, `cargo clippy` on `ring --all-features` and `aws-lc-rs` with all non-`fips` features, `-- --deny warnings`).
   - Feature-edge and negative checks: `cargo check --workspace --no-default-features`; verify `cargo check -p aws-lc-rs --release --features dev-tests-only` fails; if `fips` is declared (from [PR #9](https://github.com/kixel-ai/rind-patch/pull/9)), verify `cargo check -p aws-lc-rs --features fips` fails with the expected compile error.
   - Target matrix checks:
     - `no_std`: `RUSTFLAGS='--cfg getrandom_backend="rdrand"' cargo check --workspace --no-default-features --target x86_64-unknown-none`
     - `wasm32-unknown-unknown`: `RUSTFLAGS='--cfg getrandom_backend="wasm_js"' cargo check -p ring --features wasm32_unknown_unknown_js --target wasm32-unknown-unknown`
     - `wasm32-wasip2`: `cargo check --workspace --target wasm32-wasip2`
   - Consumer fixture checks (run for both `tests/consumer/ring` and `tests/consumer/aws-lc-rs`):
     - In `tests/consumer/ring`: assert via `cargo metadata --format-version 1` + `jq` that `ring` resolves exclusively to the local path shim (`source == null`) and zero `aws-lc-rs`, `aws-lc-sys`, or `aws-lc-fips-sys` packages exist; then run `cargo clippy` and `cargo run`.
     - In `tests/consumer/aws-lc-rs`: assert via `cargo metadata --format-version 1` + `jq` that `aws-lc-rs` resolves exclusively to the local path shim (`source == null`) and zero `aws-lc-sys` or `aws-lc-fips-sys` packages exist, and assert via host-target `cargo tree -e normal,build -i ring` that stdout is empty (no `ring` built on the host; omit `--target all` and do not assert zero `ring` in `cargo metadata`, because `rustls-webpki`'s weak `ring?/alloc` feature and `quinn-proto`'s `wasm32-unknown-unknown` `ring` dependency keep `ring` in metadata/lockfiles without compiling it on the host); then run `cargo clippy` and `cargo run`.
3. **Update `.github/workflows/build.yml` and `justfile`**:
   - Add `targets: x86_64-unknown-none, wasm32-unknown-unknown, wasm32-wasip2` to `dtolnay/rust-toolchain` in `.github/workflows/build.yml`.
   - Have both `just ci` and `.github/workflows/build.yml` call the same check script so local pre-push and `main` CI never drift.

## Required

- [Fix no_std, MSRV, adapter pins, feature guards, and repo URLs](/quest/m0/shim-correctness.md) - `no_std` target checks, `dev-tests-only` release guard, and `rustls` TLS 1.2 resolution require `#![no_std]`, `aws-lc-rs/build.rs`, and `rind-aws-lc-rs >= 1.0.4`

## Related

- [Add scheduled upstream feature and version drift check](/quest/m1/upstream-drift-monitor.md) - pairs with this CI to catch new upstream features and minor releases
- [Bump aws-lc-rs shim pin once rind-aws-lc-rs ships 1.20 parity](/quest/m1/bump-rind-aws-lc-rs-1-20.md) - extends `tests/consumer/` with `1.20.0` API smoke tests
