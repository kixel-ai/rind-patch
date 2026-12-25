# [S] Fix no_std, MSRV, adapter pins, feature guards, and repo URLs

## Goal

Both shims compile on `#![no_std]` targets, declare `rust-version = "1.90"` matching `rind 0.5.0`, require minimum adapter releases that supply every documented API (`rind-ring = "0.17.5"`, `rind-aws-lc-rs = "1.0.4"`), mirror `aws-lc-rs`'s `ring-io -> alloc` implication and `dev-tests-only` release-profile panic guard, warn when `ring`'s `less-safe-getrandom-*` custom-RNG features are enabled without `getrandom 0.4`'s `--cfg getrandom_backend="custom"`, and replace every remaining `moq-dev` URL with `kixel-ai`.

Non-goals: duplicating open contributor PR [#9](https://github.com/kixel-ai/rind-patch/pull/9) (`fips = []` + `compile_error!`), rewriting the full `README.md` swap guide (owned by [m1/swap-guide-examples-and-llms-txt](/quest/m1/swap-guide-examples-and-llms-txt.md)), or adding `aws-lc-rs 1.20.0` APIs (tracked upstream in [kixel-ai/rind#2870](https://github.com/kixel-ai/rind/issues/2870)).

## Plan

Decided 2026-12-25 (`quest-plan`):
- ✅ Keep `fips` out of this quest while contributor PR [#9](https://github.com/kixel-ai/rind-patch/pull/9) is open so `iadev09`'s contribution is reviewed/landed with attribution instead of duplicated (rejected: folding `fips` into this quest and conflicting with PR #9).
- ✅ Warn via `cargo:warning=` when `ring`'s `less-safe-getrandom-custom-or-rdrand` or `less-safe-getrandom-espidf` features are enabled without `getrandom_backend="custom"`, rather than failing with `compile_error!` (rejected: hard `compile_error!`, which would break workspaces running `--all-features`).
- ✅ Supersede stale draft PR [#2](https://github.com/kixel-ai/rind-patch/pull/2) (`kixel-ai-org`, predates `aws-lc-rs/` in PR #1) by updating all remaining `moq-dev` URLs in `Cargo.toml` and `README.md`.

Culprits: initial `ring` shim and [PR #1](https://github.com/kixel-ai/rind-patch/pull/1) (`3b04d38`, `aws-lc-rs` shim) omitted `#![no_std]`, `rust-version`, `ring-io -> alloc`, `dev-tests-only` release guard, and left `moq-dev` links in `README.md`; [PR #8](https://github.com/kixel-ai/rind-patch/pull/8) (`1284c45`) pinned `rind-ring = "0.17.4"` (which pulls `rind 0.4.0`), and PR #1 pinned `rind-aws-lc-rs = "1.0.3"` (which lacks `tls_prf`, added in `1.0.4`).

Implementation steps:

1. **Add `#![no_std]` to both shims**: add `#![no_std]` at the top of `ring/src/lib.rs` and `aws-lc-rs/src/lib.rs`.
2. **Declare workspace MSRV and fix repo URLs**: in root `Cargo.toml`, add `rust-version = "1.90"` under `[workspace.package]` (inherited by `ring/Cargo.toml` and `aws-lc-rs/Cargo.toml` via `rust-version.workspace = true`), and change `repository` from `https://github.com/moq-dev/rind-patch` to `https://github.com/kixel-ai/rind-patch`. Update every remaining `moq-dev` link in `README.md` to `kixel-ai`.
3. **Bump minimum adapter pins**:
   - `ring/Cargo.toml`: bump `rind-ring` from `"0.17.4"` to `"0.17.5"` (prevents dual `rind 0.4.0` + `0.5.0` graphs in workspaces also using `rind-rustls 0.23.5`).
   - `aws-lc-rs/Cargo.toml`: bump `rind-aws-lc-rs` from `"1.0.3"` to `"1.0.4"` (supplies `tls_prf` required by `rustls 0.23` TLS 1.2 under minimal versions or older lockfiles).
4. **Fix feature wiring and build-time guards**:
   - `aws-lc-rs/Cargo.toml`: change `ring-io` to `["alloc", "rind-aws-lc-rs/ring-io"]`, matching upstream `aws-lc-rs 1.20.0`.
   - `aws-lc-rs/build.rs`: mirror upstream `aws-lc-rs/build.rs`'s `dev-tests-only` / `AWS_LC_RS_DEV_TESTS_ONLY=1` release-profile panic guard (panicking when enabled and `PROFILE` does not contain `dev`, `debug`, or `test`), and emit `cargo:rerun-if-env-changed=AWS_LC_RS_DEV_TESTS_ONLY`.
   - `ring/build.rs`: emit a `cargo:warning=` when `CARGO_FEATURE_LESS_SAFE_GETRANDOM_CUSTOM_OR_RDRAND` or `CARGO_FEATURE_LESS_SAFE_GETRANDOM_ESPIDF` is set and `CARGO_CFG_GETRANDOM_BACKEND` is not `"custom"`, telling the caller that `rind` uses `getrandom 0.4` (`RUSTFLAGS='--cfg getrandom_backend="custom"'`).
5. **Coordinate with PR #9 and verify**:
   - If [PR #9](https://github.com/kixel-ai/rind-patch/pull/9) has already landed, preserve its `fips = []` + `compile_error!` and `.github/check-shims.sh`.
   - Verify with `just ci`, `cargo check --workspace --no-default-features --target x86_64-unknown-none`, and confirm `cargo check -p aws-lc-rs --release --features dev-tests-only` fails with the build-script guard.

## Related

- [Add no_std, wasm32, and downstream consumer matrix checks to CI](/quest/m0/consumer-ci-and-target-checks.md) - locks these invariants into CI
- [Rewrite README as a 5-minute swap guide with compatibility matrix, examples, and llms.txt](/quest/m1/swap-guide-examples-and-llms-txt.md) - full documentation overhaul after URL fix
