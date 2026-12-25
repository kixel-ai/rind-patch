# [M] Add no_std, wasm32, and downstream consumer matrix checks to CI

## Goal

`just ci` and `.github/workflows/build.yml` verify both shims across `no_std`, `wasm32`, minimal-feature, negative-guard, and real downstream consumer builds (`rustls 0.23` on both `aws_lc_rs` and `ring` with `tls12`, `quinn-proto 0.11`, `reqwest 0.13`, `jsonwebtoken 12`, `hyper-rustls 0.27`, and `rcgen 0.14`), asserting via `cargo metadata` that zero crates.io `ring`, `aws-lc-rs`, `aws-lc-sys`, or `aws-lc-fips-sys` packages remain in the resolved graph.

Non-goals: enabling CI on pull requests (repo policy runs `just ci` locally via `.githooks/pre-push` and on `main` pushes), adding write permissions to workflows, or testing upstream `aws-lc-rs 1.20.0`-only APIs before [bump-rind-aws-lc-rs-1-20](/quest/m1/bump-rind-aws-lc-rs-1-20.md).

## Plan

Decided 2026-12-25 (`quest-plan`):
- ✅ Put the consumer verification fixture in an excluded `[workspace]` under `tests/consumer/` patching `../../ring` and `../../aws-lc-rs` by local path so CI tests the checked-out revision without polluting the root workspace that downstream binaries patch from (rejected: adding consumer crates as root dev-dependencies, which would pollute `Cargo.toml` for `[patch.crates-io]` users).
- ✅ Keep `.github/workflows/build.yml` read-only (`permissions: contents: read`) and triggered only on `push` to `main`, matching repo policy.

Implementation steps:

1. **Create excluded consumer fixture (`tests/consumer/`)**:
   - Add `tests/consumer/Cargo.toml` with its own `[workspace]` and `[patch.crates-io]` pointing `ring = { path = "../../ring" }` and `aws-lc-rs = { path = "../../aws-lc-rs" }`.
   - Depend on `rustls 0.23` (`aws_lc_rs`, `ring`, `std`, `tls12`), `quinn-proto 0.11` (`rustls-ring` and `rustls-aws-lc-rs`), `reqwest 0.13` (`rustls`), `jsonwebtoken 12` (`aws_lc_rs`), `hyper-rustls 0.27` (`aws-lc-rs`, `ring`, `tls12`), and `rcgen 0.14` (`aws_lc_rs`, `ring`).
   - Add a minimal `tests/consumer/src/main.rs` that exercises keygen/sign/verify/AEAD/TLS-provider construction across both patched backends so code paths are compiled and executed, not merely resolved.
   - Ignore `tests/consumer/Cargo.lock` and `tests/consumer/target/` in `.gitignore` (or keep `tests/consumer/Cargo.lock` generated fresh per run, matching `rind/sh/patch.sh`).
2. **Add unified verification script (e.g., `sh/check.sh` or `.github/check-shims.sh`) invoked by `just ci` and `.github/workflows/build.yml`**:
   - Format & lint both shims (`cargo fmt --all --check`, `cargo clippy` on `ring --all-features` and `aws-lc-rs` with all non-`fips` features, `-- --deny warnings`).
   - Feature-edge and negative checks: `cargo check --workspace --no-default-features`; verify `cargo check -p aws-lc-rs --release --features dev-tests-only` fails; if `fips` is declared (from [PR #9](https://github.com/kixel-ai/rind-patch/pull/9)), verify `cargo check -p aws-lc-rs --features fips` fails with the expected compile error.
   - Target matrix checks:
     - `no_std`: `cargo check --workspace --no-default-features --target x86_64-unknown-none`
     - `wasm32-unknown-unknown`: `RUSTFLAGS='--cfg getrandom_backend="wasm_js"' cargo check -p ring --features wasm32_unknown_unknown_js --target wasm32-unknown-unknown`
     - `wasm32-wasip2`: `cargo check --workspace --target wasm32-wasip2`
   - Consumer fixture check: run `cargo metadata --manifest-path tests/consumer/Cargo.toml --format-version 1` and assert via `jq` that `ring` and `aws-lc-rs` resolve exclusively to the local path shims (`source == null`) and zero `aws-lc-sys` or `aws-lc-fips-sys` packages exist; then run `cargo clippy` and `cargo run` on `tests/consumer`.
3. **Update `.github/workflows/build.yml` and `justfile`**:
   - Add `targets: x86_64-unknown-none, wasm32-unknown-unknown, wasm32-wasip2` to `dtolnay/rust-toolchain` in `.github/workflows/build.yml`.
   - Have both `just ci` and `.github/workflows/build.yml` call the same check script so local pre-push and `main` CI never drift.

## Required

- [Fix no_std, MSRV, adapter pins, feature guards, and repo URLs](/quest/m0/shim-correctness.md) - `no_std` target checks, `dev-tests-only` release guard, and `rustls` TLS 1.2 resolution require `#![no_std]`, `aws-lc-rs/build.rs`, and `rind-aws-lc-rs >= 1.0.4`

## Related

- [Add scheduled upstream feature and version drift check](/quest/m1/upstream-drift-monitor.md) - pairs with this CI to catch new upstream features and minor releases
- [Bump aws-lc-rs shim pin once rind-aws-lc-rs ships 1.20 parity](/quest/m1/bump-rind-aws-lc-rs-1-20.md) - extends `tests/consumer/` with `1.20.0` API smoke tests
